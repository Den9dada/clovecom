import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:clovecom_core/shared/binary/binary.dart';
import 'package:test/test.dart';

void main() {
  test('按地址读取区分真实 FF 和空洞，裁剪、覆盖和拼接后保留来源', () {
    final source = SparseBytes.fromRecords(1 << 32, [
      (offset: 0, data: Uint8List.fromList([0, 0xFF, 1])),
      (offset: 2, data: Uint8List.fromList([0xFF])),
      (offset: 0xFFFFFFFF, data: Uint8List.fromList([0xFF])),
    ]);
    expect(source.dataByteAt(0), 0);
    expect(source.dataByteAt(1), 0xFF);
    expect(source.dataByteAt(2), 0xFF);
    expect(source.dataByteAt(3), isNull);
    expect(source.dataByteAt(0xFFFFFFFE), isNull);
    expect(source.dataByteAt(0xFFFFFFFF), 0xFF);
    expect(source[0xFFFFFFFE], 0xFF);
    final tail = source.slice(0xFFFFFFFC, 1 << 32);
    final patched = tail.splice(1, 1, SparseBytes.repeated(2, [0xFF]));
    expect(List.generate(5, patched.dataByteAt), [null, 255, 255, null, 255]);
    expect(patched.materialize(), List.filled(5, 255));
    expect(() => source.dataByteAt(-1), throwsRangeError);
    expect(() => source.dataByteAt(1 << 32), throwsRangeError);
  });

  test('写入中途失败时不截断目标，成功与失败都清理暂存目录', () async {
    final dir = await Directory.systemTemp.createTemp('clove-output-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/原始 固件.bin');
    await file.writeAsBytes([1, 2, 3]);
    await expectLater(
      writeBinaryOutput<void>(file, (pending) async {
        await pending.writeAsBytes([4, 5]);
        expect(await file.readAsBytes(), [1, 2, 3]);
        throw const FileSystemException('模拟输出中断');
      }),
      throwsA(isA<FileSystemException>()),
    );
    expect(await file.readAsBytes(), [1, 2, 3]);
    expect(await dir.list().length, 1);
    await writeBinaryFile(file, [4, 5]);
    expect(await file.readAsBytes(), [4, 5]);
    expect(await dir.list().length, 1);
  });

  test('32 位地址首尾、倒序、重复地址及空洞按逻辑地址读取', () {
    final parsed = IntelHexParser.parse(
      ':02000004FFFFFC\n:01FFFF0022DF\n'
      ':020000040000FA\n:020000000102FB\n:01000100AA54\n:00000001FF',
    );
    expect(parsed.baseAddress, 0);
    final data = parsed.bytes as SparseBytes;
    expect(data.length, 1 << 32);
    expect(data.readRange(0, 4), [1, 0xAA, 255, 255]);
    expect(data[0x80000000], 255);
    expect(data.readRange(data.length - 2, data.length), [255, 0x22]);
    expect(() => data[data.length], throwsRangeError);
    expect(() => data[1] = 2, throwsUnsupportedError);
    expect(() => data.length = 1, throwsUnsupportedError);
    expect(data.slice(data.length, data.length).isEmpty, isTrue);
  });

  test('稀疏记录、切片、重复模式与随机拼接逐字节对照', () {
    final rng = Random(3301);
    final reference = List<int>.filled(512, 255, growable: true);
    final records = <({int offset, Uint8List data})>[];
    for (var i = 0; i < 128; i++) {
      final start = rng.nextInt(500);
      final bytes = Uint8List.fromList(
        List.generate(rng.nextInt(13), (_) => rng.nextInt(256)),
      );
      records.add((offset: start, data: bytes));
      reference.setAll(start, bytes);
    }
    var data = SparseBytes.fromRecords(512, records);
    for (final r in records) {
      r.data.fillRange(0, r.data.length, 0);
    }
    expect(data.materialize(), reference);
    for (var step = 0; step < 400; step++) {
      final start = rng.nextInt(reference.length + 1);
      final count = rng.nextInt(min(20, reference.length - start) + 1);
      final pattern = List.generate(
        1 + rng.nextInt(7),
        (_) => rng.nextInt(256),
      );
      final size = rng.nextInt(21);
      final inserted = SparseBytes.repeated(size, pattern);
      data = data.splice(start, count, inserted);
      reference.replaceRange(
        start,
        start + count,
        List.generate(size, (i) => pattern[i % pattern.length]),
      );
      expect(
        data.sameContent(SparseBytes.repeated(reference.length, reference)),
        isTrue,
      );
      final from = rng.nextInt(reference.length + 1);
      final to = from + rng.nextInt(reference.length - from + 1);
      final target = Uint8List(to - from + 2);
      data.copyRange(from, to, target, 1);
      expect(target, [0, ...reference.getRange(from, to), 0]);
      expect(data.slice(from, to).materialize(), reference.sublist(from, to));
    }
  });

  test('大选区固定模式保持相位，比较时跳过相同周期', () {
    const size = 1 << 31;
    final data = BinFillPattern.forSelection(
      length: size,
      sparse: true,
      passes: const [BinFillPass.hex('00'), BinFillPass.hex('01 02 03')],
    ) as SparseBytes;
    expect(
      data.sameContent(SparseBytes.repeated(size, [1, 2, 3, 1, 2, 3])),
      isTrue,
    );
    expect(
      data.sameContent(SparseBytes.repeated(size, [1, 2, 3, 1, 2, 4])),
      isFalse,
    );
    expect(data.slice(1, size).readRange(0, 9), [2, 3, 1, 2, 3, 1, 2, 3, 1]);
    expect(
      () => BinFillPattern.forSelection(
        length: size,
        sparse: true,
        passes: const [BinFillPass.hex('X'), BinFillPass.hex('FF')],
      ),
      throwsFormatException,
    );
  });

  test('稀疏 BIN 与 HEX 分块导出保留空洞和跨段记录边界', () async {
    final dir = await Directory.systemTemp.createTemp('clove-sparse-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/output');
    final source = SparseBytes.fromRecords(131113, [
      (offset: 0, data: Uint8List.fromList([1, 2])),
      (offset: 65535, data: Uint8List.fromList([3, 4])),
      (offset: 131112, data: Uint8List.fromList([5])),
    ]);
    final dense = Uint8List(131113)
      ..fillRange(0, 131113, 255)
      ..setAll(0, [1, 2])
      ..setAll(65535, [3, 4])
      ..last = 5;
    await writeBinaryFile(file, source, flush: true);
    expect(await file.readAsBytes(), dense);
    await HexWriter.writeToFile(
      source,
      file.path,
      baseAddress: 0xFFFD,
      chunkRecords: 79,
    );
    expect(
      await file.readAsString(),
      HexWriter.bytesToHex(dense, baseAddress: 0xFFFD),
    );
  });

  test('逆序覆盖遇到相同起点、嵌套、跨空洞、禁用和对齐段时仍以后写为准', () {
    BinLinkSegment patch(int address, List<int> data, {bool enabled = true}) =>
        BinLinkSegment(
          name: 'p',
          address: address,
          bytes: data,
          enabled: enabled,
          writeMode: BinLinkWriteMode.overwrite,
        );
    final plan = BinLinkService.plan([
      const BinLinkSegment(
        name: 'a',
        address: 2,
        bytes: [1, 2, 3, 4],
        alignment: 8,
      ),
      const BinLinkSegment(
        name: 'b',
        address: 10,
        bytes: [5, 6, 7, 8],
        alignment: 8,
      ),
      patch(11, [11, 12]),
      patch(3, [9, 8, 7, 6, 5, 4, 3, 2, 1]),
      patch(3, [33]),
      patch(2, [44, 55], enabled: false),
      patch(1, [66, 77]),
    ], fillByte: 0xEE);
    final expected = [
      0xEE,
      66,
      77,
      33,
      8,
      7,
      6,
      5,
      4,
      3,
      2,
      1,
      12,
      8,
      0xEE,
      0xEE,
    ];
    expect(plan.image.materialize(), expected);
    expect(plan.paddingBytes, 3);
    expect(plan.outputCrc32, BinLinkService.computeOutputCrc(expected));
  });

  test('大量逆序段的快速路径逐字节及 CRC 与正常顺序相同', () {
    final bytes = Uint8List(16000);
    final patches = <BinLinkSegment>[];
    for (var i = bytes.length - 1; i >= 0; i--) {
      bytes[i] = i;
      patches.add(
        BinLinkSegment(
          name: 'p',
          address: i,
          bytes: [i & 255],
          writeMode: BinLinkWriteMode.overwrite,
        ),
      );
    }
    for (final withBase in [false, true]) {
      final plan = BinLinkService.plan([
        if (withBase)
          BinLinkSegment(
            name: 'base',
            address: 0,
            bytes: Uint8List(bytes.length),
          ),
        ...patches,
      ], fillByte: 255);
      expect(plan.image.materialize(), bytes);
      expect(plan.outputCrc32, BinLinkService.computeOutputCrc(bytes));
    }
  });

  test('逆序补丁在基底中间留下多个间隔，保留补丁两侧与未命中的完整片段', () {
    final plan = BinLinkService.plan([
      BinLinkSegment(name: 'a', address: 1, bytes: List.generate(10, (i) => i)),
      const BinLinkSegment(name: 'b', address: 14, bytes: [90, 91]),
      for (final start in [11, 8, 4, 0])
        BinLinkSegment(
          name: 'p',
          address: start,
          bytes: [20 + start, 30 + start],
          writeMode: BinLinkWriteMode.overwrite,
        ),
    ], fillByte: 255);
    final expected = [
      20,
      30,
      1,
      2,
      24,
      34,
      5,
      6,
      28,
      38,
      9,
      31,
      41,
      255,
      90,
      91,
    ];
    expect(plan.image.materialize(), expected);
    expect(plan.outputCrc32, BinLinkService.computeOutputCrc(expected));
  });
}
