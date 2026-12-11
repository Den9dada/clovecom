import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clovecom_cli/clovecom_cli.dart';
import 'package:clovecom_cli/src/daemon/daemon_server.dart';
import 'package:test/test.dart';

void main() {
  test('多连接持久会话：connect -> 免参 send -> use 切换 -> watch --all -> disconnect 自动退出', () async {
    final dataDir = await Directory.systemTemp.createTemp('clovecom-daemon-test-');
    addTearDown(() => _deleteTempDirWithRetry(dataDir));

    // 启动两个本地 TCP 回显服务端，分别附加 0x01 / 0x02 标识字节。
    final server1 = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final server2 = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server1.close);
    addTearDown(server2.close);

    Socket? peer1;
    Socket? peer2;
    server1.listen((c) {
      peer1 = c;
      c.listen((data) => c.add([...data, 0x01]));
    });
    server2.listen((c) {
      peer2 = c;
      c.listen((data) => c.add([...data, 0x02]));
    });

    final daemon = ClovecomDaemonServer(
      dataDir: dataDir,
      idleGrace: const Duration(seconds: 5),
    );
    await daemon.start();
    addTearDown(daemon.shutdown);

    Future<({int code, String stdout, String stderr})> invoke(
      List<String> args, {
      String session = 'term-A',
    }) async {
      final out = StringBuffer();
      final err = StringBuffer();
      final runner = ClovecomCommandRunner(
        out: out,
        err: err,
        installSignalHandlers: false,
      );
      // 直接通过 --data-dir 与测试会话执行
      final code = await _runWithSession(
        runner,
        ['--data-dir', dataDir.path, ...args],
        out: out,
        err: err,
      );
      return (code: code, stdout: out.toString(), stderr: err.toString());
    }

    // 1. 建立两条持久连接 dev1 / dev2
    final c1 = await invoke([
      '--json',
      'comm',
      'connect',
      'tcp://127.0.0.1:${server1.port}',
      '--as',
      'dev1',
    ]);
    expect(c1.code, 0, reason: c1.stderr);

    final c2 = await invoke([
      '--json',
      'comm',
      'connect',
      'tcp://127.0.0.1:${server2.port}',
      '--as',
      'dev2',
    ]);
    expect(c2.code, 0, reason: c2.stderr);

    // 2. status 表格应显示 2 条连接且当前活动连接为 dev2
    final st1 = await invoke(['--json', 'comm', 'status']);
    expect(st1.code, 0);
    final st1Json = jsonDecode(st1.stdout) as Map<String, dynamic>;
    expect(st1Json['activeAlias'], 'dev2');
    expect((st1Json['connections'] as List).length, 2);

    // 3. 免参 send 自动命中 dev2（收到 0x02 后缀）
    final s2 = await invoke([
      '--json',
      'comm',
      'send',
      '--hex',
      'AA 55',
      '--wait-ms',
      '250',
      '--expect-hex',
      'AA 55 02',
    ]);
    expect(s2.code, 0, reason: s2.stderr);
    final s2Json = jsonDecode(s2.stdout) as Map<String, dynamic>;
    expect(s2Json['alias'], 'dev2');
    expect(s2Json['expectMatched'], isTrue);

    // 4. comm use dev1 切换当前活动连接，再次免参 send 应命中 dev1（收到 0x01 后缀）
    final u1 = await invoke(['comm', 'use', 'dev1']);
    expect(u1.code, 0, reason: u1.stderr);
    final s1 = await invoke([
      '--json',
      'comm',
      'send',
      '--hex',
      'AA 55',
      '--wait-ms',
      '250',
      '--expect-hex',
      'AA 55 01',
    ]);
    expect(s1.code, 0, reason: s1.stderr);
    final s1Json = jsonDecode(s1.stdout) as Map<String, dynamic>;
    expect(s1Json['alias'], 'dev1');
    expect(s1Json['expectMatched'], isTrue);

    // 5. comm watch --all 同时接收两条连接数据并带 [dev1] / [dev2] 前缀
    final watchFuture = invoke([
      'comm',
      'watch',
      '--all',
      '--duration',
      '350',
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    peer1?.add([0x11, 0x22]);
    peer2?.add([0x33, 0x44]);
    final watchRes = await watchFuture;
    expect(watchRes.code, 0, reason: watchRes.stderr);
    expect(watchRes.stdout, contains('[dev1] 11 22'));
    expect(watchRes.stdout, contains('[dev2] 33 44'));

    // 6. disconnect 无参断开当前 dev1，活动连接自动切回 dev2
    final d1 = await invoke(['--json', 'comm', 'disconnect']);
    expect(d1.code, 0, reason: d1.stderr);
    final d1Json = jsonDecode(d1.stdout) as Map<String, dynamic>;
    expect(d1Json['disconnected'], ['dev1']);
    expect(d1Json['activeAlias'], 'dev2');

    // 7. disconnect --all 断开全部后，守护进程自动优雅退出
    final dAll = await invoke(['--json', 'comm', 'disconnect', '--all']);
    expect(dAll.code, 0, reason: dAll.stderr);
    await daemon.done.timeout(const Duration(seconds: 15));
  });

  test('多目标批量命令：comm connect / send / watch / disconnect 同时处理多个接口', () async {
    final dataDir = await Directory.systemTemp.createTemp('clovecom-multi-test-');
    addTearDown(() => _deleteTempDirWithRetry(dataDir));

    final server1 = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final server2 = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server1.close);
    addTearDown(server2.close);

    Socket? peer1;
    Socket? peer2;
    server1.listen((c) {
      peer1 = c;
      c.listen((data) => c.add([...data, 0xA1]));
    });
    server2.listen((c) {
      peer2 = c;
      c.listen((data) => c.add([...data, 0xB2]));
    });

    final daemon = ClovecomDaemonServer(
      dataDir: dataDir,
      idleGrace: const Duration(seconds: 5),
    );
    await daemon.start();
    addTearDown(daemon.shutdown);

    Future<({int code, String stdout, String stderr})> invoke(
      List<String> args,
    ) async {
      final out = StringBuffer();
      final err = StringBuffer();
      final code = await runClovecomCli(
        ['--data-dir', dataDir.path, ...args],
        out: out,
        err: err,
        installSignalHandlers: false,
      );
      return (code: code, stdout: out.toString(), stderr: err.toString());
    }

    // 1. 单条命令同时连接两个接口
    final conn = await invoke([
      '--json',
      'comm',
      'connect',
      'tcp://127.0.0.1:${server1.port}',
      'tcp://127.0.0.1:${server2.port}',
      '--as',
      'nodeA',
      '--as',
      'nodeB',
    ]);
    expect(conn.code, 0, reason: 'stderr=${conn.stderr}\nstdout=${conn.stdout}');
    final connJson = jsonDecode(conn.stdout) as Map<String, dynamic>;
    expect(connJson['ok'], isTrue);
    expect((connJson['results'] as List).length, 2);

    // 2. 单条命令同时向两个接口群发并各自收回显
    final send = await invoke([
      '--json',
      'comm',
      'send',
      'nodeA',
      'nodeB',
      '--hex',
      '5A',
      '--wait-ms',
      '250',
    ]);
    expect(send.code, 0, reason: send.stderr);
    final sendJson = jsonDecode(send.stdout) as Map<String, dynamic>;
    expect(sendJson['ok'], isTrue);
    final results = (sendJson['results'] as List).cast<Map<String, dynamic>>();
    expect(results[0]['receivedHex'], contains('5A A1'));
    expect(results[1]['receivedHex'], contains('5A B2'));

    // 3. 单条命令同时监听指定的两个接口（自动带 [nodeA] / [nodeB] 前缀）
    final watchFuture = invoke([
      'comm',
      'watch',
      'nodeA',
      'nodeB',
      '--duration',
      '350',
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    peer1?.add([0xDE, 0xAD]);
    peer2?.add([0xBE, 0xEF]);
    final watchRes = await watchFuture;
    expect(watchRes.code, 0, reason: watchRes.stderr);
    expect(watchRes.stdout, contains('[nodeA] DE AD'));
    expect(watchRes.stdout, contains('[nodeB] BE EF'));

    // 4. 单条命令同时断开两个接口，守护进程自动优雅退出
    final disc = await invoke(['--json', 'comm', 'disconnect', 'nodeA', 'nodeB']);
    expect(disc.code, 0, reason: disc.stderr);
    final discJson = jsonDecode(disc.stdout) as Map<String, dynamic>;
    expect(discJson['disconnected'], ['nodeA', 'nodeB']);
    expect(discJson['remainingCount'], 0);
    await daemon.done.timeout(const Duration(seconds: 15));
  });
}

Future<int> _runWithSession(
  ClovecomCommandRunner runner,
  List<String> args, {
  required StringSink out,
  required StringSink err,
}) async {
  return runClovecomCli(
    args,
    out: out,
    err: err,
    installSignalHandlers: false,
  );
}

Future<void> _deleteTempDirWithRetry(Directory dir) async {
  for (var attempt = 0; attempt < 10; attempt++) {
    if (!await dir.exists()) return;
    try {
      await dir.delete(recursive: true);
      return;
    } on FileSystemException {
      if (attempt == 9) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}
