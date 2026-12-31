import 'dart:io';
import 'dart:typed_data';

import 'package:clovecom_core/shared/binary/bin_link_segment.dart';
import 'package:clovecom_core/shared/binary/bin_link_service.dart';
import 'package:clovecom_core/shared/binary/byte_source.dart';
import 'package:clovecom_core/shared/binary/hex_parser.dart';
import 'package:clovecom_core/shared/binary/hex_text_parser.dart';
import 'package:clovecom_core/shared/binary/hex_writer.dart';

/// dart run tool/benchmark_binary.dart
/// 固定输入和预热次数，便于在同一台机器上比较版本。耗时不作为 CI 阈值。
Future<void> main(List<String> args) async {
  if (args.contains('--hex-export')) {
    await _measureHexExport(fragmented: args.contains('--fragmented'));
    return;
  }
  if (args.contains('--sparse')) {
    final parsed = IntelHexParser.parse(
      ':0100000011EE\n:020000041000EA\n:0100000022DD\n:00000001FF',
    );
    final bytes = parsed.bytes;
    stdout.writeln(
      '逻辑长度 ${bytes.length}，首字节 ${bytes.first}，空洞 ${bytes[1]}，'
      '末字节 ${bytes.last}，峰值 RSS ${ProcessInfo.maxRss} B',
    );
    return;
  }
  final bytes = Uint8List(1 << 20);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = i;
  }
  final intel = HexWriter.bytesToHex(bytes, baseAddress: 0x08000003);
  final spaced = formatHexBytes(bytes);
  final patches = [
    for (var i = 0; i < 4000; i++)
      BinLinkSegment(
        name: 'patch',
        address: i,
        bytes: [i & 255],
        writeMode: BinLinkWriteMode.overwrite,
      ),
  ];
  _measure('解析 Intel HEX', () => IntelHexParser.parse(intel).bytes.length);
  _measure('格式化 HEX', () => formatHexBytes(bytes).length);
  _measure('工具箱解析 HEX', () => HexTextParser.parseBytesFlexible(spaced).length);
  _measure('CLI 解析 HEX', () => HexTextParser.parsePairedBytes(spaced).length);
  _measure(
    '顺序覆盖 4000 段',
    () => BinLinkService.plan(patches, fillByte: 255).outputCrc32!,
  );
  final reverse = [
    for (var i = 15999; i >= 0; i--)
      BinLinkSegment(
        name: 'patch',
        address: i,
        bytes: [(15999 - i) & 255],
        writeMode: BinLinkWriteMode.overwrite,
      ),
  ];
  final inside = [
    BinLinkSegment(name: 'base', address: 0, bytes: Uint8List(reverse.length)),
    ...reverse,
  ];
  _measure(
    '逆序覆盖 16000 段',
    () => BinLinkService.plan(reverse, fillByte: 255).outputCrc32!,
  );
  _measure(
    '已有基底上逆序覆盖 16000 段',
    () => BinLinkService.plan(inside, fillByte: 255).outputCrc32!,
  );
}

/// 相同的基址和数据，交替测量两种模式，计入暂存、写盘和文件替换。
Future<void> _measureHexExport({required bool fragmented}) async {
  const base = 0x08000000;
  final block = Uint8List(fragmented ? 16 : 32 << 10);
  for (var i = 0; i < block.length; i++) {
    block[i] = i;
  }
  final records = [
    if (fragmented)
      for (var i = 0; i < 100000; i++) (offset: i * 256, data: block)
    else ...[
      (offset: 0, data: block),
      (offset: (16 << 20) - block.length, data: block),
    ],
  ];
  final span = records.last.offset + block.length;
  final source = SparseBytes.fromRecords(span, records);
  final directory = await Directory.systemTemp.createTemp('clove-hex-export-');
  try {
    final samples = {false: <int>[], true: <int>[]};
    final files = {
      for (final skip in samples.keys)
        skip: File.fromUri(
          directory.uri.resolve(skip ? 'sparse.hex' : 'full.hex'),
        ),
    };
    for (var i = 0; i <= 5; i++) {
      for (final skip in [i.isOdd, i.isEven]) {
        final timer = Stopwatch()..start();
        await HexWriter.writeToFile(
          source,
          files[skip]!.path,
          baseAddress: base,
          skipHoles: skip,
        );
        if (i != 0) samples[skip]!.add(timer.elapsedMicroseconds);
      }
    }
    final parsed = IntelHexParser.parse(await files[true]!.readAsString());
    final decoded = parsed.bytes;
    if (parsed.baseAddress != base ||
        decoded is! SparseBytes ||
        !source.sameContent(decoded) ||
        decoded.dataRanges.length != records.length) {
      throw StateError('稀疏 HEX 回读不一致');
    }
    stdout.writeln(
      '${records.length} 段，地址跨度 $span B，有效数据 ${block.length * records.length} B',
    );
    for (final entry in samples.entries) {
      final times = entry.value..sort();
      final length = await files[entry.key]!.length();
      stdout.writeln(
        '${entry.key ? '跳过空洞' : '完整填充'}：$length B，'
        '中位耗时 ${times[times.length ~/ 2]} µs',
      );
    }
  } finally {
    await directory.delete(recursive: true);
  }
}

void _measure(String name, int Function() run) {
  final expected = run();
  run();
  final samples = <int>[];
  for (var i = 0; i < 9; i++) {
    final timer = Stopwatch()..start();
    final result = run();
    samples.add(timer.elapsedMicroseconds);
    if (result != expected) throw StateError('$name 结果不稳定');
  }
  samples.sort();
  stdout.writeln('$name 中位耗时 ${samples[4]} µs，结果 $expected');
}
