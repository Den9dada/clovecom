import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// 内置本地 RTT TCP Server 广播代理（默认监听 `127.0.0.1:19021`）。
///
/// 允许已建立的 `J-Link DLL` 或 `probe-rs` 物理探针会话把实时 RTT 字节流
/// 共享给本地其他客户端（`clovecom_cli`、Python 脚本、Telnet 客户端或另一条 TCP RTT 会话），
/// 实现“单探针多客户端并发观察与下发”。
class RttTcpBridgeServer {
  RttTcpBridgeServer({
    required this.onClientWrite,
    this.allowClient,
    this.onClientsChanged,
    this.host = '127.0.0.1',
    this.port = 19021,
  });

  final Future<void> Function(Uint8List bytes) onClientWrite;
  final bool Function()? allowClient;
  final void Function()? onClientsChanged;
  final String host;
  final int port;

  ServerSocket? _server;
  final Set<Socket> _clients = {};
  int _boundPort = 0;

  bool get isRunning => _server != null;
  int get boundPort => _boundPort;
  int get clientCount => _clients.length;

  Future<int> start({int? overridePort}) async {
    if (_server != null) return _boundPort;
    final targetPort = overridePort ?? port;
    final addr = InternetAddress.tryParse(host) ?? InternetAddress.loopbackIPv4;
    ServerSocket server;
    try {
      server = await ServerSocket.bind(addr, targetPort, shared: false);
    } on SocketException {
      if (targetPort == 0) rethrow;
      // 若默认 19021 已被 J-Link DLL 内部 Telnet Server 或其他进程占用，自动顺延。
      try {
        server = await ServerSocket.bind(addr, targetPort + 1, shared: false);
      } on SocketException {
        server = await ServerSocket.bind(addr, 0, shared: false);
      }
    }
    _server = server;
    _boundPort = server.port;
    server.listen(
      _handleClient,
      onError: (_) {},
      onDone: () {
        if (identical(_server, server)) {
          _server = null;
          _boundPort = 0;
        }
      },
    );
    return _boundPort;
  }

  void _handleClient(Socket socket) {
    if (_server == null || allowClient?.call() == false) {
      socket.destroy();
      return;
    }
    socket.setOption(SocketOption.tcpNoDelay, true);
    _clients.add(socket);
    onClientsChanged?.call();
    socket.listen(
      (chunk) {
        if (chunk.isEmpty) return;
        // 拦截 SEGGER RTT Telnet 控制命令行（不透传到芯片 Down 通道）
        if (_isTelnetControlLine(chunk)) return;
        unawaited(onClientWrite(Uint8List.fromList(chunk)).catchError((Object _) {
          _removeClient(socket);
        }));
      },
      onError: (_) => _removeClient(socket),
      onDone: () => _removeClient(socket),
      cancelOnError: true,
    );
  }

  bool _isTelnetControlLine(Uint8List bytes) {
    if (bytes.length < 10 || bytes.length > 96) return false;
    try {
      final text = ascii.decode(bytes).trim();
      return text.startsWith('SetRTTAddr;') ||
          text.startsWith('SetRTTSearchRanges;');
    } catch (_) {
      return false;
    }
  }

  void _removeClient(Socket socket) {
    if (_clients.remove(socket)) onClientsChanged?.call();
    try {
      socket.destroy();
    } catch (_) {}
  }

  /// 将上游探针收到的 RTT 字节广播给全部在线客户端。
  void broadcast(Uint8List bytes) {
    if (_clients.isEmpty || bytes.isEmpty) return;
    final stale = <Socket>[];
    for (final client in _clients) {
      try {
        client.add(bytes);
      } catch (_) {
        stale.add(client);
      }
    }
    for (final s in stale) {
      _removeClient(s);
    }
  }

  Future<void> stop() async {
    final server = _server;
    _server = null;
    _boundPort = 0;
    final copy = List<Socket>.from(_clients);
    _clients.clear();
    if (copy.isNotEmpty) onClientsChanged?.call();
    for (final s in copy) {
      try {
        s.destroy();
      } catch (_) {}
    }
    try {
      await server?.close();
    } catch (_) {}
  }
}
