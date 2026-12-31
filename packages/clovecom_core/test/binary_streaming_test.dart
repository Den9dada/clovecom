import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:clovecom_core/shared/binary/bin_link_segment.dart';
import 'package:clovecom_core/shared/binary/bin_link_service.dart';
import 'package:clovecom_core/shared/binary/byte_source.dart';
import 'package:clovecom_core/shared/binary/hex_lookup_tables.dart';
import 'package:clovecom_core/shared/binary/hex_parser.dart';
import 'package:clovecom_core/shared/binary/hex_text_parser.dart';
import 'package:clovecom_core/shared/binary/hex_writer.dart';
import 'package:clovecom_core/shared/transport/recording.dart';
import 'package:test/test.dart';

void main() {
  test('宽松输入与 CLI 分别保留分组、前缀、奇数位和报错优先级', () {
    final flexible = HexTextParser.parseBytesFlexible;
    final cli = HexTextParser.parsePairedBytes;
    expect(flexible('0xa 0XB;123-4:5,\u30006'), [10, 11, 0x12, 3, 4, 5, 6]);
    expect(flexible('0x ,;'), isEmpty);
    expect(flexible('\u0085AA\u0085'), [0xAA]);
    expect(() => flexible('AA\u0085BB'), throwsFormatException);
    expect(() => flexible('AA_BB'), throwsFormatException);
    expect(cli('0xa 0XB_12-3:4,\u300056'), [0xAB, 0x12, 0x34, 0x56]);
    expect(cli('0x ,_'), isEmpty);
    expect(() => cli('AA;B'), throwsFormatException);
    expect(
      () => cli('Z'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          '长度错误优先',
          '十六进制字节串长度必须为偶数',
        ),
      ),
    );
  });

  test('全部字节的 HEX、ASCII 和跨地址段的 Intel HEX 往返一致', () {
    final data = Uint8List(131103);
    for (var i = 0; i < data.length; i++) {
      data[i] = i;
    }
    final block = data.sublist(0, 256);
    expect(HexTextParser.parsePairedBytes(formatHexBytes(block)), block);
    expect(
      HexLookupTables.hexCompact(block),
      block.map(HexLookupTables.hexByte).join(),
    );
    expect(
      HexLookupTables.asciiLine(block, 1, 255),
      block.getRange(1, 255).map(HexLookupTables.asciiChar).join(),
    );
    final text = HexWriter.bytesToHex(data, baseAddress: 0xFFFD);
    final parsed = IntelHexParser.parse(text);
    expect(parsed.baseAddress, 0xFFFD);
    expect(parsed.bytes, data);
  });

  test('Intel HEX 跳址、逆序和重叠时按输入顺序覆盖，缺口填 FF', () {
    final parsed = IntelHexParser.parse(
      ':020004000506EF\n:020000000102FB\n:02000100AABB98\n:00000001FF',
    );
    expect(parsed.bytes, [1, 0xAA, 0xBB, 0xFF, 5, 6]);
  });

  test('多文件跨段读支持空片段、非零目标偏移及末尾空区间', () {
    final source = ConcatByteSource([
      [],
      [1, 2],
      [],
      [3],
      [4, 5],
      [],
    ]);
    final dst = Uint8List(5);
    source.copyRange(1, 4, dst, 1);
    source.copyRange(5, 5, dst);
    expect(dst, [0, 2, 3, 4, 0]);
    expect(source.readRange(3, 5), [4, 5]);
    expect(ConcatByteSource([]).materialize(), isEmpty);
  });

  test('下游暂停时不提前完成写入，恢复后分块有序且不关闭调用方的流', () async {
    final source = MemoryByteSource([1, 2, 3, 4, 5]);
    final sink = StreamController<List<int>>();
    final received = <List<int>>[];
    final sub = sink.stream.listen(received.add)..pause();
    var done = false;
    final writing = source
        .writeToSink(sink, chunkSize: 2)
        .then((_) => done = true);
    await Future<void>.delayed(Duration.zero);
    final premature = done;
    sub.resume();
    await writing;
    sink.add([6]);
    await sink.close();
    expect(premature, isFalse);
    expect(received, [
      [1, 2],
      [3, 4],
      [5],
      [6],
    ]);
  });

  test('随机覆盖段与逐字节参考实现的镜像、填充量及 CRC 一致', () {
    final random = Random(942);
    for (var iteration = 0; iteration < 100; iteration++) {
      final segments = <BinLinkSegment>[
        const BinLinkSegment(name: 'base', address: 8, bytes: [1, 2, 3, 4]),
        for (var i = 0; i < 50; i++)
          BinLinkSegment(
            name: 'patch',
            address: random.nextInt(100),
            bytes: Uint8List.fromList(
              List.generate(random.nextInt(20), (_) => random.nextInt(256)),
            ),
            writeMode: BinLinkWriteMode.overwrite,
          ),
      ];
      final end = segments.map((s) => s.endAddress).reduce(max);
      final expected = List.filled(end, 0xFF);
      final used = <int>{};
      for (final s in segments) {
        for (var i = 0; i < s.bytes.length; i++) {
          expected[s.address + i] = s.bytes[i];
          used.add(s.address + i);
        }
      }
      final plan = BinLinkService.plan(segments, fillByte: 0xFF);
      expect(plan.image.materialize(), expected);
      expect(plan.paddingBytes, end - used.length);
      expect(plan.outputCrc32, BinLinkService.computeOutputCrc(expected));
    }
  });

  test('报文反序列化后保留对端、序号及字节只读约束', () {
    final packet = RawPacket(
      connectionId: 'a',
      receivedAt: DateTime.utc(2026),
      bytes: [0, 255],
      peer: 'device',
      datagram: true,
      epoch: 2,
      sequence: 5,
    );
    final decoded = RawPacket.fromJson(packet.toJson());
    expect(decoded.toJson(), packet.toJson());
    expect(() => decoded.bytes[0] = 42, throwsUnsupportedError);
  });
}
