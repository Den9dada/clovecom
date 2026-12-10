import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clovecom_cli/clovecom_cli.dart';
import 'package:clovecom_core/clovecom_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('--attach 场景1：CLI 复用 GUI 已打开的连接并实时同步单次/周期发送与监听', () async {
    final dataDir = await Directory.systemTemp.createTemp('clovecom-attach-s1-');
    addTearDown(() async {
      if (await dataDir.exists()) await dataDir.delete(recursive: true);
    });

    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    Socket? peer;
    server.listen((socket) {
      peer = socket;
      socket.listen((data) => socket.add([...data, 0x99]));
    });

    final guiRuntime = CommunicationRuntime();
    final guiProtocolLib = ProtocolLibrary();
    addTearDown(() async {
      guiProtocolLib.dispose();
      await guiRuntime.dispose();
    });

    final guiTxLog = <List<int>>[];
    final guiRxLog = <List<int>>[];
    var guiTxBytes = 0;
    var guiRxBytes = 0;
    final rxSub = guiRuntime.packets.listen((packet) {
      guiRxLog.add(packet.bytes.toList());
      guiRxBytes += packet.bytes.length;
    });
    addTearDown(rxSub.cancel);

    final detachWorkspace = guiRuntime.attachSessionWorkspace(
      () async {},
      onReceiveGap: (_, _) {},
      readSessionStats: (_) => (txBytes: guiTxBytes, rxBytes: guiRxBytes),
    );
    addTearDown(detachWorkspace);

    // GUI 侧先行打开连接并注册会话写观察者（模拟 OpenCommunicationSession）。
    final guiDef = ConnectionDefinition.network(
      id: 'gui-conn-1',
      name: '主控板TCP',
      protocol: InterfaceProtocol.tcpClient,
      tcpClient: TcpClientPrefs(
        remoteHost: '127.0.0.1',
        remotePort: server.port,
      ),
    );
    guiRuntime.addConnection(guiDef, persist: false);
    final stopGuiWriteObs = guiRuntime.observeTimedSessionWrites(guiDef.id, (
      bytes,
      epoch,
      timestamp,
    ) {
      guiTxLog.add(bytes.toList());
      guiTxBytes += bytes.length;
    });
    addTearDown(stopGuiWriteObs);
    await guiRuntime.openConnection(guiDef.id);

    final guiRpc = CommRpcServer.forGui(
      dataDir: dataDir,
      runtime: guiRuntime,
      protocolLibrary: guiProtocolLib,
    );
    await guiRpc.start();
    addTearDown(guiRpc.shutdown);

    expect(File(p.join(dataDir.path, guiRpcStateFileName)).existsSync(), isTrue);
    expect(
      File(p.join(dataDir.path, daemonStateFileName)).existsSync(),
      isFalse,
    );

    Future<({int code, String stdout, String stderr})> invoke(
      List<String> args,
    ) async {
      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runClovecomCli(
        ['--data-dir', dataDir.path, '--attach', ...args],
        out: out,
        err: err,
        installSignalHandlers: false,
      );
      return (code: code, stdout: out.toString(), stderr: err.toString());
    }

    // 1. status 自动看到 GUI 中已打开的连接
    final st = await invoke(['--json', 'comm', 'status']);
    expect(st.code, 0, reason: st.stderr);
    final stJson = jsonDecode(st.stdout) as Map<String, dynamic>;
    expect(stJson['mode'], 'gui');
    expect(stJson['activeAlias'], '主控板TCP');
    expect((stJson['connections'] as List).length, 1);

    // 2. CLI 通过 --attach 发送，GUI 侧写观察者与接收流实时同步收到
    final sendRes = await invoke([
      '--json',
      'comm',
      'send',
      '主控板TCP',
      '--hex',
      'AA 55',
      '--wait-ms',
      '250',
      '--expect-hex',
      'AA 55 99',
    ]);
    expect(sendRes.code, 0, reason: sendRes.stderr);
    final sendJson = jsonDecode(sendRes.stdout) as Map<String, dynamic>;
    expect(sendJson['ok'], isTrue);
    expect(sendJson['mode'], 'gui');
    expect(guiTxLog, contains(equals([0xAA, 0x55])));
    expect(guiRxLog.expand((e) => e).toList(), containsAllInOrder([0xAA, 0x55, 0x99]));

    // 3. CLI 周期发送期间不得覆盖 GUI 会话写观察者
    final txCountBefore = guiTxLog.length;
    final loopRes = await invoke([
      '--json',
      'comm',
      'send',
      '主控板TCP',
      '--hex',
      '12 34',
      '--period-ms',
      '20',
      '--count',
      '3',
    ]);
    expect(loopRes.code, 0, reason: loopRes.stderr);
    final loopJson = jsonDecode(loopRes.stdout) as Map<String, dynamic>;
    expect(loopJson['sentRounds'], 3);
    expect(guiTxLog.length - txCountBefore, greaterThanOrEqualTo(3));

    // 4. status 应反映 GUI 会话统计字节数
    final st2 = await invoke(['--json', 'comm', 'status']);
    final st2Json = jsonDecode(st2.stdout) as Map<String, dynamic>;
    final connSummary =
        (st2Json['connections'] as List).first as Map<String, dynamic>;
    expect(connSummary['txBytes'], guiTxBytes);
    expect(connSummary['rxBytes'], guiRxBytes);

    // 5. CLI watch 监听 GUI 连接的实时 RX 数据
    final watchFuture = invoke(['comm', 'watch', '主控板TCP', '--duration', '300']);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    peer?.add(Uint8List.fromList([0xCA, 0xFE]));
    final watchRes = await watchFuture;
    expect(watchRes.code, 0, reason: watchRes.stderr);
    expect(watchRes.stdout, contains('CA FE'));
  });

  test('--attach 场景2：CLI 在 GUI 中新建并打开连接、断开释放端口且不关闭 GUI', () async {
    final dataDir = await Directory.systemTemp.createTemp('clovecom-attach-s2-');
    addTearDown(() async {
      if (await dataDir.exists()) await dataDir.delete(recursive: true);
    });

    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    server.listen((socket) {
      socket.listen((data) => socket.add([...data, 0x77]));
    });

    final guiRuntime = CommunicationRuntime();
    final guiProtocolLib = ProtocolLibrary();
    addTearDown(() async {
      guiProtocolLib.dispose();
      await guiRuntime.dispose();
    });

    final openedSessionIds = <String>[];
    final detachWorkspace = guiRuntime.attachSessionWorkspace(
      () async {},
      onReceiveGap: (_, _) {},
      onEnsureSessionOpen: openedSessionIds.add,
    );
    addTearDown(detachWorkspace);

    final guiRpc = CommRpcServer.forGui(
      dataDir: dataDir,
      runtime: guiRuntime,
      protocolLibrary: guiProtocolLib,
    );
    await guiRpc.start();

    Future<({int code, String stdout, String stderr})> invoke(
      List<String> args,
    ) async {
      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runClovecomCli(
        ['--data-dir', dataDir.path, '--attach', ...args],
        out: out,
        err: err,
        installSignalHandlers: false,
      );
      return (code: code, stdout: out.toString(), stderr: err.toString());
    }

    // 1. CLI 通过 --attach comm connect 在 GUI 中新建并打开连接
    final connRes = await invoke([
      '--json',
      'comm',
      'connect',
      'tcp://127.0.0.1:${server.port}',
      '--as',
      'guiDev',
    ]);
    expect(connRes.code, 0, reason: connRes.stderr);
    final connJson = jsonDecode(connRes.stdout) as Map<String, dynamic>;
    expect(connJson['mode'], 'gui');
    final connId =
        (connJson['connection'] as Map<String, dynamic>)['connectionId']
            as String;
    expect(openedSessionIds, contains(connId));
    expect(guiRuntime.connectionFor(connId)?.connected, isTrue);

    // 2. CLI 发送并收回显
    final sendRes = await invoke([
      '--json',
      'comm',
      'send',
      'guiDev',
      '--hex',
      'DE AD',
      '--wait-ms',
      '250',
      '--expect-hex',
      'DE AD 77',
    ]);
    expect(sendRes.code, 0, reason: sendRes.stderr);

    // 3. CLI disconnect 释放连接，但保留 GUI 连接对象供查看且 GUI RPC 宿主继续存活
    final discRes = await invoke(['--json', 'comm', 'disconnect', 'guiDev']);
    expect(discRes.code, 0, reason: discRes.stderr);
    expect(guiRuntime.connectionFor(connId)?.completelyClosed, isTrue);

    // 验证 GUI RPC 宿主未自动退出，且拒绝 /shutdown
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final req = await http.postUrl(
      Uri.http('127.0.0.1:${guiRpc.port}', '/shutdown'),
    );
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer ${guiRpc.token}');
    final res = await req.close();
    await res.drain<void>();
    expect(res.statusCode, HttpStatus.forbidden);

    // 4. 关闭 GUI RPC 宿主后清理状态文件，且不释放 GUI 的 CommunicationRuntime
    await guiRpc.shutdown();
    expect(
      File(p.join(dataDir.path, guiRpcStateFileName)).existsSync(),
      isFalse,
    );
    expect(guiRuntime.connectionFor(connId), isNotNull);
  });

  test('--attach 在 GUI 未运行时返回 gui_not_running 且不拉起无头守护进程', () async {
    final dataDir = await Directory.systemTemp.createTemp('clovecom-attach-no-gui-');
    addTearDown(() async {
      if (await dataDir.exists()) await dataDir.delete(recursive: true);
    });

    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runClovecomCli(
      ['--data-dir', dataDir.path, '--attach', '--json', 'comm', 'status'],
      out: out,
      err: err,
      installSignalHandlers: false,
    );
    expect(code, 74);
    final payload = jsonDecode(out.toString()) as Map<String, dynamic>;
    expect(payload['ok'], isFalse);
    expect((payload['error'] as Map<String, dynamic>)['code'], 'gui_not_running');
    expect(
      File(p.join(dataDir.path, daemonStateFileName)).existsSync(),
      isFalse,
    );
  });
}
