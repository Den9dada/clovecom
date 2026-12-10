import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:test_descriptor/test_descriptor.dart' as d;
import 'package:test_process/test_process.dart';

String _resolveCliEntry() {
  final candidates = [
    p.join(Directory.current.path, 'bin', 'clovecom.dart'),
    p.join(
      Directory.current.path,
      'packages',
      'clovecom_cli',
      'bin',
      'clovecom.dart',
    ),
  ];
  for (final candidate in candidates) {
    final normalized = p.normalize(candidate);
    if (File(normalized).existsSync()) return normalized;
  }
  throw StateError('无法定位 clovecom.dart 入口：${candidates.join(', ')}');
}

void main() {
  final cliEntry = _resolveCliEntry();

  test('子进程执行 clovecom bin crc --json 输出纯 JSON 且退出码 0', () async {
    await d.file('payload.bin', '123456789').create();
    final process = await TestProcess.start(Platform.resolvedExecutable, [
      'run',
      cliEntry,
      '--json',
      'bin',
      'crc',
      '--algo',
      'CRC-32',
      '--file',
      d.path('payload.bin'),
    ]);
    final outLines = await process.stdoutStream().toList();
    await process.shouldExit(0);
    final decoded = jsonDecode(outLines.join('\n')) as Map<String, dynamic>;
    expect(decoded['ok'], isTrue);
    expect(decoded['hex'], '0xCBF43926');
  });

  test('子进程传入非法参数退出码为 64 且错误输出到 stderr', () async {
    final process = await TestProcess.start(Platform.resolvedExecutable, [
      'run',
      cliEntry,
      'bin',
      'crc',
      '--algo',
      'NO_SUCH_ALGO',
      '--hex',
      'AA',
    ]);
    final errLines = await process.stderrStream().toList();
    await process.shouldExit(64);
    expect(errLines.join('\n'), contains('未知 CRC 算法'));
  });
}
