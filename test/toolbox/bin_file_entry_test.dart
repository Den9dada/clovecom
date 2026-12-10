import 'package:clovecom/features/toolbox/domain/bin_file_entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  BinFileEntry createEntry(List<int> bytes) =>
      BinFileEntry(name: 'firmware.bin', path: 'firmware.bin', bytes: bytes);

  test('insert/replace/delete/splice 维护字节内容、掩码与撤销历史', () {
    final entry = createEntry([0x01, 0x04]);

    entry.insert(1, [0x102, 0x03]);
    expect(entry.currentBytes, [0x01, 0x02, 0x03, 0x04]);
    expect(entry.hasUnsavedChanges, isTrue);

    entry.replace(1, [0x1AA, 0xBB]);
    expect(entry.currentBytes, [0x01, 0xAA, 0xBB, 0x04]);

    entry.delete(1, 2);
    expect(entry.currentBytes, [0x01, 0x04]);

    entry.splice(1, 1, [0xCC, 0xDD]);
    expect(entry.currentBytes, [0x01, 0xCC, 0xDD]);

    entry.undo();
    expect(entry.currentBytes, [0x01, 0x04]);
    entry.undo();
    expect(entry.currentBytes, [0x01, 0xAA, 0xBB, 0x04]);
    entry.undo();
    expect(entry.currentBytes, [0x01, 0x02, 0x03, 0x04]);
    entry.undo();
    expect(entry.currentBytes, [0x01, 0x04]);
    expect(entry.hasUnsavedChanges, isFalse);
  });

  test('越界编辑或非正删除长度抛出 RangeError', () {
    final entry = createEntry([0x01]);
    expect(() => entry.replace(1, [0xAA]), throwsA(isA<RangeError>()));
    expect(() => entry.insert(2, [0xAA]), throwsA(isA<RangeError>()));
    expect(() => entry.delete(0, 0), throwsA(isA<RangeError>()));
    expect(() => entry.splice(0, 2, [0xAA]), throwsA(isA<RangeError>()));
  });

  test('保存基线仅在导出字节与当前字节一致时清零未保存标记', () {
    final entry = createEntry([0x10, 0x20]);
    entry.replace(0, [0x30]);
    final exported = List<int>.from(entry.currentBytes);
    entry.insert(2, [0x40]);

    entry.markSaved(exported);
    expect(entry.hasUnsavedChanges, isTrue);

    entry.undo();
    expect(entry.hasUnsavedChanges, isFalse);
  });
}
