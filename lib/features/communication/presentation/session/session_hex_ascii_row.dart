import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../application/communication_session_rows.dart';
import 'debug_session_selection.dart';

/// 支持自适应列宽与 HEX ↔ ASCII 双向字节同步选区高亮的行组件。
class SessionHexAsciiRow extends StatelessWidget {
  const SessionHexAsciiRow({
    super.key,
    required this.row,
    required this.stride,
    required this.charWidth,
    required this.offsetStyle,
    required this.hexStyle,
    required this.asciiStyle,
    required this.selectionColor,
    required this.selectionListenable,
    required this.focusNode,
  });

  final SessionDisplayRow row;
  final int stride;
  final double charWidth;
  final TextStyle offsetStyle;
  final TextStyle hexStyle;
  final TextStyle asciiStyle;
  final Color selectionColor;
  final ValueNotifier<HexByteSelection?> selectionListenable;
  final FocusNode focusNode;

  int _hitHexByte(double dx, int byteCount) {
    final half = stride >= 8 ? stride ~/ 2 : -1;
    final charPos = dx / charWidth;
    final adjusted = (half > 0 && charPos > half * 3) ? charPos - 1.0 : charPos;
    final idx = (adjusted / 3.0).floor();
    return idx.clamp(0, math.max(0, byteCount - 1));
  }

  int _hitAsciiByte(double dx, int byteCount) {
    final charPos = (dx / charWidth) - 1.0; // 跳过前导 '|'
    final idx = charPos.floor();
    return idx.clamp(0, math.max(0, byteCount - 1));
  }

  (int, int) _hexCharSpan(int lo, int hi) {
    final half = stride >= 8 ? stride ~/ 2 : -1;
    int byteStartChar(int i) => i * 3 + (half > 0 && i >= half ? 1 : 0);
    return (byteStartChar(lo), byteStartChar(hi) + 2);
  }

  TextSpan _buildHighlightedSpan(
    String text,
    TextStyle style,
    int? hlStart,
    int? hlEnd,
    Color hlColor,
  ) {
    if (hlStart == null ||
        hlEnd == null ||
        hlStart >= text.length ||
        hlEnd <= hlStart) {
      return TextSpan(text: text, style: style);
    }
    final s = hlStart.clamp(0, text.length);
    final e = hlEnd.clamp(s, text.length);
    return TextSpan(
      style: style,
      children: [
        if (s > 0) TextSpan(text: text.substring(0, s)),
        TextSpan(
          text: text.substring(s, e),
          style: style.copyWith(backgroundColor: hlColor),
        ),
        if (e < text.length) TextSpan(text: text.substring(e)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final parts = row.hexAsciiParts(stride: stride);
    final byteCount = parts.byteCount;
    final offsetWidth = (charWidth * 5.5).ceilToDouble();
    final hexCols = stride * 3 - 1 + (stride >= 8 ? 1 : 0) + 2;
    final hexWidth = (charWidth * hexCols).ceilToDouble();
    final asciiWidth = (charWidth * (stride + 2) + 4).ceilToDouble();
    final seq = row.record.sequence;

    void startSelect(int localByte, {required bool fromAscii}) {
      if (byteCount == 0) return;
      focusNode.requestFocus();
      final abs = row.start + localByte;
      selectionListenable.value = (
        sequence: seq,
        anchorByte: abs,
        focusByte: abs,
        fromAscii: fromAscii,
      );
    }

    void updateSelect(int localByte, {required bool fromAscii}) {
      if (byteCount == 0) return;
      final cur = selectionListenable.value;
      final abs = row.start + localByte;
      if (cur != null && cur.sequence == seq) {
        if (cur.focusByte != abs) {
          selectionListenable.value = (
            sequence: seq,
            anchorByte: cur.anchorByte,
            focusByte: abs,
            fromAscii: cur.fromAscii,
          );
        }
      } else {
        startSelect(localByte, fromAscii: fromAscii);
      }
    }

    return SelectionContainer.disabled(
      child: ValueListenableBuilder<HexByteSelection?>(
        valueListenable: selectionListenable,
        builder: (context, sel, _) {
          int? hexHlStart, hexHlEnd, asciiHlStart, asciiHlEnd;
          if (sel != null && sel.sequence == seq && byteCount > 0) {
            final selLo = math.min(sel.anchorByte, sel.focusByte);
            final selHi = math.max(sel.anchorByte, sel.focusByte);
            final rowLo = row.start;
            final rowHi = row.start + byteCount - 1;
            if (selHi >= rowLo && selLo <= rowHi) {
              final lo = math.max(selLo, rowLo) - rowLo;
              final hi = math.min(selHi, rowHi) - rowLo;
              (hexHlStart, hexHlEnd) = _hexCharSpan(lo, hi);
              asciiHlStart = 1 + lo;
              asciiHlEnd = 1 + hi + 1;
            }
          }

          final hexDisplay = parts.hexPart.trimRight();
          final rowWidget = Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              SizedBox(
                width: offsetWidth,
                child: Text(parts.offset, softWrap: false, style: offsetStyle),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanDown: (d) => startSelect(
                  _hitHexByte(d.localPosition.dx, byteCount),
                  fromAscii: false,
                ),
                onPanUpdate: (d) => updateSelect(
                  _hitHexByte(d.localPosition.dx, byteCount),
                  fromAscii: false,
                ),
                child: MouseRegion(
                  cursor: SystemMouseCursors.text,
                  child: SizedBox(
                    width: hexWidth,
                    child: Text.rich(
                      _buildHighlightedSpan(
                        hexDisplay,
                        hexStyle,
                        hexHlStart,
                        hexHlEnd,
                        selectionColor,
                      ),
                      softWrap: false,
                    ),
                  ),
                ),
              ),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanDown: (d) => startSelect(
                  _hitAsciiByte(d.localPosition.dx, byteCount),
                  fromAscii: true,
                ),
                onPanUpdate: (d) => updateSelect(
                  _hitAsciiByte(d.localPosition.dx, byteCount),
                  fromAscii: true,
                ),
                child: MouseRegion(
                  cursor: SystemMouseCursors.text,
                  child: SizedBox(
                    width: asciiWidth,
                    child: Text.rich(
                      _buildHighlightedSpan(
                        parts.asciiPart,
                        asciiStyle,
                        asciiHlStart,
                        asciiHlEnd,
                        selectionColor,
                      ),
                      softWrap: false,
                    ),
                  ),
                ),
              ),
              if (parts.peer != null) ...[
                const SizedBox(width: 8),
                Text(parts.peer!, softWrap: false, style: offsetStyle),
              ],
            ],
          );

          return ClipRect(
            child: Align(alignment: Alignment.centerLeft, child: rowWidget),
          );
        },
      ),
    );
  }
}
