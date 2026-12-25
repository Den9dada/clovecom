// 网络接口传输实现（dart:io 原生，零新增依赖），直接满足 CommunicationTransport 缝。

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../../../../shared/transport/recording.dart' show TransportInput;
import '../../domain/interface_params.dart';
import '../serial/serial_write_result.dart';
import '../transport_contract.dart';

/// SO_BROADCAST 在 Windows/Linux/macOS 均为 0x20
const int _kSoBroadcast = 0x20;

/// 把 InternetAddress 字符串或"自动"哨兵解析为绑定/源地址。
InternetAddress? _bindAddressOf(String nicKey, {String autoValue = '0.0.0.0'}) {
  if (nicKey.isEmpty) return InternetAddress.tryParse(autoValue);
  return InternetAddress.tryParse(nicKey);
}

class _NetworkStreamPump {
  _NetworkStreamPump(this._state);

  final _incoming = StreamController<TransportInput>.broadcast(sync: true);
  final _states = StreamController<CommunicationTransportState>.broadcast();
  CommunicationTransportState _state;
  StreamSubscription<dynamic>? _source;
  bool _closed = false;

  CommunicationTransportState get state => _state;
  Stream<TransportInput> get incoming => _incoming.stream;
  Stream<CommunicationTransportState> get states => _states.stream;
  bool get hasIncomingListener => !_closed && _incoming.hasListener;

  void updateState(CommunicationTransportState next) {
    _state = next;
    if (!_closed) _states.add(next);
  }

  void feedOwned(Uint8List bytes, {String? peer, bool datagram = false}) {
    if (!_closed) {
      _incoming.add(
        TransportInput.takeOwned(
          bytes.asUnmodifiableView(),
          peer: peer,
          datagram: datagram,
        ),
      );
    }
  }

  /// 登记字节源订阅，shutdown 时统一取消（防 UDP 暂停泄漏）。
  void attachSource(StreamSubscription subscription) {
    _source?.cancel();
    _source = subscription;
  }

  Future<void> shutdown() async {
    if (_closed) return;
    _closed = true;
    await _source?.cancel();
    await _incoming.close();
    await _states.close();
  }
}

/// 一次打开的取消信号；登记真实连接任务，取消不冒充资源回收完成。
class TcpConnectCancellation {
  ConnectionTask<Socket>? _task;
  bool _cancelled = false;
  void cancel() {
    _cancelled = true;
    _task?.cancel();
  }

  void attach(ConnectionTask<Socket> task) {
    _task = task;
    if (_cancelled) task.cancel();
  }

  void detach() {
    _task = null;
  }
}

/// TCP客户端：连接远端，可选绑定本机网卡作为源出口。
class TcpClientTransport implements CommunicationTransport {
  TcpClientTransport._(this._socket, this._pump);

  final Socket _socket;
  final _NetworkStreamPump _pump;
  Future<void>? _closing;

  static Future<TcpClientTransport> connect(
    TcpClientPrefs prefs, {
    Duration timeout = const Duration(seconds: 3),
    TcpConnectCancellation? cancellation,
    String? localEndpoint,
  }) async {
    final source = _bindAddressOf(prefs.nicKey);
    final task = await Socket.startConnect(
      prefs.remoteHost.trim(),
      prefs.remotePort,
      sourceAddress: prefs.nicKey.isEmpty ? null : source,
      // 本地端口 0 = 系统分配
      sourcePort: prefs.localPort,
    );
    final signal = cancellation ?? TcpConnectCancellation();
    // 先观察 socket Future，再触发可能同步完成的取消。
    final socketFuture = task.socket;
    signal.attach(task);
    final deadline = Timer(timeout, signal.cancel);
    late final Socket socket;
    try {
      socket = await socketFuture;
    } finally {
      deadline.cancel();
      signal.detach();
    }
    final peer = '${socket.remoteAddress.address}:${socket.remotePort}';
    final pump = _NetworkStreamPump(
      CommunicationTransportState(
        writable: true,
        peer: peer,
        detail: localEndpoint,
      ),
    );
    final transport = TcpClientTransport._(socket, pump);
    transport._attach(localEndpoint: localEndpoint);
    return transport;
  }

  void _attach({String? localEndpoint}) {
    _socket.done.then(
      (_) {
        _pump.updateState(
          CommunicationTransportState(
            writable: false,
            closed: true,
            detail: localEndpoint,
          ),
        );
        unawaited(_pump.shutdown());
      },
      onError: (Object error) {
        _pump.updateState(
          CommunicationTransportState(writable: false, error: '$error'),
        );
        unawaited(_pump.shutdown());
      },
    );
    _pump.attachSource(
      _socket.listen(
        (bytes) => _pump.feedOwned(bytes, peer: _pump.state.peer),
        onDone: () {
          _pump.updateState(
            CommunicationTransportState(
              writable: false,
              closed: true,
              detail: localEndpoint,
            ),
          );
          _socket.destroy();
          unawaited(_pump.shutdown());
        },
        onError: (Object error) {
          _pump.updateState(
            CommunicationTransportState(writable: false, error: '$error'),
          );
          unawaited(_pump.shutdown());
        },
        cancelOnError: false,
      ),
    );
  }

  @override
  CommunicationTransportState get state => _pump.state;

  @override
  Stream<TransportInput> get incoming => _pump.incoming;

  @override
  Stream<CommunicationTransportState> get states => _pump.states;

  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) async {
    if (!state.writable) {
      return SerialWriteResult.failure('当前链路不可发送', acceptedBytes: 0);
    }
    try {
      _socket.add(bytes);
      await _socket.flush();
      return SerialWriteResult.success(bytes.length);
    } catch (error) {
      return SerialWriteResult.failure('$error');
    }
  }

  @override
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _socket.destroy();
    _pump.updateState(
      const CommunicationTransportState(writable: false, closed: true),
    );
    await _pump.shutdown();
  }
}

/// TCP服务端：监听并只接受一个客户端，占线时新连接直接拒绝。
/// 对端断开后回到等待状态，可再次接受连接。
class TcpServerTransport implements CommunicationTransport {
  TcpServerTransport._(this._server, this._pump, this._localEndpoint);

  final ServerSocket _server;
  final _NetworkStreamPump _pump;
  final String _localEndpoint;
  Socket? _client;
  Future<void>? _closing;

  /// 实际监听端口（localPort 为 0 时由系统分配，测试与状态展示用）。
  int get boundPort => _server.port;

  static Future<TcpServerTransport> listen(
    TcpServerPrefs prefs, {
    String? localEndpoint,
  }) async {
    final address = _bindAddressOf(prefs.nicKey) ?? InternetAddress.anyIPv4;
    final server = await ServerSocket.bind(
      address,
      prefs.localPort,
      shared: false,
    );
    final endpoint = localEndpoint ?? '${address.address}:${server.port}';
    final pump = _NetworkStreamPump(
      CommunicationTransportState(
        writable: false,
        listening: true,
        detail: endpoint,
      ),
    );
    final transport = TcpServerTransport._(server, pump, endpoint);
    transport._acceptLoop();
    return transport;
  }

  void _acceptLoop() {
    _server.listen(
      (client) {
        if (_client != null) {
          // 单客户端占用中，直接拒绝后来的连接
          client.destroy();
          return;
        }
        _client = client;
        final peer = '${client.remoteAddress.address}:${client.remotePort}';
        client.listen(
          (data) {
            if (identical(_client, client)) {
              _pump.feedOwned(data, peer: peer);
            }
          },
          onDone: () {
            if (!identical(_client, client)) return;
            _client = null;
            _pump.updateState(
              CommunicationTransportState(
                writable: false,
                listening: true,
                detail: _localEndpoint,
              ),
            );
          },
          onError: (Object error) {
            if (!identical(_client, client)) return;
            client.destroy();
            _client = null;
            _pump.updateState(
              CommunicationTransportState(
                writable: false,
                listening: true,
                detail: _localEndpoint,
              ),
            );
          },
          cancelOnError: false,
        );
        _pump.updateState(
          CommunicationTransportState(
            writable: true,
            listening: true,
            peer: peer,
            detail: _localEndpoint,
          ),
        );
      },
      onError: (Object error) {
        _pump.updateState(
          CommunicationTransportState(writable: false, error: '$error'),
        );
      },
    );
  }

  @override
  CommunicationTransportState get state => _pump.state;

  @override
  Stream<TransportInput> get incoming => _pump.incoming;

  @override
  Stream<CommunicationTransportState> get states => _pump.states;

  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) async {
    final client = _client;
    if (!state.writable || client == null) {
      return SerialWriteResult.failure('当前链路不可发送', acceptedBytes: 0);
    }
    try {
      client.add(bytes);
      await client.flush();
      return SerialWriteResult.success(bytes.length);
    } catch (error) {
      return SerialWriteResult.failure('$error');
    }
  }

  @override
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _client?.destroy();
    _client = null;
    await _server.close();
    _pump.updateState(
      const CommunicationTransportState(writable: false, closed: true),
    );
    await _pump.shutdown();
  }
}

/// 系统已明确报告数据报接受数量；失败仍保留实际计数。
class DatagramSendException implements Exception {
  const DatagramSendException(this.acceptedBytes, this.requestedBytes);
  final int acceptedBytes, requestedBytes;
  @override
  String toString() => 'UDP 未完整接受：$acceptedBytes/$requestedBytes 字节';
}

/// UDP传输：单播/广播。接收来自任意对端的数据报；发送使用配置的目的地址。
class UdpTransport implements CommunicationTransport {
  UdpTransport._(this._socket, this._prefs, this._target, this._pump);

  final RawDatagramSocket _socket;
  final UdpPrefs _prefs;
  final InternetAddress? _target;
  final _NetworkStreamPump _pump;
  Future<void>? _closing;

  /// 实际绑定的本地端口（localPort 传 0 时由系统分配）。
  int get boundPort => _socket.port;

  static Future<UdpTransport> open(
    UdpPrefs prefs, {
    String? localEndpoint,
    Future<RawDatagramSocket> Function(InternetAddress, int)? bindSocket,
  }) async {
    final address = _bindAddressOf(prefs.nicKey) ?? InternetAddress.anyIPv4;
    final socket = await (bindSocket ?? RawDatagramSocket.bind)(
      address,
      prefs.localPort,
    );
    if (prefs.mode == UdpMode.broadcast) {
      // dart:io 无 setBroadcast，经原生选项打开 SO_BROADCAST
      socket.setRawOption(
        RawSocketOption.fromInt(RawSocketOption.levelSocket, _kSoBroadcast, 1),
      );
    }
    InternetAddress? target;
    if (prefs.hasValidTarget) {
      target = InternetAddress.tryParse(prefs.targetHost.trim());
    }
    final endpoint = localEndpoint ?? '${address.address}:${socket.port}';
    final pump = _NetworkStreamPump(
      CommunicationTransportState(writable: true, detail: endpoint),
    );
    final transport = UdpTransport._(socket, prefs, target, pump);
    transport._readLoop();
    return transport;
  }

  void _readLoop() {
    _pump.attachSource(
      _socket.listen(
        (event) {
          if (event != RawSocketEvent.read) return;
          for (var n = 0; n < 64; n++) {
            final datagram = _socket.receive();
            if (datagram == null) break;
            if (!_pump.hasIncomingListener) continue;
            // RawDatagramSocket.receive() 每次返回独立的 Uint8List 报文，直接移交所有权避免二次拷贝。
            _pump.feedOwned(
              datagram.data,
              peer: '${datagram.address.address}:${datagram.port}',
              datagram: true,
            );
          }
        },
        onError: (Object error) {
          _pump.updateState(
            CommunicationTransportState(writable: false, error: '$error'),
          );
          unawaited(_pump.shutdown());
        },
      ),
    );
  }

  @override
  CommunicationTransportState get state => _pump.state;

  @override
  Stream<TransportInput> get incoming => _pump.incoming;

  @override
  Stream<CommunicationTransportState> get states => _pump.states;

  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) async {
    if (!state.writable) {
      return SerialWriteResult.failure('当前链路不可发送', acceptedBytes: 0);
    }
    final target = _target;
    if (target == null) {
      return SerialWriteResult.failure('需要先配置有效的目的地址与端口', acceptedBytes: 0);
    }
    try {
      final accepted = _socket.send(bytes, target, _prefs.targetPort);
      if (accepted != bytes.length) {
        final err = DatagramSendException(accepted, bytes.length);
        return SerialWriteResult.failure(
          '$err',
          acceptedBytes: err.acceptedBytes,
        );
      }
      return SerialWriteResult.success(bytes.length);
    } catch (error) {
      return SerialWriteResult.failure('$error');
    }
  }

  @override
  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _socket.close();
    _pump.updateState(
      const CommunicationTransportState(writable: false, closed: true),
    );
    await _pump.shutdown();
  }
}
