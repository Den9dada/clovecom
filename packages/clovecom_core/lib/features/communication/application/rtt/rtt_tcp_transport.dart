import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../../shared/transport/rtt_params.dart';
import '../network/network_transports.dart' show TcpConnectCancellation;
import '../serial/serial_write_result.dart';
import 'rtt_runtime_contract.dart';
import 'rtt_session_transport.dart';

/// 本地 RTT Server (TCP) 窄后端适配器（如 J-Link `127.0.0.1:19021` 或 OpenOCD `rtt server`）。
class RttTcpBackendAdapter implements RttBackendAdapter {
  RttTcpBackendAdapter._(this._socket, this._params) {
    _socket.setOption(SocketOption.tcpNoDelay, true);
    _sub = _socket.listen(
      (chunk) {
        if (!_closed && chunk.isNotEmpty) _rawIncoming.add((bytes: chunk, channel: 0));
      },
      onError: (Object error) {
        if (!_closed) _errors.add(RttBackendFailure('RTT TCP 连接异常：$error'));
      },
      onDone: () {
        if (!_closed) _errors.add(const RttBackendFailure('对端已关闭 RTT TCP 连接'));
      },
      cancelOnError: true,
    );
  }

  final Socket _socket;
  final RttInterfaceParams _params;
  final _rawIncoming = StreamController<RttBackendInput>.broadcast(sync: true);
  final _errors = StreamController<RttBackendFailure>.broadcast();
  StreamSubscription<Uint8List>? _sub;
  bool _closed = false;

  static Future<RttTcpBackendAdapter> connect(
    RttInterfaceParams params, {
    TcpConnectCancellation? cancellation,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final host = params.tcpHost.trim();
    final port = params.tcpPort;
    final task = await Socket.startConnect(host, port);
    cancellation?.attach(task);
    try {
      final socket = await task.socket.timeout(timeout);
      cancellation?.detach();
      final adapter = RttTcpBackendAdapter._(socket, params);
      adapter._sendControlBlockDirective();
      return adapter;
    } catch (_) {
      cancellation?.detach();
      rethrow;
    }
  }

  void _sendControlBlockDirective() {
    if (_closed) return;
    if (_params.controlBlockMode == RttControlBlockMode.exact) {
      final addr = RttInterfaceParams.parseAddress(_params.controlBlockAddress);
      if (addr != null) {
        final hex = '0x${addr.toRadixString(16).toUpperCase()}';
        _socket.add(ascii.encode('SetRTTAddr;$hex\r\n'));
      }
    } else if (_params.controlBlockMode == RttControlBlockMode.range) {
      final start = RttInterfaceParams.parseAddress(
        _params.controlBlockAddress,
      );
      final size = RttInterfaceParams.parseAddress(
        _params.controlBlockRangeSize,
      );
      if (start != null && size != null && size > 0) {
        final startHex = '0x${start.toRadixString(16).toUpperCase()}';
        final sizeHex = '0x${size.toRadixString(16).toUpperCase()}';
        _socket.add(ascii.encode('SetRTTSearchRanges;$startHex,$sizeHex\r\n'));
      }
    }
  }

  @override
  RttBackendKind get backend => RttBackendKind.tcpServer;

  @override
  String get peer => '${_params.tcpHost.trim()}:${_params.tcpPort}';

  @override
  String get detail => 'RTT TCP · $peer';

  @override
  String get controlBlockAddress =>
      _params.controlBlockMode == RttControlBlockMode.exact
      ? _params.controlBlockAddress.trim()
      : '由外部 RTT Server 托管';

  @override
  RttChannels get channels => RttChannels.fixed;

  @override
  bool get supportsTargetControl => false;

  @override
  bool get supportsChannelSwitch => false;

  @override
  bool get supportsServerShare => false;

  @override
  bool get supportsFlash => false;

  @override
  String? get endpoint => peer;

  @override
  String? get targetDevice => null;

  @override
  Stream<RttBackendInput> get rawIncoming => _rawIncoming.stream;

  @override
  Stream<RttBackendFailure> get errors => _errors.stream;

  @override
  Stream<String> get flashLogs => const Stream.empty();

  @override
  Future<SerialWriteResult> writeChannel(
    int downChannel,
    Uint8List bytes,
    int timeoutMs,
  ) async {
    if (_closed) {
      return SerialWriteResult.failure('RTT TCP 未连接', acceptedBytes: 0);
    }
    try {
      _socket.add(bytes);
      await _socket.flush().timeout(
        Duration(milliseconds: timeoutMs.clamp(200, 30000)),
      );
      return SerialWriteResult.success(bytes.length);
    } catch (error) {
      if (!_closed) {
        _errors.add(RttBackendFailure('RTT TCP 连接已断开：$error'));
      }
      return SerialWriteResult.failure(
        'RTT TCP 发送失败：$error',
        acceptedBytes: 0,
      );
    }
  }

  @override
  Future<RttChannelSelection> setChannels(RttChannelSelection requested) async =>
      throw UnsupportedError('本地 RTT Server 使用固定通道');

  @override
  Future<RttChannelSelection> readChannels() async => (up: 0, down: 0);

  @override
  Future<RttBackendActionResult> performAction(RttRuntimeAction action) async {
    if (action == RttRuntimeAction.rescanCb) {
      _sendControlBlockDirective();
    }
    return const RttBackendActionResult();
  }

  @override
  Future<RttBackendActionResult> flashFirmware({
    required String firmwarePath,
    String? baseAddress,
  }) => Future.error(UnsupportedError('本地 RTT Server (TCP) 模式不支持内置烧录'));

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _sub?.cancel();
    _sub = null;
    try {
      _socket.destroy();
    } catch (_) {}
    await _rawIncoming.close();
    await _errors.close();
  }
}
