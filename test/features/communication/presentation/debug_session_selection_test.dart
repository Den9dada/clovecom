import 'dart:typed_data';

import 'package:clovecom/features/communication/application/communication_session_rows.dart';
import 'package:clovecom/features/communication/application/session_history.dart';
import 'package:clovecom/features/communication/presentation/terminal/terminal_text_highlighter.dart';
import 'package:clovecom/features/communication/presentation/session/debug_session_selection.dart';
import 'package:clovecom_core/shared/transport/recording.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('相同文本按报文序号区分，反向选择中文与表情后可脱离窗口复制', () {
    final selection = DebugSessionSelection();
    addTearDown(selection.dispose);
    final rows = SessionDisplayRows()
      ..replace([
        for (var i = 1; i <= 4; i++)
          SessionRecord(null, sequence: i, notice: '甲🙂乙'),
      ], hideReceive: false);
    selection.marks.selectBetween(
      (id: (3, 0), offset: 3),
      (id: (2, 0), offset: 1),
      rows,
      (row) => row.record.notice!,
    );
    expect(selection.marks[(1, 0)], isNull);
    expect(selection.marks[(2, 0)], (start: 1, end: 4, text: '🙂乙'));
    expect(selection.marks[(3, 0)], (start: 0, end: 3, text: '甲🙂'));
    expect(selection.marks[(4, 0)], isNull);
    rows.replace([], hideReceive: false);
    selection.captureMenu(hexAscii: false);
    expect(selection.menuText, '🙂乙甲🙂');
    selection.clear();
    expect(selection.marks.isEmpty, isTrue);
  });

  test('同一报文的多段按续行偏移区分，着色指令不占选区字符', () {
    final packet = RawPacket.fromInput(
      TransportInput(Uint8List(2049)),
      connectionId: 'udp',
      receivedAt: DateTime.utc(2026),
      epoch: 1,
      sequence: 1,
    );
    final rows = SessionDisplayRows()
      ..replace([SessionRecord(packet, sequence: 1)], hideReceive: false);
    final marks = DebugTextMarks();
    addTearDown(marks.dispose);
    marks.selectBetween(
      (id: (1, 0), offset: 1),
      (id: (1, 1024), offset: 2),
      rows,
      (_) => terminalPlainText('\x1b[31mABC\x1b[0m'),
    );
    expect(marks.text, 'BCAB');
    expect(marks[(1, 2048)], isNull);
  });

  test('打开菜单后历史窗口轮换，复制仍取按下右键时的字节', () {
    final selection = DebugSessionSelection();
    addTearDown(selection.dispose);
    final packet = RawPacket.fromInput(
      TransportInput(Uint8List.fromList([0x41, 0x00, 0x42, 0xff])),
      connectionId: 'udp',
      receivedAt: DateTime.utc(2026),
      epoch: 1,
      sequence: 7,
    );
    final records = [SessionRecord(packet, sequence: 7)];
    selection.hex.value = (
      record: records.single,
      anchorByte: 3,
      focusByte: 1,
      fromAscii: true,
    );
    selection.captureMenu(hexAscii: true);
    records.clear();
    expect(selection.copyHex()?.text, '.B.');
    selection.hex.value = null;
    expect(selection.menuHex, (text: '.B.', byteCount: 3, fromAscii: true));
    selection.captureMenu(hexAscii: true);
    expect(selection.menuHex, isNull);
  });

  test('反向字节选区只复制选中范围，普通列表的非字节值不截断', () {
    final selection = DebugSessionSelection();
    addTearDown(selection.dispose);
    for (final data in [
      Uint8List.fromList([1, 15, 170, 2]),
      [1, 15, 426, 2],
    ]) {
      selection.hex.value = (
        record: SessionRecord(
          RawPacket(
            connectionId: 'a',
            receivedAt: DateTime.utc(2026),
            bytes: data,
          ),
        ),
        anchorByte: 2,
        focusByte: 1,
        fromAscii: false,
      );
      expect(selection.copyHex()?.text, data is Uint8List ? '0F AA' : '0F 1AA');
    }
  });

  test('选区对应的记录无字节时不产生复制内容', () {
    final selection = DebugSessionSelection();
    addTearDown(selection.dispose);
    final packet = RawPacket.fromInput(
      TransportInput(Uint8List(0)),
      connectionId: 'udp',
      receivedAt: DateTime.utc(2026),
      epoch: 1,
      sequence: 1,
    );
    selection.hex.value = (
      record: SessionRecord(packet, sequence: 1),
      anchorByte: 0,
      focusByte: 0,
      fromAscii: false,
    );
    expect(selection.copyHex(), isNull);
  });
}
