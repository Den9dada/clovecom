part of 'communication_session_data_view.dart';

const _lineHorizontalPadding = 6.0;

class _SessionRowRenderer {
  _SessionRowRenderer({
    required this.textSelection,
    required this.textLayouts,
    required this.horizontalScroll,
    required this.hexSelection,
    required this.hexFocus,
    required this.onHorizontalRowPointerSignal,
  });

  final _SessionSelectionDelegate textSelection;
  final _VisibleTextLayouts textLayouts;
  final ScrollController horizontalScroll;
  final ValueNotifier<HexByteSelection?> hexSelection;
  final FocusNode hexFocus;
  final PointerSignalEventListener onHorizontalRowPointerSignal;
  static final _nonWideAscii = RegExp(r'[^0-9A-F ]');
  late _SessionRowStyle _style;

  Text? _lastSentText;
  final _shortLineWidths = <String, double?>{};
  late ({
    TextStyle notice,
    TextStyle sent,
    TextStyle received,
    TextStyle receivedPlain,
  })
  _lineStyles;

  TextStyle get sentStyle => _lineStyles.sent;

  void resetLiveText() => _lastSentText = null;

  void configure(_SessionRowStyle style) {
    _style = style;
    resetLiveText();
    _shortLineWidths.clear();
    TextStyle lineStyle(Color color) => TextStyle(
      fontFamily: DesktopTokens.monoFamily,
      fontFamilyFallback: DesktopTokens.monoFallback,
      fontSize: style.fontSize,
      color: color,
    );
    _lineStyles = (
      notice: lineStyle(style.noticeColor),
      sent: lineStyle(style.txColor),
      received: lineStyle(style.rxColor),
      receivedPlain: lineStyle(style.rxTextColor),
    );
  }

  bool isHorizontal(String data) =>
      !_style.wrap && !_fitsWithoutScrolling(data);

  bool _fitsWithoutScrolling(String data) {
    final style = _style;
    final available = style.noWrapWidth;
    if (available == null || data.length > 128) return false;
    if (!_shortLineWidths.containsKey(data)) {
      // 只度量重复的短文本，避免为一次性数据重复排版。
      if (_shortLineWidths.length == 32) {
        _shortLineWidths.remove(_shortLineWidths.keys.first);
      }
      _shortLineWidths[data] = null;
      return false;
    }

    final metrics = style.gutterText;
    final width = _shortLineWidths[data] ??= () {
      final painter = TextPainter(
        text: TextSpan(text: data, style: metrics.text),
        textDirection: metrics.direction,
        textScaler: metrics.scaler,
        locale: metrics.locale,
      );
      try {
        painter.layout();
        return painter.maxIntrinsicWidth;
      } finally {
        painter.dispose();
      }
    }();
    return width <= available;
  }

  Widget buildLine(
    SessionDisplayRow row,
    String data, {
    required bool horizontal,
    required double monoCharWidth,
  }) {
    final style = _style;
    final record = row.record;
    final useFastHorizontalPaint =
        horizontal &&
        style.gutterText.direction == TextDirection.ltr &&
        data.length > 256 &&
        ((style.hex &&
                record.notice == null &&
                record.packet?.bytes is Uint8List &&
                (row.start != 0 || record.packet?.peer == null)) ||
            !_nonWideAscii.hasMatch(data));
    final baseStyle = record.notice != null
        ? _lineStyles.notice
        : record.sent
        ? _lineStyles.sent
        : (style.hex || style.hexAscii)
        ? _lineStyles.received
        : _lineStyles.receivedPlain;
    if (style.hexAscii && record.notice == null && record.packet != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: _lineHorizontalPadding,
          vertical: 1,
        ),
        child: SessionHexAsciiRow(
          row: row,
          stride: style.hexAsciiStride,
          charWidth: monoCharWidth,
          offsetStyle: _lineStyles.receivedPlain.copyWith(
            color: style.timestampColor,
          ),
          hexStyle: baseStyle,
          asciiStyle: _lineStyles.receivedPlain,
          selectionColor:
              style.scheme.selection ??
              (style.scheme.isDark
                  ? AppDesignTokens.fallbackDark.accentSubtle
                  : AppDesignTokens.fallbackLight.accentSubtle),
          selectionListenable: hexSelection,
          focusNode: hexFocus,
        ),
      );
    }
    final spans = !useFastHorizontalPaint && !style.hex && record.notice == null
        ? buildTerminalTextSpans(
            data,
            scheme: style.scheme,
            baseStyle: baseStyle,
          )
        : null;
    final reusable =
        spans == null &&
        record.sent &&
        record.notice == null &&
        data.length <= 3072;
    final previous = reusable ? _lastSentText : null;
    final text = previous != null && identical(previous.data, data)
        ? previous
        : spans != null
        ? Text.rich(
            TextSpan(children: spans),
            softWrap: style.wrap,
            style: baseStyle,
          )
        : Text(data, softWrap: style.wrap, style: baseStyle);
    // 同一配置可以挂载到多个选择节点，行内状态由各自的元素持有。
    if (reusable) _lastSentText = text;
    final Widget horizontalContent = useFastHorizontalPaint
        ? _HorizontalTextPaint(
            selection: textSelection,
            layouts: textLayouts,
            child: text,
          )
        : text;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: _lineHorizontalPadding,
        vertical: 1,
      ),
      child: horizontal
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              controller: horizontalScroll,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerSignal: onHorizontalRowPointerSignal,
                child: style.noWrapWidth != null
                    ? ConstrainedBox(
                        constraints: BoxConstraints(
                          minWidth: style.noWrapWidth!,
                        ),
                        child: horizontalContent,
                      )
                    : horizontalContent,
              ),
            )
          : text,
    );
  }
}
