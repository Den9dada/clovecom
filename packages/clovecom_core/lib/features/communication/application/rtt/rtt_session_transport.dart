import 'dart:async';
import 'dart:typed_data';

import '../../../../shared/transport/recording.dart' show TransportInput;
import '../../../../shared/transport/rtt_params.dart';
import '../network/network_transports.dart' show TcpConnectCancellation;
import '../serial/serial_write_result.dart';
import '../transport_contract.dart';
import 'jlink_rtt_transport.dart';
import 'probe_rs_rtt_transport.dart';
import 'rtt_elf.dart';
import 'rtt_runtime_contract.dart';
import 'rtt_tcp_bridge_server.dart';
import 'rtt_tcp_transport.dart';
import 'rtt_virtual_terminal_parser.dart';

/// RTT 后端断连/错误事件：区分 USB 物理拔出（不自动重连）与烧录/复位等瞬时中断（可自动重连）。
class RttBackendFailure {
  const RttBackendFailure(this.message, {this.usbDisconnected = false});

  final String message;

  /// 是否确认是 USB 探针物理拔出；为 true 时上层不触发自动重连。
  final bool usbDisconnected;
}

/// 后端目标控制动作的执行结果（窄内部 Seam 返回值）。
class RttBackendActionResult {
  const RttBackendActionResult({
    this.halted,
    this.controlBlockAddress,
    this.upChannelCount,
    this.downChannelCount,
  });

  final bool? halted;
  final String? controlBlockAddress;
  final int? upChannelCount;
  final int? downChannelCount;
}

/// 窄内部 Seam：屏蔽 J-Link DLL / probe-rs Sidecar / TCP Socket 各自的底层 I/O 差异。
///
/// 上行解析、虚拟终端过滤、本地 RTT Server 广播共享、流状态与关闭幂等性
/// 均由深模块 [RttSessionTransport] 统一托管，适配器只关注纯字节 I/O 与目标控制。
abstract interface class RttBackendAdapter {
  RttBackendKind get backend;
  String get peer;
  String get detail;
  String get controlBlockAddress;
  int get upChannelCount;
  int get downChannelCount;
  bool get supportsTargetControl;
  bool get supportsChannelSwitch;
  bool get supportsServerShare;
  String? get endpoint;
  String? get targetDevice;

  Stream<Uint8List> get rawIncoming;
  Stream<RttBackendFailure> get errors;

  Future<SerialWriteResult> writeChannel(
    int downChannel,
    Uint8List bytes,
    int timeoutMs,
  );

  Future<void> setChannels({required int upChannel, required int downChannel});

  Future<RttBackendActionResult> performAction(RttRuntimeAction action);

  Future<void> close();
}

/// 单一深 RTT 运行时模块：统一实现 [CommunicationTransport] 与 [RuntimeControlCommunicationTransport]。
///
/// 集中承载：
/// - 原始字节 → 本地 RTT Server 广播（[RttTcpBridgeServer]）→ Channel 0 虚拟终端解析（[RttVirtualTerminalParser]）→ `TransportInput` 零拷贝投递；
/// - 强类型 [RttRuntimeSnapshot] / [RttRuntimePatch] 运行时状态与指令分发；
/// - 统一错误收敛与幂等关闭回收。
class RttSessionTransport
    implements CommunicationTransport, RuntimeControlCommunicationTransport {
  RttSessionTransport({
    required RttBackendAdapter adapter,
    required RttInterfaceParams params,
  }) : _adapter = adapter,
       _upChannel = params.upChannel,
       _downChannel = params.downChannel,
       _upChannelCount = adapter.upChannelCount,
       _downChannelCount = adapter.downChannelCount,
       _controlBlockAddress = adapter.controlBlockAddress,
       _parser = RttVirtualTerminalParser(enabled: params.upChannel == 0),
       _state = CommunicationTransportState(
         writable: true,
         detail: adapter.detail,
       ) {
    _rxSub = _adapter.rawIncoming.listen(
      _onRawBytes,
      onError: (Object error) => _fail('$error'),
      onDone: () {
        if (!_closed) _fail('RTT 后端流已结束');
      },
    );
    _errSub = _adapter.errors.listen(
      (failure) => _fail(
        failure.message,
        disconnectKind: failure.usbDisconnected
            ? TransportDisconnectKind.usbRemoved
            : (_adapter.backend == RttBackendKind.tcpServer
                  ? TransportDisconnectKind.normal
                  : TransportDisconnectKind.transientTarget),
      ),
    );
  }

  /// 统一打开入口（吸收原浅工厂 `rtt_transport_factory.dart`）。
  static Future<RttSessionTransport> open(
    RttInterfaceParams params, {
    TcpConnectCancellation? cancellation,
  }) async {
    final invalid = params.validate();
    if (invalid != null) {
      throw ArgumentError(invalid);
    }
    final resolved = await resolveRttControlBlock(params);
    final adapter = switch (resolved.backend) {
      RttBackendKind.tcpServer => await RttTcpBackendAdapter.connect(
        resolved,
        cancellation: cancellation,
      ),
      RttBackendKind.jlinkDll => await JlinkRttBackendAdapter.open(resolved),
      RttBackendKind.probeRs => await ProbeRsRttBackendAdapter.open(resolved),
    };
    return RttSessionTransport(adapter: adapter, params: params);
  }

  final RttBackendAdapter _adapter;
  final RttVirtualTerminalParser _parser;
  final _incoming = StreamController<TransportInput>.broadcast(sync: true);
  final _states = StreamController<CommunicationTransportState>.broadcast();
  StreamSubscription<Uint8List>? _rxSub;
  StreamSubscription<RttBackendFailure>? _errSub;
  RttTcpBridgeServer? _bridgeServer;
  CommunicationTransportState _state;
  String _controlBlockAddress;
  int _upChannel;
  int _downChannel;
  int _upChannelCount;
  int _downChannelCount;
  bool _halted = false;
  bool _closed = false;

  void _onRawBytes(Uint8List raw) {
    if (_closed || raw.isEmpty) return;
    _bridgeServer?.broadcast(raw);
    final filtered = _parser.process(raw);
    if (filtered.isEmpty) return;
    _incoming.add(
      TransportInput.takeOwned(filtered.asUnmodifiableView()),
    );
  }

  void _fail(
    String reason, {
    TransportDisconnectKind disconnectKind = TransportDisconnectKind.normal,
  }) {
    if (_closed) return;
    _state = CommunicationTransportState(
      writable: false,
      closed: true,
      disconnectKind: disconnectKind,
      detail: _state.detail,
      error: reason,
    );
    _states.add(_state);
  }

  @override
  CommunicationTransportState get state => _state;

  @override
  Stream<TransportInput> get incoming => _incoming.stream;

  @override
  Stream<CommunicationTransportState> get states => _states.stream;

  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) {
    if (_closed || !_state.writable) {
      return Future.value(
        SerialWriteResult.failure('RTT 未连接', acceptedBytes: 0),
      );
    }
    return _adapter.writeChannel(_downChannel, bytes, timeoutMs);
  }

  RttRuntimeSnapshot readSnapshot() => RttRuntimeSnapshot(
    backend: _adapter.backend,
    controlBlockAddress: _controlBlockAddress,
    upChannel: _upChannel,
    downChannel: _downChannel,
    upChannelCount: _upChannelCount,
    downChannelCount: _downChannelCount,
    virtualTerminal: _parser.filterTerminal,
    virtualTerminals: _parser.filterTerminals,
    activeTerminal: _parser.activeTerminal,
    halted: _halted,
    supportsTargetControl: _adapter.supportsTargetControl,
    supportsServerShare: _adapter.supportsServerShare,
    serverRunning: _bridgeServer?.isRunning ?? false,
    serverPort: _bridgeServer?.boundPort ?? 19021,
    serverClients: _bridgeServer?.clientCount ?? 0,
    endpoint: _adapter.endpoint,
    targetDevice: _adapter.targetDevice,
  );

  Future<RttRuntimeSnapshot> applyPatch(RttRuntimePatch patch) async {
    if (patch.setVirtualTerminals) {
      _parser.filterTerminals = patch.virtualTerminals;
    } else if (patch.setVirtualTerminal) {
      _parser.filterTerminal = patch.virtualTerminal;
    }
    final nextUp = patch.upChannel;
    final nextDown = patch.downChannel;
    if ((nextUp != null && nextUp >= 0 && nextUp <= 15) ||
        (nextDown != null && nextDown >= 0 && nextDown <= 15)) {
      if (nextUp != null && nextUp >= 0 && nextUp <= 15) {
        _upChannel = nextUp;
        _parser.enabled = nextUp == 0;
        _parser.reset();
      }
      if (nextDown != null && nextDown >= 0 && nextDown <= 15) {
        _downChannel = nextDown;
      }
      if (_adapter.supportsChannelSwitch) {
        await _adapter.setChannels(
          upChannel: _upChannel,
          downChannel: _downChannel,
        );
      }
    }
    if (patch.action case final action?) {
      if (action == RttRuntimeAction.startServer && _adapter.supportsServerShare) {
        final port = patch.serverPort ?? 19021;
        _bridgeServer ??= RttTcpBridgeServer(
          port: port,
          onClientWrite: (bytes) async {
            await write(bytes, 2000);
          },
        );
        await _bridgeServer!.start(overridePort: port);
      } else if (action == RttRuntimeAction.stopServer) {
        await _bridgeServer?.stop();
      } else {
        final res = await _adapter.performAction(action);
        if (res.halted != null) _halted = res.halted!;
        if (res.controlBlockAddress != null) {
          _controlBlockAddress = res.controlBlockAddress!;
        }
        if (res.upChannelCount != null) _upChannelCount = res.upChannelCount!;
        if (res.downChannelCount != null) {
          _downChannelCount = res.downChannelCount!;
        }
      }
    }
    return readSnapshot();
  }

  @override
  Map<String, dynamic> get runtimeSchema => {
    'kind': 'rtt',
    'backend': _adapter.backend.name,
    'supportsTargetControl': _adapter.supportsTargetControl,
    'supportsChannelSwitch': _adapter.supportsChannelSwitch,
    'supportsVirtualTerminal': true,
    'supportsServerShare': _adapter.supportsServerShare,
  };

  @override
  Future<Map<String, dynamic>> readRuntime() async => readSnapshot().toMap();

  @override
  Future<Map<String, dynamic>> writeRuntime(Map<String, dynamic> patch) async =>
      (await applyPatch(RttRuntimePatch.fromMap(patch))).toMap();

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _bridgeServer?.stop();
    _bridgeServer = null;
    await _rxSub?.cancel();
    await _errSub?.cancel();
    _rxSub = null;
    _errSub = null;
    await _adapter.close();
    _state = CommunicationTransportState(
      writable: false,
      closed: true,
      detail: _state.detail,
    );
    await _incoming.close();
    await _states.close();
  }
}
