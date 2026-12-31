import 'dart:math' as math;

import 'package:clovecom_core/shared/binary/hex_lookup_tables.dart';
import 'package:flutter/foundation.dart';

import '../../application/communication_session_rows.dart';
import '../../application/session_history.dart';

typedef HexByteSelection = ({
  SessionRecord record,
  int anchorByte,
  int focusByte,
  bool fromAscii,
});

typedef HexSelectionCopy = ({String text, int byteCount, bool fromAscii});

/// 行身份使用报文序号、续行起始字节。字符偏移和 Flutter 一样按 UTF-16 计数。
typedef SessionRowId = (int, int);
typedef TextEndpoint = ({SessionRowId id, int offset});
typedef TextMark = ({int start, int end, String text});

/// 仅在选择操作时更新。行卸载、重新布局和历史分页都不改变标记。
class DebugTextMarks extends ChangeNotifier {
  Map<SessionRowId, TextMark> _ranges = const {};
  String? _copy;

  TextMark? operator [](SessionRowId id) => _ranges[id];
  bool get isEmpty => _ranges.isEmpty;
  String get text => _copy ??= _ranges.values.map((mark) => mark.text).join();

  /// 起拖行可以已经离屏。仅对选中区间取数，复用拖动期间未改变的完整行。
  void selectBetween(
    TextEndpoint anchor,
    TextEndpoint focus,
    SessionDisplayRows rows,
    String Function(SessionDisplayRow) readText,
  ) {
    final a = rows.indexOf(anchor.id);
    final b = rows.indexOf(focus.id);
    if (a == null || b == null) return;
    final reverse = a > b || (a == b && anchor.offset > focus.offset);
    final low = reverse ? focus : anchor;
    final high = reverse ? anchor : focus;
    final ranges = <SessionRowId, TextMark>{};
    for (var i = math.min(a, b); i <= math.max(a, b); i++) {
      final row = rows[i];
      final id = row.id;
      final content = readText(row);
      final cached = _ranges[id];
      if (id != low.id &&
          id != high.id &&
          cached != null &&
          cached.start == 0 &&
          cached.text == content) {
        ranges[id] = cached;
        continue;
      }
      final start = id == low.id ? low.offset.clamp(0, content.length) : 0;
      final end = id == high.id
          ? high.offset.clamp(0, content.length)
          : content.length;
      if (start < end) {
        ranges[id] = (
          start: start,
          end: end,
          text: content.substring(start, end),
        );
      }
    }
    replace(ranges);
  }

  void replace(Map<SessionRowId, TextMark> ranges) {
    if (mapEquals(_ranges, ranges)) return;
    _ranges = Map.unmodifiable(ranges);
    _copy = null;
    notifyListeners();
  }

  void clear() => replace(const {});
}

class DebugSessionSelection {
  final marks = DebugTextMarks();
  String menuText = '';
  HexSelectionCopy? menuHex;
  final hex = ValueNotifier<HexByteSelection?>(null);

  // 菜单打开期间记录可能被窗口裁剪，启用状态和复制内容取自同一快照。
  void captureMenu({required bool hexAscii}) {
    menuText = hexAscii ? '' : marks.text;
    menuHex = hexAscii ? copyHex() : null;
  }

  void clear() {
    marks.clear();
    menuText = '';
    menuHex = null;
    hex.value = null;
  }

  HexSelectionCopy? copyHex() {
    final selection = hex.value;
    if (selection == null) return null;
    // 只引用起拖的报文，切换历史窗口后也能复制同一段字节。
    final bytes = selection.record.packet?.bytes;
    if (bytes == null || bytes.isEmpty) return null;
    final low = math
        .min(selection.anchorByte, selection.focusByte)
        .clamp(0, bytes.length - 1);
    final high = math
        .max(selection.anchorByte, selection.focusByte)
        .clamp(0, bytes.length - 1);
    final String text;
    if (bytes is Uint8List) {
      text = selection.fromAscii
          ? HexLookupTables.asciiLine(bytes, low, high + 1)
          : HexLookupTables.hexLine(bytes, low, high + 1);
    } else {
      // 普通列表可能含非字节整数，保持与调试视窗一致，不静默截断。
      final selected = bytes.getRange(low, high + 1);
      text = selection.fromAscii
          ? String.fromCharCodes(
              selected.map((b) => b >= 32 && b <= 126 ? b : 46),
            )
          : selected
                .map(
                  (b) => b >= 0 && b <= 255
                      ? HexLookupTables.hexByte(b)
                      : b.toRadixString(16).padLeft(2, '0').toUpperCase(),
                )
                .join(' ');
    }
    return (
      text: text,
      byteCount: high - low + 1,
      fromAscii: selection.fromAscii,
    );
  }

  void dispose() {
    marks.dispose();
    hex.dispose();
  }
}
