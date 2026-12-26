part of 'communication_session_data_view.dart';

const _lineHorizontalPadding = 6.0;

class _SessionRowRenderer {
  _SessionRowRenderer({
    required this.textSelection,
    required this.textLayouts,
    required this.hexSelection,
    required this.hexFocus,
    required this.onVerticalWheel,
    required this.onCtrlWheelZoom,
  });

  final _SessionSelectionDelegate textSelection;
  final _VisibleTextLayouts textLayouts;
  final ValueNotifier<HexByteSelection?> hexSelection;
  final FocusNode hexFocus;
  final ValueChanged<double> onVerticalWheel;
  final ValueChanged<double> onCtrlWheelZoom;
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
    TextStyle lineStyle(Color color) => fluentMono(
      size: style.fontSize,
      color: color,
      height: 1.4,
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
                  ? FluentDesignTokens.fallbackDark.accentSubtle
                  : FluentDesignTokens.fallbackLight.accentSubtle),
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
    final marked = _MarkedText(
      id: row.id,
      marks: textSelection.marks,
      color:
          style.scheme.selection ??
          (style.scheme.isDark
              ? FluentDesignTokens.fallbackDark.accentSubtle
              : FluentDesignTokens.fallbackLight.accentSubtle),
      child: text,
    );
    final Widget horizontalContent = useFastHorizontalPaint
        ? _HorizontalTextPaint(
            selection: textSelection,
            layouts: textLayouts,
            child: marked,
          )
        : marked;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: _lineHorizontalPadding,
        vertical: 1,
      ),
      child: horizontal
          ? _HorizontalRowScrollView(
              minWidth: style.horizontalMinWidth,
              onVerticalWheel: onVerticalWheel,
              onCtrlWheelZoom: onCtrlWheelZoom,
              child: horizontalContent,
            )
          : marked,
    );
  }
}

/// 只用当前段落的排版定位字符，不保存屏幕坐标，也不依赖段落自身的选区。
class _MarkedText extends SingleChildRenderObjectWidget {
  const _MarkedText({
    required this.id,
    required this.marks,
    required this.color,
    required super.child,
  });

  final SessionRowId id;
  final DebugTextMarks marks;
  final Color color;

  @override
  _RenderMarkedText createRenderObject(BuildContext context) =>
      _RenderMarkedText(id, marks, color);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMarkedText renderObject,
  ) {
    renderObject.update(id, marks, color);
  }
}

class _RenderMarkedText extends RenderProxyBox {
  _RenderMarkedText(this._id, this._marks, this._color);

  SessionRowId _id;
  DebugTextMarks _marks;
  Color _color;
  TextMark? _mark;
  bool get marked => _mark != null;

  void update(SessionRowId id, DebugTextMarks marks, Color color) {
    if (_marks != marks) {
      if (attached) _marks.removeListener(_sync);
      _marks = marks;
      if (attached) _marks.addListener(_sync);
    }
    _id = id;
    if (_color != color) {
      _color = color;
      markNeedsPaint();
    }
    _sync();
  }

  void _sync() {
    final next = _marks[_id];
    if (_mark == next) return;
    _mark = next;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _marks.addListener(_sync);
    _sync();
  }

  @override
  void detach() {
    _marks.removeListener(_sync);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final mark = _mark;
    if (mark != null) {
      var node = child;
      while (node is RenderProxyBox) {
        node = node.child;
      }
      final text = node is RenderParagraph ? node.text.toPlainText() : null;
      if (node is RenderParagraph &&
          text != null &&
          mark.end <= text.length &&
          text.startsWith(mark.text, mark.start)) {
        final range = TextSelection(
          baseOffset: mark.start,
          extentOffset: mark.end,
        );
        final paint = Paint()..color = _color;
        for (final box in node.getBoxesForSelection(range)) {
          context.canvas.drawRect(box.toRect().shift(offset), paint);
        }
      }
    }
    super.paint(context, offset);
  }
}

/// 不换行模式下的单行横向滚动容器。
///
/// 每行持有独立的 `ScrollController(keepScrollOffset: false)`，并显式关闭桌面默认自动附加的
/// 横向 `Scrollbar`，避免多行共享同一控制器在 Windows 上触发 `Scrollbar` 异常；同时接管滚轮信号：
/// - `Ctrl + 滚轮` 转发给字号缩放；
/// - `Shift + 滚轮` 映射为本行横向滚动，不穿透到外层纵向滚动；
/// - 纵向为主的滚轮事件（含带微小横向偏移的斜向滚轮）转发给外层纵向滚动；
/// - 横向为主的滚轮事件交给本行横向滚动。
class _HorizontalRowScrollView extends StatefulWidget {
  const _HorizontalRowScrollView({
    required this.minWidth,
    required this.onVerticalWheel,
    required this.onCtrlWheelZoom,
    required this.child,
  });

  final double? minWidth;
  final ValueChanged<double> onVerticalWheel;
  final ValueChanged<double> onCtrlWheelZoom;
  final Widget child;

  @override
  State<_HorizontalRowScrollView> createState() =>
      _HorizontalRowScrollViewState();
}

class _HorizontalRowScrollViewState extends State<_HorizontalRowScrollView> {
  final ScrollController _controller = ScrollController(
    keepScrollOffset: false,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final mods = HardwareKeyboard.instance;
    final dy = event.scrollDelta.dy;
    final dx = event.scrollDelta.dx;
    if (mods.isControlPressed) {
      if (dy == 0) return;
      GestureBinding.instance.pointerSignalResolver.register(
        event,
        (_) => widget.onCtrlWheelZoom(dy),
      );
      return;
    }
    if (mods.isShiftPressed) {
      final delta = dy != 0 ? dy : dx;
      if (delta == 0) return;
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        if (!mounted || !_controller.hasClients) return;
        final position = _controller.position;
        if (!position.hasContentDimensions) return;
        final target = (position.pixels + delta).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        if (target != position.pixels) {
          _controller.jumpTo(target);
        }
      });
      return;
    }
    if (dy != 0 && dy.abs() >= dx.abs()) {
      GestureBinding.instance.pointerSignalResolver.register(
        event,
        (_) => widget.onVerticalWheel(dy),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context).copyWith(scrollbars: false);
    final content = widget.minWidth != null
        ? ConstrainedBox(
            constraints: BoxConstraints(minWidth: widget.minWidth!),
            child: widget.child,
          )
        : widget.child;
    return ScrollConfiguration(
      behavior: behavior,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        controller: _controller,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerSignal: _onPointerSignal,
          child: content,
        ),
      ),
    );
  }
}
