import 'dart:convert';
import 'dart:io';

import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom_core/clovecom_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GUI CommRpcServer 与 CommunicationSessions 联动：CLI 连接自动开标签且实时记录 TX/RX', () async {
    final dataDir = await Directory.systemTemp.createTemp('clovecom-gui-sync-');
    final historyDir = await Directory.systemTemp.createTemp(
      'clovecom-gui-history-',
    );
    addTearDown(() async {
      if (await dataDir.exists()) await dataDir.delete(recursive: true);
      if (await historyDir.exists()) await historyDir.delete(recursive: true);
    });

    final echoServer = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(echoServer.close);
    echoServer.listen((socket) {
      socket.listen((data) => socket.add([...data, 0xEE]));
    });

    final runtime = CommunicationRuntime();
    final protocolLibrary = ProtocolLibrary();
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
      protocolLibrary: protocolLibrary,
      historyRoot: () async => historyDir,
    );
    await sessions.ready;
    addTearDown(() async {
      sessions.dispose();
      protocolLibrary.dispose();
      await runtime.dispose();
    });

    final rpc = CommRpcServer.forGui(
      dataDir: dataDir,
      runtime: runtime,
      protocolLibrary: protocolLibrary,
    );
    await rpc.start();
    addTearDown(rpc.shutdown);

    final http = HttpClient();
    addTearDown(() => http.close(force: true));

    Future<Map<String, dynamic>> postJson(
      String path,
      Map<String, Object?> body,
    ) async {
      final req = await http.postUrl(Uri.http('127.0.0.1:${rpc.port}', path));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${rpc.token}');
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
      final res = await req.close();
      final text = await utf8.decoder.bind(res).join();
      expect(res.statusCode, HttpStatus.ok, reason: text);
      return Map<String, dynamic>.from(jsonDecode(text) as Map);
    }

    // 1. CLI 通过 RPC 在 GUI 中建立新连接
    final def = ConnectionDefinition.network(
      id: 'cli-tcp-1',
      name: 'tcp://127.0.0.1:${echoServer.port}',
      protocol: InterfaceProtocol.tcpClient,
      tcpClient: TcpClientPrefs(
        remoteHost: '127.0.0.1',
        remotePort: echoServer.port,
      ),
    );
    final connectRes = await postJson('/connect', {
      'session': 'term-1',
      'target': 'tcp://127.0.0.1:${echoServer.port}',
      'alias': 'board1',
      'definition': encodeDefinitionForDaemon(def),
    });
    expect(connectRes['ok'], isTrue);

    // GUI CommunicationSessions 应已自动打开对应会话标签
    final session = sessions[def.id];
    expect(session, isNotNull);

    // 2. CLI 通过 RPC 发送数据并等待回显
    final sendRes = await postJson('/send', {
      'session': 'term-1',
      'target': 'board1',
      'bytesBase64': base64Encode([0xAA, 0x55]),
      'waitMs': 200,
    });
    expect(sendRes['ok'], isTrue);
    expect(sendRes['receivedHex'], 'AA 55 EE');

    // 等待 CommunicationSessions 接收批次合批排空（12ms 节拍）
    await Future<void>.delayed(const Duration(milliseconds: 60));

    // GUI 会话视图记录与统计字节数应实时同步
    expect(session!.sentBytes, 2);
    expect(session.receivedBytes, 3);
    expect(session.latest.any((r) => r.sent), isTrue);
    expect(session.latest.any((r) => !r.sent && r.packet != null), isTrue);
  });
}
