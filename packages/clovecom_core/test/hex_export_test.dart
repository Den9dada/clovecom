import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:clovecom_core/shared/binary/binary.dart';
import 'package:test/test.dart';

void main() {
  test('单字节空洞与显式 FF 分开处理，默认仍完整补齐', () {
    const input = ':0200100011FFDE\n:0100130022CA\n:00000001FF\n';
    final parsed = IntelHexParser.parse(input);
    final bytes = parsed.bytes;
    expect(bytes, [17, 255, 255, 34]);
    expect(
      HexWriter.bytesToHex(bytes, baseAddress: 16),
      ':0400100011FFFF22BB\n:00000001FF\n',
    );
    expect(
      HexWriter.bytesToHex(bytes, baseAddress: 16, skipHoles: true),
      input,
    );
    final dense = Uint8List.fromList(bytes);
    expect(
      HexWriter.bytesToHex(dense, skipHoles: true),
      HexWriter.bytesToHex(dense),
    );
  });

  test('正序、逆序与惰性数据源输出一致，空记录不占用地址', () {
    final records = [
      (offset: 1, data: Uint8List.fromList([0xFF])),
      (offset: 2, data: Uint8List.fromList([0x11, 0x22])),
      (offset: 5, data: Uint8List(0)),
      (offset: 7, data: Uint8List.fromList([0xFF])),
    ];
    final inputs = [records, records.reversed.toList(), records.skip(0)];
    final images = [
      for (final input in inputs) SparseBytes.fromRecords(9, input),
    ];
    records.first.data[0] = 0;
    for (final image in images) {
      expect(image.hasHoles, isTrue);
      expect(image.dataRanges.toList(), [
        (start: 1, end: 4),
        (start: 7, end: 8),
      ]);
      expect(
        HexWriter.bytesToHex(image, skipHoles: true),
        ':03000100FF1122CA\n:01000700FFF9\n:00000001FF\n',
      );
    }
    expect(() => SparseBytes.fromRecords(7, records), throwsRangeError);
    expect(
      () => SparseBytes.fromRecords(7, records.reversed.toList()),
      throwsRangeError,
    );
  });

  test('跳过近 4 GiB 空洞时高地址可落在段中，文件与内存编码一致', () async {
    const text = ':0100000011EE\n:02000004FFFFFC\n:01FFFF0022DF\n:00000001FF\n';
    final data = IntelHexParser.parse(text).bytes;
    expect(HexWriter.bytesToHex(data, skipHoles: true), text);
    final temp = await Directory.systemTemp.createTemp('large-gap-');
    addTearDown(() => temp.delete(recursive: true));
    final file = File.fromUri(temp.uri.resolve('firmware.hex'));
    await HexWriter.writeToFile(
      data,
      file.path,
      skipHoles: true,
      chunkRecords: 1,
    );
    expect(await file.readAsString(), text);
    expect(await file.length(), text.length);
  });

  test('多片段跨分块和地址段时不重复扩展地址，连续 FF 数据保留', () async {
    final records = [
      for (var i = 0; i < 4100; i++)
        (offset: i * 32, data: Uint8List.fromList([255, i, 255])),
    ];
    final data = SparseBytes.fromRecords(records.last.offset + 3, records);
    final dir = await Directory.systemTemp.createTemp('hex-fragments-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File.fromUri(dir.uri.resolve('firmware.hex'));
    const base = 0x1FFFE;
    await HexWriter.writeToFile(
      data,
      file.path,
      baseAddress: base,
      chunkRecords: 37,
      skipHoles: true,
    );
    final text = await file.readAsString();
    expect(
      text,
      HexWriter.bytesToHex(data, baseAddress: base, skipHoles: true),
    );
    expect(':02000004'.allMatches(text).length, 4);
    final parsed = IntelHexParser.parse(text);
    expect(parsed.baseAddress, base);
    final bytes = parsed.bytes as SparseBytes;
    expect(bytes.dataRanges.toList(), data.dataRanges.toList());
    expect(bytes.sameContent(data), isTrue);
    final full = SparseBytes.repeated(65538, [255]);
    expect(full.hasHoles, isFalse);
    expect(
      HexWriter.bytesToHex(full, skipHoles: true),
      HexWriter.bytesToHex(full.materialize()),
    );
  });

  test('裁剪和插入后仅写出有效区间，全空洞只写 EOF', () {
    final source = SparseBytes.fromRecords(100, [
      (offset: 10, data: Uint8List.fromList([255, 255])),
      (offset: 14, data: Uint8List.fromList([3])),
    ]);
    final changed = source
        .slice(5, 25)
        .splice(7, 2, SparseBytes.repeated(3, [4]));
    expect(changed.dataRanges.toList(), [(start: 5, end: 11)]);
    final parsed = IntelHexParser.parse(
      HexWriter.bytesToHex(changed, baseAddress: 0x10000, skipHoles: true),
    );
    expect(parsed.baseAddress, 0x10005);
    expect(parsed.bytes, [255, 255, 4, 4, 4, 3]);
    expect(
      HexWriter.bytesToHex(source.slice(20, 100), skipHoles: true),
      ':00000001FF\n',
    );
  });

  test('随机乱序、重叠、跳址和重新设定基址后，逐地址核对记录与校验和', () {
    final random = Random(1234);
    for (var round = 0; round < 60; round++) {
      final base = [0, 0xFFFD, 0x0800FFFE, 0xFFFFFFF5][round % 4];
      final expected = <int, int>{};
      final records = <({int offset, Uint8List data})>[];
      for (var i = 0; i < 80; i++) {
        final offset = i == 0
            ? 0
            : random.nextInt(4) * 65536 + random.nextInt(300);
        final bytes = Uint8List.fromList(
          List.generate(1 + random.nextInt(50), (_) => random.nextInt(256)),
        );
        records.add((offset: offset, data: bytes));
        for (var j = 0; j < bytes.length; j++) {
          expected[(base + offset + j) & 0xFFFFFFFF] = bytes[j];
        }
      }
      final sparse = SparseBytes.fromRecords(4 * 65536, records);
      final sink = StringBuffer();
      HexWriter.writeBytesToSink(
        sparse,
        sink,
        baseAddress: base,
        skipHoles: true,
      );
      final actual = <int, int>{};
      var high = 0;
      final lines = sink.toString().trim().split('\n');
      expect(lines.removeLast(), ':00000001FF');
      for (final line in lines) {
        final record = HexTextParser.parseBytes(line.substring(1));
        if (record.length != record.first + 5 ||
            record.reduce((a, b) => a + b) & 255 != 0) {
          fail('无效记录 $line');
        }
        if (record[3] == 4) {
          high = (record[4] << 24) | (record[5] << 16);
          continue;
        }
        final low = (record[1] << 8) | record[2];
        if (record[3] != 0 || record.first > 16 || low + record.first > 65536) {
          fail('无效数据区间 $line');
        }
        for (var i = 0; i < record.first; i++) {
          final address = high + low + i;
          if (actual.containsKey(address)) fail('重复写入地址 $address');
          actual[address] = record[4 + i];
        }
      }
      expect(actual, expected);
    }
  });
}
