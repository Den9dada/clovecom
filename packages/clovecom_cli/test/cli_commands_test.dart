import 'dart:convert';
import 'dart:io';

import 'package:clovecom_cli/clovecom_cli.dart';
import 'package:clovecom_core/clovecom_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('三种 RTT 目标均保留 ELF 路径并拒绝空路径', () {
    for (final target in [
      'jlink/STM32F407VG',
      'tcp/localhost:19021',
      'probe-rs/STM32F407VG',
    ]) {
      final resolved = resolveCommunicationTarget(
        'rtt://$target?elf=build/app%201.elf',
      );
      expect(resolved.definition.rtt!.controlBlockMode, RttControlBlockMode.elf);
      expect(resolved.definition.rtt!.elfPath, 'build/app 1.elf');
      expect(
        () => resolveCommunicationTarget('rtt://$target?elf='),
        throwsA(isA<CliException>()),
      );
    }
  });

  Future<({int code, String stdout, String stderr})> invoke(
    List<String> args,
  ) async {
    final out = StringBuffer();
    final err = StringBuffer();
    final code = await runClovecomCli(
      args,
      out: out,
      err: err,
      installSignalHandlers: false,
    );
    return (code: code, stdout: out.toString(), stderr: err.toString());
  }

  test('--version 与 --json 输出正确版本号', () async {
    final plain = await invoke(['--version']);
    expect(plain.code, 0);
    expect(plain.stdout.trim(), 'clovecom $clovecomCliVersion');
    expect(plain.stderr, isEmpty);

    final jsonRes = await invoke(['--json', '--version']);
    expect(jsonRes.code, 0);
    final decoded = jsonDecode(jsonRes.stdout) as Map<String, dynamic>;
    expect(decoded['ok'], isTrue);
    expect(decoded['version'], clovecomCliVersion);
  });

  test('非法参数与未知命令输出至 stderr 并返回退出码 64', () async {
    final res = await invoke(['nonexistent-cmd']);
    expect(res.code, CliExitCodes.usage);
    expect(res.stdout, isEmpty);
    expect(res.stderr, isNotEmpty);
  });

  test('bin crc 计算标准测试向量 CRC-32 与 CRC-16/MODBUS', () async {
    final crc32 = await invoke(['--json', 'bin', 'crc', '--algo', 'CRC-32', '--text', '123456789']);
    expect(crc32.code, 0);
    final j32 = jsonDecode(crc32.stdout) as Map<String, dynamic>;
    expect(j32['hex'], '0xCBF43926');

    final modbus = await invoke(['--json', 'bin', 'crc', '--algo', 'CRC-16/MODBUS', '--text', '123456789']);
    expect(modbus.code, 0);
    final j16 = jsonDecode(modbus.stdout) as Map<String, dynamic>;
    expect(j16['hex'], '0x4B37');
  });

  test('文件 CRC 在空文件与多块输入下保留实际字节数及各预设结果', () async {
    final temp = await Directory.systemTemp.createTemp('clovecom-cli-crc-');
    addTearDown(() => temp.delete(recursive: true));
    final file = File(p.join(temp.path, 'input.bin'));
    for (final size in [0, 131089]) {
      final data = List.generate(size, (i) => i & 255);
      await file.writeAsBytes(data);
      for (final preset in CrcPresets.all) {
        final result = await invoke([
          '--json', 'bin', 'crc', '--file', file.path, '--algo', preset.name,
        ]);
        expect(result.code, 0, reason: result.stderr);
        final json = jsonDecode(result.stdout) as Map<String, dynamic>;
        expect(json['inputBytes'], size);
        expect(json['value'], CrcCalculator.calculate(data, preset.params),
            reason: preset.name);
      }
    }
  });

  test('bin2hex 跨写入块和地址段的输出与内存编码逐字符一致', () async {
    final temp = await Directory.systemTemp.createTemp('clovecom-cli-hex-');
    addTearDown(() => temp.delete(recursive: true));
    final file = File(p.join(temp.path, 'input.bin'));
    final output = File(p.join(temp.path, 'output.hex'));
    for (final size in [0, 3, 65539, 131089]) {
      final data = List.generate(size, (i) => i & 255);
      await file.writeAsBytes(data);
      final result = await invoke([
        '--json', 'bin', 'bin2hex', file.path, '-o', output.path,
        '--base-addr', '0xFFFD',
      ]);
      expect(result.code, 0, reason: result.stderr);
      expect(jsonDecode(result.stdout)['size'], size);
      final expected = HexWriter.bytesToHex(data, baseAddress: 0xFFFD);
      expect(await output.readAsString(), expected);
      await HexWriter.convertFile(file, file, baseAddress: 0xFFFD);
      expect(await file.readAsString(), expected);
    }
  });

  test('hex2bin 稀疏输入跨多块写出，保留基址、完整尺寸与 FF 空洞', () async {
    final temp = await Directory.systemTemp.createTemp('clovecom-sparse-');
    addTearDown(() => temp.delete(recursive: true));
    final input = File(p.join(temp.path, 'sparse.hex'));
    final output = File(p.join(temp.path, 'image.bin'));
    await input.writeAsString(
      ':0100100011DE\n:020000040002F8\n:0100100022CD\n:00000001FF',
    );
    final result = await invoke([
      '--json', 'bin', 'hex2bin', input.path, '-o', output.path,
    ]);
    expect(result.code, 0, reason: result.stderr);
    final json = jsonDecode(result.stdout) as Map<String, dynamic>;
    expect(json['baseAddress'], '0x10');
    expect(json['size'], 131073);
    final bytes = await output.readAsBytes();
    expect(bytes.length, 131073);
    expect(bytes.first, 0x11);
    expect(bytes.last, 0x22);
    expect(bytes.getRange(1, 131072).every((b) => b == 255), isTrue);
  });

  test('bin bin2hex -> hex2bin 往返无损一致', () async {
    final temp = await Directory.systemTemp.createTemp('clovecom-cli-hex-');
    addTearDown(() => temp.delete(recursive: true));
    final srcBin = File(p.join(temp.path, 'src.bin'));
    final midHex = File(p.join(temp.path, 'mid.hex'));
    final outBin = File(p.join(temp.path, 'out.bin'));
    await srcBin.writeAsBytes([0xAA, 0x55, 0x01, 0x02, 0x03, 0xFE]);

    final r1 = await invoke([
      '--json',
      'bin',
      'bin2hex',
      srcBin.path,
      '-o',
      midHex.path,
      '--base-addr',
      '0x08000000',
    ]);
    expect(r1.code, 0);
    expect(midHex.existsSync(), isTrue);

    final r2 = await invoke([
      '--json',
      'bin',
      'hex2bin',
      midHex.path,
      '-o',
      outBin.path,
    ]);
    expect(r2.code, 0);
    expect(await outBin.readAsBytes(), [0xAA, 0x55, 0x01, 0x02, 0x03, 0xFE]);
  });

  test('bin link 支持正常合并与地址冲突检测（返回退出码 65）', () async {
    final temp = await Directory.systemTemp.createTemp('clovecom-cli-link-');
    addTearDown(() => temp.delete(recursive: true));
    final okPlan = File(p.join(temp.path, 'ok.json'));
    final outBin = File(p.join(temp.path, 'merged.bin'));
    await okPlan.writeAsString(
      jsonEncode({
        'fillByte': '0xFF',
        'segments': [
          {'name': 'boot', 'address': '0x0', 'hex': 'AA 55'},
          {'name': 'app', 'address': '0x4', 'hex': '11 22'},
        ],
      }),
    );

    final ok = await invoke(['--json', 'bin', 'link', '-c', okPlan.path, '-o', outBin.path]);
    expect(ok.code, 0);
    expect(await outBin.readAsBytes(), [0xAA, 0x55, 0xFF, 0xFF, 0x11, 0x22]);

    final conflictPlan = File(p.join(temp.path, 'conflict.json'));
    await conflictPlan.writeAsString(
      jsonEncode({
        'fillByte': '0xFF',
        'segments': [
          {'name': 'a', 'address': '0x0', 'hex': 'AA 55 01 02'},
          {'name': 'b', 'address': '0x2', 'hex': '11 22'},
        ],
      }),
    );
    final bad = await invoke(['--json', 'bin', 'link', '-c', conflictPlan.path, '--check-only']);
    expect(bad.code, CliExitCodes.dataErr);
  });

  test('comm scan --json 返回合法 JSON 结构', () async {
    final res = await invoke(['--json', 'comm', 'scan', '--kind', 'network']);
    expect(res.code, 0);
    final json = jsonDecode(res.stdout) as Map<String, dynamic>;
    expect(json['ok'], isTrue);
    expect(json['nics'], isA<List<dynamic>>());
  });

  test('protocol list 与 lua list 在独立 --data-dir 下正常加载内置协议与脚本', () async {
    final temp = await Directory.systemTemp.createTemp('clovecom-cli-data-');
    addTearDown(() => temp.delete(recursive: true));

    final protoRes = await invoke(['--data-dir', temp.path, '--json', 'protocol', 'list']);
    expect(protoRes.code, 0);
    final protoJson = jsonDecode(protoRes.stdout) as Map<String, dynamic>;
    expect(protoJson['ok'], isTrue);
    expect(protoJson['interactions'], isNotEmpty);

    final luaRes = await invoke(['--data-dir', temp.path, '--json', 'lua', 'list']);
    expect(luaRes.code, 0);
    final luaJson = jsonDecode(luaRes.stdout) as Map<String, dynamic>;
    expect(luaJson['ok'], isTrue);
    expect(luaJson['scripts'], isNotEmpty);
  });

  test('未 connect 时禁止 comm send 与 comm watch 并返回退出码 64', () async {
    final temp = await Directory.systemTemp.createTemp('clovecom-cli-noconn-');
    addTearDown(() => temp.delete(recursive: true));

    final sendRes = await invoke([
      '--data-dir',
      temp.path,
      'comm',
      'send',
      '--hex',
      'AA 55',
    ]);
    expect(sendRes.code, CliExitCodes.usage);
    expect(sendRes.stderr, contains('comm connect'));

    final watchRes = await invoke([
      '--data-dir',
      temp.path,
      'comm',
      'watch',
      'COM18',
    ]);
    expect(watchRes.code, CliExitCodes.usage);
    expect(watchRes.stderr, contains('comm connect'));

    final sampleFile = File(p.join(temp.path, 'fw.bin'));
    await sampleFile.writeAsBytes([1, 2, 3, 4]);
    final sendFileRes = await invoke([
      '--data-dir',
      temp.path,
      'comm',
      'send-file',
      sampleFile.path,
    ]);
    expect(sendFileRes.code, CliExitCodes.usage);
    expect(sendFileRes.stderr, contains('comm connect'));

    final recvFileRes = await invoke([
      '--data-dir',
      temp.path,
      'comm',
      'recv-file',
      '-o',
      temp.path,
    ]);
    expect(recvFileRes.code, CliExitCodes.usage);
    expect(recvFileRes.stderr, contains('comm connect'));
  });

  test('串口行内参数解析支持 COM18@115200,8N1 与 COM9@9600,8E1,rts_cts', () {
    final a = resolveCommunicationTarget('COM18@115200,8N1');
    expect(a.label, 'COM18');
    expect(a.definition.serial!.serialPort, 'COM18');
    expect(a.definition.serial!.baudRate, 115200);
    expect(a.definition.serial!.dataBits, 8);
    expect(a.definition.serial!.parity, 0);
    expect(a.definition.serial!.stopBits, 1);
    expect(a.definition.serial!.flowControl, 'none');

    final b = resolveCommunicationTarget('com9@9600,7E2,rts_cts');
    expect(b.label, 'COM9');
    expect(b.definition.serial!.serialPort, 'COM9');
    expect(b.definition.serial!.baudRate, 9600);
    expect(b.definition.serial!.dataBits, 7);
    expect(b.definition.serial!.parity, 2);
    expect(b.definition.serial!.stopBits, 2);
    expect(b.definition.serial!.flowControl, 'rts_cts');
  });

  test('网络目标行内 Query 参数支持 TCP 自动重连、本地IP/端口与 UDP 广播模式', () {
    final tcp = resolveCommunicationTarget(
      'tcp://192.168.1.10:5000?local_ip=192.168.1.2&local_port=12345&reconnect=1',
    );
    expect(tcp.label, 'tcp://192.168.1.10:5000');
    expect(tcp.definition.protocol, InterfaceProtocol.tcpClient);
    expect(tcp.definition.tcpClient.nicKey, '192.168.1.2');
    expect(tcp.definition.tcpClient.localPort, 12345);
    expect(tcp.definition.tcpClient.autoReconnect, isTrue);

    final udp = resolveCommunicationTarget(
      'udp://255.255.255.255:6000?mode=broadcast&local_ip=192.168.1.2&local_port=6001',
    );
    expect(udp.label, 'udp://255.255.255.255:6000');
    expect(udp.definition.protocol, InterfaceProtocol.udp);
    expect(udp.definition.udp.mode, UdpMode.broadcast);
    expect(udp.definition.udp.broadcastHost, '255.255.255.255');
    expect(udp.definition.udp.broadcastPort, 6000);
    expect(udp.definition.udp.nicKey, '192.168.1.2');
    expect(udp.definition.udp.localPort, 6001);

    final srv = resolveCommunicationTarget('tcp-server://:8080?local_ip=10.0.0.2');
    expect(srv.definition.protocol, InterfaceProtocol.tcpServer);
    expect(srv.definition.tcpServer.nicKey, '10.0.0.2');
    expect(srv.definition.tcpServer.localPort, 8080);

    // 同一毫秒内连续解析多个临时目标不得产生重复的 definition.id（防止 Windows 低精度时钟碰撞）
    final t1 = resolveCommunicationTarget('tcp://127.0.0.1:5001');
    final t2 = resolveCommunicationTarget('tcp://127.0.0.1:5002');
    expect(t1.definition.id, isNot(t2.definition.id));
  });
}
