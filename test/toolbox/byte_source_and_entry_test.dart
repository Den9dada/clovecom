import 'dart:async';
import 'dart:typed_data';

import 'package:clovecom/features/toolbox/domain/bin_file_entry.dart';
import 'package:clovecom_core/shared/binary/bin_link_segment.dart';
import 'package:clovecom_core/shared/binary/bin_link_service.dart';
import 'package:clovecom_core/shared/binary/byte_source.dart';
import 'package:clovecom_core/shared/checksum/crc_calculator.dart';
import 'package:clovecom_core/shared/checksum/crc_params.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VirtualBinImage / ByteSource', () {
    test('高地址稀疏拼接无需物化全量内存即可随机访问与分块流式输出', () async {
      // 模拟 0x01000000 (16 MiB) 偏移处的 4 字节片段，VirtualBinImage 内存占用仍为 O(1)
      const highAddr = 16 * 1024 * 1024;
      final result = BinLinkService.plan(
        const [
          BinLinkSegment(name: 'boot', address: 0, bytes: [0x11, 0x22]),
          BinLinkSegment(
            name: 'app',
            address: highAddr,
            bytes: [0xAA, 0xBB, 0xCC, 0xDD],
          ),
        ],
        fillByte: 0xFF,
      );

      expect(result.canExport, isTrue);
      expect(result.image, isA<VirtualBinImage>());
      expect(result.image.length, highAddr + 4);
      expect(result.image.byteAt(0), 0x11);
      expect(result.image.byteAt(1), 0x22);
      expect(result.image.byteAt(2), 0xFF);
      expect(result.image.byteAt(highAddr - 1), 0xFF);
      expect(result.image.byteAt(highAddr), 0xAA);
      expect(result.image.byteAt(highAddr + 3), 0xDD);

      final view = result.image.asListView();
      expect(view[highAddr + 1], 0xBB);
      expect(result.image.readRange(highAddr - 2, highAddr + 2), [
        0xFF,
        0xFF,
        0xAA,
        0xBB,
      ]);

      // 小规模镜像验证 writeToSink 完整字节一致性
      final small = BinLinkService.plan(
        const [
          BinLinkSegment(name: 'a', address: 1, bytes: [1, 2]),
          BinLinkSegment(name: 'b', address: 5, bytes: [3]),
        ],
        fillByte: 0xEE,
      );
      final chunks = <int>[];
      final controller = StreamController<List<int>>();
      final sub = controller.stream.listen(chunks.addAll);
      await small.image.writeToSink(controller, chunkSize: 2);
      await controller.close();
      await sub.cancel();
      expect(chunks, [0xEE, 1, 2, 0xEE, 0xEE, 3]);
    });
  });

  group('BinFileEntry 摘要保存基线、CoW 保护与有界撤销栈', () {
    test('单字节原地 replace 保护已导出快照，并在撤销回原点后清零未保存标记', () {
      final entry = BinFileEntry(
        name: 'fw.bin',
        path: 'fw.bin',
        bytes: [0x01, 0x02, 0x03, 0x04],
      );
      expect(entry.hasUnsavedChanges, isFalse);

      final exportedSnapshot = entry.takeExportSnapshot();
      entry.replace(1, [0x99]);
      expect(entry.currentBytes, [0x01, 0x99, 0x03, 0x04]);
      expect(entry.hasUnsavedChanges, isTrue);
      // 导出快照未被原地修改污染
      expect(exportedSnapshot, [0x01, 0x02, 0x03, 0x04]);

      entry.undo();
      expect(entry.currentBytes, [0x01, 0x02, 0x03, 0x04]);
      expect(entry.hasUnsavedChanges, isFalse);

      entry.replace(0, [0x55]);
      entry.markSaved(entry.takeExportSnapshot());
      expect(entry.hasUnsavedChanges, isFalse);
    });

    test('撤销历史遵守 maxHistoryBytes 字节预算并按 FIFO 淘汰最旧项', () {
      final entry = BinFileEntry(
        name: 'budget.bin',
        path: 'budget.bin',
        bytes: List<int>.filled(10, 0),
        maxHistoryBytes: 6,
      );
      entry.replace(0, [1, 1, 1]); // 3B
      entry.replace(3, [2, 2, 2]); // +3B = 6B
      expect(entry.history.length, 2);
      expect(entry.historyBytes, 6);

      entry.replace(6, [3, 3, 3]); // +3B -> 淘汰第一条，剩 6B
      expect(entry.history.length, 2);
      expect(entry.historyBytes, 6);
      expect(entry.history.first.address, 3);

      // 单次操作超过总预算：允许编辑执行，但清空撤销栈避免断链
      entry.replace(0, List<int>.filled(8, 0xAA));
      expect(entry.history, isEmpty);
      expect(entry.historyBytes, 0);
      expect(entry.currentBytes.sublist(0, 8), List<int>.filled(8, 0xAA));
    });
  });

  group('CrcAccumulator 增量等价性', () {
    test('分块 feed 与全量 calculate 在全部预设上逐位一致', () {
      final full = Uint8List.fromList(List<int>.generate(257, (i) => i & 0xFF));
      for (final preset in CrcPresets.all) {
        final acc = CrcCalculator.start(preset.params);
        acc.add(full.sublist(0, 17));
        acc.add(const []);
        acc.add(full.sublist(17, 130));
        acc.add(full.sublist(130));
        expect(
          acc.finish(),
          CrcCalculator.calculate(full, preset.params),
          reason: preset.name,
        );
      }
    });
  });
}
