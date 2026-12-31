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
    this.channels,
  });

  final bool? halted;
  final String? controlBlockAddress;
  final RttChannels? channels;
}

typedef RttBackendInput = ({Uint8List bytes, int? channel});

/// 两个可切换的后端都必须回传实际选定的通道。无可信回执时由调用方独立查询。
RttChannelSelection decodeRttSelection(Map<String, dynamic> response) {
  if (response['timeout'] == true) throw TimeoutException('RTT 通道切换超时');
  if (response['ok'] == false) {
    throw StateError(response['error']?.toString() ?? 'RTT 驱动拒绝切换通道');
  }
  if (response['ok'] != true || response['upChannel'] is! int ||
      !response.containsKey('downChannel') ||
      (response['downChannel'] != null && response['downChannel'] is! int)) {
    throw TimeoutException('RTT 驱动未确认通道');
  }
  return (up: response['upChannel'] as int, down: response['downChannel'] as int?);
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
  RttChannels get channels;
  bool get supportsTargetControl;
  bool get supportsChannelSwitch;
  bool get supportsServerShare;
  bool get supportsFlash;
  String? get endpoint;
  String? get targetDevice;

  Stream<RttBackendInput> get rawIncoming;
  Stream<RttBackendFailure> get errors;
  Stream<String> get flashLogs => const Stream.empty();

  Future<SerialWriteResult> writeChannel(
    int downChannel,
    Uint8List bytes,
    int timeoutMs,
  );

  Future<RttChannelSelection> setChannels(RttChannelSelection requested);
  Future<RttChannelSelection> readChannels();

  Future<RttBackendActionResult> performAction(RttRuntimeAction action);

  Future<RttBackendActionResult> flashFirmware({
    required String firmwarePath,
    String? baseAddress,
  });

  Future<void> close();
}

/// 单一深 RTT 运行时模块：统一实现 [CommunicationTransport] 与 [RuntimeControlCommunicationTransport]。
///
/// 集中承载：
/// - 原始字节 → 本地 RTT Server 广播（[RttTcpBridgeServer]）→ Channel 0 虚拟终端解析（[RttVirtualTerminalParser]）→ `TransportInput` 零拷贝投递；
/// - 强类型 [RttRuntimeSnapshot] / [RttRuntimePatch] 运行时状态与指令分发；
/// - 统一错误收敛与幂等关闭回收。
class RttSessionTransport
    implements
        CommunicationTransport,
        RuntimeControlCommunicationTransport,
        RuntimeLogCommunicationTransport {
  RttSessionTransport({
    required RttBackendAdapter adapter,
    required RttInterfaceParams params,
  }) : _adapter = adapter,
       _channels = adapter.channels,
       _selection = adapter.supportsChannelSwitch
           ? adapter.channels.selection(params.upChannel, params.downChannel)
           : (up: 0, down: 0),
       _controlBlockAddress = adapter.controlBlockAddress {
    _publishState(notify: false);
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
  final _parser = RttVirtualTerminalParser();
  final _incoming = StreamController<TransportInput>.broadcast(sync: true);
  final _states = StreamController<CommunicationTransportState>.broadcast();
  StreamSubscription<RttBackendInput>? _rxSub;
  StreamSubscription<RttBackendFailure>? _errSub;
  RttTcpBridgeServer? _bridgeServer;
  late CommunicationTransportState _state;
  String _controlBlockAddress;
  RttChannels _channels;
  RttChannelSelection _selection;
  RttChannelStatus _status = RttChannelStatus.confirmed;
  bool _halted = false;
  bool _closed = false;
  bool _controlling = false;
  int _writes = 0;
  Completer<void>? _drained;
  int? _lastRxChannel;

  bool get hasBridgeClients => (_bridgeServer?.clientCount ?? 0) > 0;
  bool get busy => _controlling || hasBridgeClients || _writes > 0;
  RttChannelSelection get selectedChannels => _selection;

  void _publishState({bool notify = true}) {
    if (_closed || (notify && _state.closed)) return;
    final problem = switch (_status) {
      RttChannelStatus.unknown => 'RTT 通道未确认，请重新连接',
      RttChannelStatus.switching => '正在切换 RTT 通道',
      _ when !_channels.up.contains(_selection.up) => 'RTT 上行通道不可用，请重新选择',
      _ when !_channels.down.contains(_selection.down) => 'RTT 下行通道不可用，当前只读',
      _ => null,
    };
    _state = CommunicationTransportState(
      writable: problem == null,
      detail: problem ?? _adapter.detail,
    );
    if (notify) _states.add(_state);
  }

  void _onRawBytes(RttBackendInput input) {
    if (_closed || _state.closed || input.bytes.isEmpty) return;
    final channel = input.channel;
    if (channel == null || !_channels.up.contains(channel)) {
      // 不把未知数据插入虚拟终端转义序列，也不向桥接客户端转发。
      _parser.reset();
      _incoming.add(TransportInput.takeOwned(input.bytes, sourceUnconfirmed: true));
      return;
    }
    if (_lastRxChannel != channel) {
      _parser.reset();
      _lastRxChannel = channel;
    }
    _bridgeServer?.broadcast(input.bytes);
    final bytes = channel == 0 ? _parser.process(input.bytes) : input.bytes;
    if (bytes.isNotEmpty) _incoming.add(TransportInput.takeOwned(bytes));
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
  Stream<String> get runtimeLogs => _adapter.flashLogs;

  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) async {
    final down = _selection.down;
    if (_closed || _state.closed || !_state.writable || down == null ||
        _status != RttChannelStatus.confirmed) {
      return SerialWriteResult.failure(
        _closed || _state.closed ? 'RTT 未连接' :
          _status == RttChannelStatus.switching ? '正在切换 RTT 通道' :
          _state.detail ?? 'RTT 当前只读', acceptedBytes: 0,
      );
    }
    _writes++;
    var settling = false;
    try {
      final result = await _adapter.writeChannel(down, bytes, timeoutMs);
      if (result.needsSettlement) {
        settling = true;
        unawaited(result.settled.then((_) => _finishWrite(), onError: (Object _) => _finishWrite()));
      }
      return result;
    } finally {
      if (!settling) _finishWrite();
    }
  }

  void _finishWrite() {
    if (--_writes == 0) {
      _drained?.complete();
      _drained = null;
      if (!_closed && !_state.closed) _states.add(_state);
    }
  }

  RttRuntimeSnapshot readSnapshot() => RttRuntimeSnapshot(
    backend: _adapter.backend,
    controlBlockAddress: _controlBlockAddress,
    upChannel: _selection.up,
    downChannel: _selection.down,
    channels: _channels,
    channelStatus: _status,
    supportsChannelSwitch: _adapter.supportsChannelSwitch,
    virtualTerminal: _parser.filterTerminal,
    virtualTerminals: _parser.filterTerminals,
    activeTerminal: _parser.activeTerminal,
    halted: _halted,
    supportsTargetControl: _adapter.supportsTargetControl,
    supportsServerShare: _adapter.supportsServerShare,
    supportsFlash: _adapter.supportsFlash,
    serverRunning: _bridgeServer?.isRunning ?? false,
    serverPort: _bridgeServer?.boundPort ?? 19021,
    serverClients: _bridgeServer?.clientCount ?? 0,
    endpoint: _adapter.endpoint,
    targetDevice: _adapter.targetDevice,
  );

  Future<void> _switchChannels(RttRuntimePatch patch) async {
    if (!_adapter.supportsChannelSwitch) throw UnsupportedError('当前驱动使用固定 RTT 通道');
    if (_status == RttChannelStatus.unknown) throw StateError('RTT 通道未确认，请重新连接');
    if (hasBridgeClients) throw StateError('桥接客户端正在使用 RTT 通道');
    final next = (up: patch.upChannel ?? _selection.up, down: patch.downChannel ?? _selection.down);
    if (!_channels.up.contains(next.up) ||
        (next.down != null && !_channels.down.contains(next.down))) {
      throw StateError('RTT 通道不存在，请重新选择');
    }
    if (next == _selection) return;
    _status = RttChannelStatus.switching;
    try {
      if (_writes > 0) await (_drained ??= Completer<void>()).future;
      if (_closed || _state.closed) throw StateError('RTT 已断开');
      // 对超时指令只查询一次，不把同一条切换命令重发给探针。
      RttChannelSelection? actual;
      try {
        actual = await _adapter.setChannels(next).timeout(const Duration(seconds: 6));
      } on TimeoutException {
        if (!_closed && !_state.closed) {
          try {
            actual = await _adapter.readChannels().timeout(const Duration(seconds: 6));
          } catch (_) {
            // 查不到状态与明确拒绝含义不同，须停止下行发送。
          }
        }
      }
      if (_closed || _state.closed) throw StateError('RTT 已断开');
      if (actual == _selection) throw StateError('RTT 驱动未切换通道');
      if (actual != next) {
        _status = RttChannelStatus.unknown;
        throw StateError('RTT 通道未确认，请重新连接');
      }
      if (_selection.up != next.up && _lastRxChannel != next.up) _parser.reset();
      _selection = next;
    } finally {
      if (_status == RttChannelStatus.switching) _status = RttChannelStatus.confirmed;
      _publishState();
    }
  }

  Future<RttRuntimeSnapshot> applyPatch(RttRuntimePatch patch) async {
    if (_closed || _state.closed) throw StateError('RTT 已断开');
    if (_controlling) throw StateError('RTT 控制操作尚未完成');
    _controlling = true;
    try {
      if (patch.upChannel != null || patch.downChannel != null) {
        await _switchChannels(patch);
      }
      return await _applyControls(patch);
    } finally {
      _controlling = false;
      _publishState();
    }
  }

  Future<RttRuntimeSnapshot> _applyControls(RttRuntimePatch patch) async {
    if (patch.setVirtualTerminals) {
      _parser.filterTerminals = patch.virtualTerminals;
    } else if (patch.setVirtualTerminal) {
      _parser.filterTerminal = patch.virtualTerminal;
    }
    if (patch.action case final action?) {
      if (action == RttRuntimeAction.startServer && _adapter.supportsServerShare) {
        final port = patch.serverPort ?? 19021;
        _bridgeServer ??= RttTcpBridgeServer(
          port: port,
          allowClient: () => !_closed && _status == RttChannelStatus.confirmed,
          onClientsChanged: _publishState,
          onClientWrite: (bytes) async {
            final result = await write(bytes, 2000);
            if (!result.succeeded) throw StateError(result.reason ?? 'RTT 桥接发送失败');
          },
        );
        await _bridgeServer!.start(overridePort: port);
      } else if (action == RttRuntimeAction.stopServer) {
        await _bridgeServer?.stop();
      } else if (action == RttRuntimeAction.flashFirmware) {
        if (!_adapter.supportsFlash) {
          throw UnsupportedError('当前 RTT 后端不支持固件烧录');
        }
        final firmwarePath = patch.firmwarePath?.trim() ?? '';
        if (firmwarePath.isEmpty) {
          throw ArgumentError('缺少固件文件路径');
        }
        final res = await _adapter.flashFirmware(
          firmwarePath: firmwarePath,
          baseAddress: patch.flashBaseAddress,
        );
        _applyActionResult(res, defaultHalted: false);
      } else {
        final res = await _adapter.performAction(action);
        _applyActionResult(res);
      }
    }
    return readSnapshot();
  }

  void _applyActionResult(RttBackendActionResult res, {bool? defaultHalted}) {
    final nextHalted = res.halted ?? defaultHalted;
    if (nextHalted != null) _halted = nextHalted;
    if (res.controlBlockAddress != null) {
      _controlBlockAddress = res.controlBlockAddress!;
    }
    if (res.channels case final channels?) {
      _channels = channels;
      _selection = channels.selection(_selection.up, _selection.down);
    }
  }

  @override
  Map<String, dynamic> get runtimeSchema => {
    'kind': 'rtt',
    'backend': _adapter.backend.name,
    'supportsTargetControl': _adapter.supportsTargetControl,
    'supportsChannelSwitch': _adapter.supportsChannelSwitch,
    'supportsVirtualTerminal': true,
    'supportsServerShare': _adapter.supportsServerShare,
    'supportsFlash': _adapter.supportsFlash,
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
