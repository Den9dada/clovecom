import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:clovecom_core/shared/binary/byte_source.dart';
import 'package:clovecom_core/shared/binary/hex_lookup_tables.dart';
import 'package:flutter/gestures.dart'
    show
        Drag,
        DragDownDetails,
        DragEndDetails,
        DragStartDetails,
        DragUpdateDetails,
        PointerDeviceKind,
        VerticalDragGestureRecognizer,
        kPrimaryMouseButton,
        kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../domain/hex_ascii_line_formatter.dart';

/// 闭区间字节选区 `[start, end]`（`start <= end`）。
typedef HexByteRange = ({int start, int end});

/// 带颜色的闭区间字节高亮 `[start, end]`（如 BIN 拼接覆盖写入的字节区域）。
typedef HexColoredByteRange = ({int start, int end, Color color});

/// HEX 数据预览区内的文件/片段分界标记（偏移量相对于 `bytes[0]`）。
class HexSegmentBoundary {
  const HexSegmentBoundary({
    required this.byteOffset,
    required this.color,
    this.label,
  });

  /// 分界字节偏移（相对 `bytes[0]`）。
  final int byteOffset;

  /// 分界线与标签使用的主题色。
  final Color color;

  /// 可选分界标识文案（展示在 ASCII 列右侧空白区）。
  final String? label;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HexSegmentBoundary &&
          other.byteOffset == byteOffset &&
          other.color == color &&
          other.label == label;

  @override
  int get hashCode => Object.hash(byteOffset, color, label);
}

/// HEX 查看器支持的快捷编辑与选区语义动作。
enum HexViewerAction {
  undo,
  cut,
  copy,
  insertPaste,
  overwritePaste,
  delete,
  fillSelection,
  selectRange,
  selectAll,
  copyOffset,
  exportBin,
  exportHex,
  exportBatchBin,
  exportBatchHex,
}

/// `HexAsciiViewer` 的光标与多字节选区控制器。
class HexAsciiViewerController extends ChangeNotifier {
  int _cursorOffset = -1;
  int? _selectionAnchor;
  int _scrollVersion = 0;

  int get cursorOffset => _cursorOffset;
  int? get selectionAnchor => _selectionAnchor;
  int get scrollVersion => _scrollVersion;

  HexByteRange? get selection {
    final anchor = _selectionAnchor;
    if (anchor == null || _cursorOffset < 0) return null;
    return anchor <= _cursorOffset
        ? (start: anchor, end: _cursorOffset)
        : (start: _cursorOffset, end: anchor);
  }

  bool get hasSelection => selection != null;

  int get selectionLength {
    final range = selection;
    return range == null ? 0 : range.end - range.start + 1;
  }

  void setCursor(int offset, {bool extendSelection = false}) {
    if (extendSelection) {
      _selectionAnchor ??= _cursorOffset >= 0 ? _cursorOffset : offset;
    } else {
      _selectionAnchor = null;
    }
    if (_cursorOffset == offset && !extendSelection) {
      notifyListeners();
      return;
    }
    _cursorOffset = offset;
    notifyListeners();
  }

  void selectRange(int start, int end) {
    final lo = start <= end ? start : end;
    final hi = start <= end ? end : start;
    _selectionAnchor = lo;
    _cursorOffset = hi;
    _scrollVersion++;
    notifyListeners();
  }

  void selectAll(int byteLength) {
    if (byteLength <= 0) {
      clearSelection();
      return;
    }
    _selectionAnchor = 0;
    _cursorOffset = byteLength - 1;
    notifyListeners();
  }

  void clearSelection() {
    if (_selectionAnchor == null) return;
    _selectionAnchor = null;
    notifyListeners();
  }

  void clampToLength(int byteLength) {
    if (byteLength <= 0) {
      if (_cursorOffset != -1 || _selectionAnchor != null) {
        _cursorOffset = -1;
        _selectionAnchor = null;
        notifyListeners();
      }
      return;
    }
    var changed = false;
    if (_cursorOffset >= byteLength) {
      _cursorOffset = byteLength - 1;
      changed = true;
    }
    if (_selectionAnchor != null && _selectionAnchor! >= byteLength) {
      _selectionAnchor = byteLength - 1;
      changed = true;
    }
    if (changed) notifyListeners();
  }
}

class HexAsciiViewer extends StatefulWidget {
  const HexAsciiViewer({
    super.key,
    required this.bytes,
    this.baseAddress = 0,
    this.boundaries = const [],
    this.highlightedTextRanges = const [],
    this.highlightTextColor,
    this.overlayHighlightRanges = const [],
    this.showAddressHoles = false,
    this.controller,
    this.scrollController,
    this.showVerticalScrollbar = true,
    this.onByteChanged,
    this.onScrollChanged,
    this.onContextMenu,
    this.onAction,
  });

  final List<int> bytes;
  final int baseAddress;
  final List<HexSegmentBoundary> boundaries;

  /// 需要仅高亮文本色（不绘制背景）的字节闭区间列表（如 BIN 拼接自动填充字节）。
  final List<HexByteRange> highlightedTextRanges;

  /// [highlightedTextRanges] 使用的文本高亮色，默认为主题警告色。
  final Color? highlightTextColor;

  /// 只标记地址空洞的占位值，所有有效数据沿用普通字节样式。
  final bool showAddressHoles;

  /// 需要柔和底色与底边强调线高亮的字节区间（如覆盖模式写入的补丁字节）。
  final List<HexColoredByteRange> overlayHighlightRanges;
  final HexAsciiViewerController? controller;
  final ScrollController? scrollController;
  final bool showVerticalScrollbar;
  final void Function(int index, int value)? onByteChanged;
  final ValueChanged<ScrollMetrics>? onScrollChanged;
  final void Function(Offset globalPosition)? onContextMenu;
  final bool Function(HexViewerAction action)? onAction;

  @override
  State<HexAsciiViewer> createState() => _HexAsciiViewerState();
}

class _HexAsciiViewerState extends State<HexAsciiViewer> {
  static const _bytesPerLine = 16;
  static const _headerHeight = 36.0;
  static const _lineHeight = 26.0;
  static const _addressColWidth = 100.0;
  static const _asciiColWidth = 132.0;
  static const _gap = FluentSpacing.s6;
  static const _hPad = FluentSpacing.s12;

  ScrollController? _ownScrollCtrl;
  ScrollController get _scrollCtrl => widget.scrollController ?? _ownScrollCtrl!;
  final _horizontalCtrl = ScrollController();
  final _focusNode = FocusNode();
  final _editBuffer = <int, int>{};
  ScrollHoldController? _blankScrollHold;
  Drag? _blankScrollDrag;
  late HexAsciiViewerController _controller;
  late bool _ownsController;
  int _lastScrollVersion = 0;
  bool _dragSelecting = false;
  int _dragAnchor = -1;
  int get _cursorOffset => _controller.cursorOffset;
  set _cursorOffset(int value) => _controller.setCursor(value);
  var _highNibble = true;
  var _addressRadix = 16;
  static const _navIntervalUs = 50000;
  static const _navInitialDelayMs = 1000;
  static const _doubleClickWindowUs = 400000;
  Timer? _navDelayTimer;
  Timer? _navRepeatTimer;
  LogicalKeyboardKey? _navDirection;
  LogicalKeyboardKey? _lastNavUpKey;
  var _lastNavUpMicros = 0;
  double? _cachedCharW;

  HexPainterCache? _cache;

  @override
  void initState() {
    super.initState();
    if (widget.scrollController == null) {
      _ownScrollCtrl = ScrollController();
    }
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? HexAsciiViewerController();
    _lastScrollVersion = _controller.scrollVersion;
    _controller.addListener(_onControllerChanged);
    _scrollCtrl.addListener(_onScroll);
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _cancelBlankScrollDrag();
    _navDelayTimer?.cancel();
    _navRepeatTimer?.cancel();
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) _controller.dispose();
    _focusNode.removeListener(_onFocusChange);
    _scrollCtrl.removeListener(_onScroll);
    _ownScrollCtrl?.dispose();
    _horizontalCtrl.dispose();
    _focusNode.dispose();
    _cache?.dispose();
    super.dispose();
  }

  double _dataAreaEnd(double asciiWidth, double charW) =>
      _hPad +
      _addressColWidth +
      _gap +
      (_bytesPerLine * 3 - 1) * charW +
      charW * 3 +
      asciiWidth;

  void _handleBlankDragDown(DragDownDetails _) {
    if (!_scrollCtrl.hasClients || !_scrollCtrl.position.hasContentDimensions) {
      return;
    }
    _blankScrollHold = _scrollCtrl.position.hold(() => _blankScrollHold = null);
  }

  void _handleBlankDragStart(DragStartDetails details) {
    if (!_scrollCtrl.hasClients || !_scrollCtrl.position.hasContentDimensions) {
      return;
    }
    _blankScrollDrag = _scrollCtrl.position.drag(
      details,
      () => _blankScrollDrag = null,
    );
  }

  void _handleBlankDragUpdate(DragUpdateDetails details) {
    _blankScrollDrag?.update(details);
  }

  void _handleBlankDragEnd(DragEndDetails details) {
    _blankScrollDrag?.end(details);
    _blankScrollDrag = null;
  }

  void _cancelBlankScrollDrag() {
    _blankScrollHold?.cancel();
    _blankScrollHold = null;
    _blankScrollDrag?.cancel();
    _blankScrollDrag = null;
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (_controller.scrollVersion != _lastScrollVersion) {
      _lastScrollVersion = _controller.scrollVersion;
      final sel = _controller.selection;
      _scrollToOffset(sel?.start ?? _controller.cursorOffset);
    }
    setState(() {});
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      _discardDraft();
      _navDelayTimer?.cancel();
      _navRepeatTimer?.cancel();
      _navDelayTimer = null;
      _navRepeatTimer = null;
      _navDirection = null;
      if (widget.onContextMenu == null && _cursorOffset >= 0) {
        _cursorOffset = -1;
        setState(() {});
      }
    }
  }

  @override
  void didUpdateWidget(HexAsciiViewer old) {
    super.didUpdateWidget(old);
    if (!identical(old.scrollController, widget.scrollController)) {
      (old.scrollController ?? _ownScrollCtrl)?.removeListener(_onScroll);
      if (widget.scrollController == null) {
        _ownScrollCtrl ??= ScrollController();
      } else {
        _ownScrollCtrl?.dispose();
        _ownScrollCtrl = null;
      }
      _scrollCtrl.addListener(_onScroll);
    }
    if (!identical(old.controller, widget.controller)) {
      _controller.removeListener(_onControllerChanged);
      if (_ownsController) _controller.dispose();
      _ownsController = widget.controller == null;
      _controller = widget.controller ?? HexAsciiViewerController();
      _lastScrollVersion = _controller.scrollVersion;
      _controller.addListener(_onControllerChanged);
    }

    if (!identical(old.bytes, widget.bytes) ||
        old.baseAddress != widget.baseAddress) {
      _editBuffer.clear();
      _controller.clampToLength(widget.bytes.length);
      _highNibble = true;
    }
  }

  void _onScroll() {
    if (_scrollCtrl.hasClients && _scrollCtrl.position.hasContentDimensions) {
      widget.onScrollChanged?.call(_scrollCtrl.position);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final addrColor = tokens.accentPrimary;
    final highlightColor = widget.highlightTextColor ?? tokens.statusWarning;
    var holeColor = widget.showAddressHoles ? tokens.textMuted : null;
    // 自定义主题颜色冲突时只调整占位值，保留有效数据的正常样式。
    if (holeColor == tokens.textPrimary) {
      holeColor = tokens.accentPrimary != tokens.textPrimary
          ? tokens.accentPrimary
          : tokens.statusWarning;
    }
    final bytes = widget.bytes;
    final showLegend =
        holeColor != null && bytes is SparseBytes && bytes.hasHoles;
    final style = _mono(context);
    if (_cache?.monoStyle != style ||
        _cache?.hexColor != tokens.textPrimary ||
        _cache?.addressColor != addrColor ||
        _cache?.holeColor != holeColor ||
        _cache?.highlightColor != highlightColor) {
      _cache?.dispose();
      _cachedCharW = null;
      _cache = HexPainterCache(
        hexColor: tokens.textPrimary,
        asciiColor: tokens.textPrimary,
        addressColor: addrColor,
        highlightColor: highlightColor,
        holeColor: holeColor,
        monoStyle: style,
      );
    }
    final charW = _cachedCharW ??= () {
      final tp = TextPainter(
        text: TextSpan(text: '0', style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      final width = tp.width;
      tp.dispose();
      return width;
    }();

    return TapRegion(
      onTapOutside: (_) => _focusNode.unfocus(),
      child: FluentCard(
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: tokens.softwareRendering
              ? BorderRadius.zero
              : FluentRadius.overlayBorder,
          clipBehavior: tokens.softwareRendering
              ? Clip.hardEdge
              : Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final asciiWidth = (_bytesPerLine * charW + _gap).clamp(
                _asciiColWidth,
                double.infinity,
              );
              final hexWidth = (_bytesPerLine * 3 - 1) * charW;
              final asciiGap = charW * 3;
              final minimumWidth =
                  _hPad +
                  _addressColWidth +
                  _gap +
                  hexWidth +
                  asciiGap +
                  asciiWidth +
                  _gap;
              final width = minimumWidth > constraints.maxWidth
                  ? minimumWidth
                  : constraints.maxWidth;
              final hasHorizontalScroll = width > constraints.maxWidth;
              final header = SizedBox(
                height: _headerHeight,
                child: ClipRect(
                  child: AnimatedBuilder(
                    animation: _horizontalCtrl,
                    builder: (context, child) {
                      final dx = _horizontalCtrl.hasClients
                          ? _horizontalCtrl.offset
                          : 0.0;
                      return Transform.translate(
                        offset: Offset(-dx, 0),
                        child: child,
                      );
                    },
                    child: OverflowBox(
                      alignment: Alignment.centerLeft,
                      minWidth: width,
                      maxWidth: width,
                      child: _header(
                        context,
                        tokens,
                        addrColor,
                        asciiWidth,
                        charW,
                      ),
                    ),
                  ),
                ),
              );
              final baseScrollBehavior = ScrollConfiguration.of(context);
              final nonMouseDragDevices = baseScrollBehavior.dragDevices
                  .where((device) => device != PointerDeviceKind.mouse)
                  .toSet();
              final innerScrollView = ScrollConfiguration(
                behavior: baseScrollBehavior.copyWith(
                  scrollbars: false,
                  dragDevices: nonMouseDragDevices,
                ),
                child: FluentScrollbar(
                  controller: _horizontalCtrl,
                  thumbVisibility: hasHorizontalScroll,
                  notificationPredicate: (notification) =>
                      notification.metrics.axis == Axis.horizontal,
                  child: SingleChildScrollView(
                    controller: _horizontalCtrl,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: width,
                      child: _buildRows(
                        width,
                        asciiWidth,
                        charW,
                        tokens,
                      ),
                    ),
                  ),
                ),
              );
              final body = widget.bytes.isEmpty
                  ? _empty(context, tokens)
                  : widget.showVerticalScrollbar
                  ? FluentScrollbar(
                      controller: _scrollCtrl,
                      thumbVisibility: true,
                      notificationPredicate: (notification) =>
                          notification.metrics.axis == Axis.vertical &&
                          notification.depth == 1,
                      child: innerScrollView,
                    )
                  : innerScrollView;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Expanded(child: body),
                  if (showLegend) _sparseLegend(context, tokens),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _sparseLegend(BuildContext context, FluentDesignTokens tokens) {
    final l10n = context.l10n;
    return Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(
        horizontal: _hPad,
        vertical: FluentSpacing.s6,
      ),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: tokens.borderSubtle)),
      ),
      child: FluentTooltip(
        message: l10n.hxeAddressHoleTooltip,
        preferBelow: false,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('FF', style: _cache!.hexHoleTP!.text!.style),
            const SizedBox(width: FluentSpacing.s6),
            Flexible(
              child: Text(
                l10n.hxeAddressHoleLegend,
                style: fluentText(
                  size: FluentFontSizes.bodySm,
                  color: tokens.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRows(
    double width,
    double asciiWidth,
    double charW,
    FluentDesignTokens tokens,
  ) {
    final count = (widget.bytes.length + _bytesPerLine - 1) ~/ _bytesPerLine;
    final selection = _controller.selection;

    int hitByte(Offset localPosition, {bool clampRow = false}) {
      final scrollY = _scrollCtrl.hasClients ? _scrollCtrl.offset : 0.0;
      var row = ((localPosition.dy + scrollY) / _lineHeight).floor();
      if (row < 0 || row >= count) {
        if (!clampRow || count <= 0) return -1;
        row = row.clamp(0, count - 1);
      }
      return _hitByteInRow(
        localPosition.dx,
        row * _bytesPerLine,
        width,
        asciiWidth,
        charW,
        clampHorizontal: clampRow,
      );
    }

    return Focus(
      focusNode: _focusNode,
      onKeyEvent: _onKeyEvent,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          if ((event.buttons & kSecondaryMouseButton) != 0) {
            _discardDraft();
            final hit = hitByte(event.localPosition);
            if (hit >= 0) {
              final sel = _controller.selection;
              final insideSel =
                  sel != null && hit >= sel.start && hit <= sel.end;
              if (!insideSel) {
                _controller.setCursor(hit);
              }
            }
            _focusNode.requestFocus();
            widget.onContextMenu?.call(event.position);
            return;
          }
          if ((event.buttons & kPrimaryMouseButton) != 0) {
            _discardDraft();
            final hit = hitByte(event.localPosition);
            if (hit < 0) {
              if (widget.onContextMenu == null) _focusNode.unfocus();
              return;
            }
            _focusNode.requestFocus();
            final shift = HardwareKeyboard.instance.isShiftPressed;
            if (shift) {
              _controller.setCursor(hit, extendSelection: true);
              _dragSelecting = false;
            } else {
              _dragSelecting = true;
              _dragAnchor = hit;
              _controller.setCursor(hit);
            }
          }
        },
        onPointerMove: (event) {
          if (!_dragSelecting || (event.buttons & kPrimaryMouseButton) == 0) {
            return;
          }
          final hit = hitByte(event.localPosition, clampRow: true);
          if (hit >= 0 && hit != _cursorOffset) {
            if (hit == _dragAnchor) {
              _controller.setCursor(hit);
            } else {
              _controller.selectRange(_dragAnchor, hit);
            }
          }
        },
        onPointerUp: (_) => _dragSelecting = false,
        onPointerCancel: (_) => _dragSelecting = false,
        child: Stack(
          fit: StackFit.expand,
          children: [
            NotificationListener<ScrollMetricsNotification>(
              onNotification: (notification) {
                widget.onScrollChanged?.call(notification.metrics);
                return false;
              },
              child: RepaintBoundary(
                child: ListView.builder(
                  controller: _scrollCtrl,
                  padding: EdgeInsets.zero,
                  itemExtent: _lineHeight,
                  itemCount: count,
                  itemBuilder: (context, row) {
                    final firstByte = row * _bytesPerLine;
                    final cursor =
                        _cursorOffset >= firstByte &&
                            _cursorOffset < firstByte + _bytesPerLine
                        ? _cursorOffset
                        : -1;
                    final rowBoundaries = widget.boundaries.isEmpty
                        ? const <HexSegmentBoundary>[]
                        : [
                            for (final b in widget.boundaries)
                              if (b.byteOffset >= firstByte &&
                                  b.byteOffset < firstByte + _bytesPerLine)
                                b,
                          ];
                    final rowEnd = firstByte + _bytesPerLine - 1;
                    final rowHighlights = widget.highlightedTextRanges.isEmpty
                        ? const <HexByteRange>[]
                        : [
                            for (final r in widget.highlightedTextRanges)
                              if (r.end >= firstByte && r.start <= rowEnd)
                                (
                                  start: math.max(r.start, firstByte),
                                  end: math.min(r.end, rowEnd),
                                ),
                          ];
                    final rowOverlayHighlights =
                        widget.overlayHighlightRanges.isEmpty
                        ? const <HexColoredByteRange>[]
                        : [
                            for (final r in widget.overlayHighlightRanges)
                              if (r.end >= firstByte && r.start <= rowEnd)
                                (
                                  start: math.max(r.start, firstByte),
                                  end: math.min(r.end, rowEnd),
                                  color: r.color,
                                ),
                          ];
                    return CustomPaint(
                      painter: HexEditorPainter(
                        bytes: widget.bytes,
                        baseAddress: widget.baseAddress,
                        boundaries: rowBoundaries,
                        highlightedTextRanges: rowHighlights,
                        overlayHighlightRanges: rowOverlayHighlights,
                        draftByte: _editBuffer[cursor],
                        cursorOffset: cursor,
                        selectionStart: selection?.start ?? -1,
                        selectionEnd: selection?.end ?? -1,
                        highNibble: _highNibble,
                        addressRadix: _addressRadix,
                        addressColWidth: _addressColWidth,
                        asciiColWidth: asciiWidth,
                        gap: _gap,
                        hPad: _hPad,
                        editable: widget.onByteChanged != null,
                        cursorColor: tokens.accentPrimary,
                        charWidth: charW,
                        firstByte: firstByte,
                        cache: _cache!,
                      ),
                    );
                  },
                ),
              ),
            ),
            if (widget.boundaries.isNotEmpty)
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: ClipRect(
                      child: AnimatedBuilder(
                        animation: _scrollCtrl,
                        builder: (context, _) => CustomPaint(
                          painter: _HexBoundaryLabelsPainter(
                            boundaries: widget.boundaries,
                            scrollOffset: _scrollCtrl.hasClients
                                ? _scrollCtrl.offset
                                : 0.0,
                            lineHeight: _lineHeight,
                            bytesPerLine: _bytesPerLine,
                            labelX:
                                _hPad +
                                _addressColWidth +
                                _gap +
                                (_bytesPerLine * 3 - 1) * charW +
                                charW * 3 +
                                _bytesPerLine * charW +
                                12,
                            totalBytes: widget.bytes.length,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (width > _dataAreaEnd(asciiWidth, charW))
              Positioned(
                key: const ValueKey('hex-viewer-blank-scroll-area'),
                left: _dataAreaEnd(asciiWidth, charW),
                top: 0,
                right: 0,
                bottom: 0,
                child: RawGestureDetector(
                  behavior: HitTestBehavior.translucent,
                  gestures: <Type, GestureRecognizerFactory>{
                    VerticalDragGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                          VerticalDragGestureRecognizer
                        >(
                          () => VerticalDragGestureRecognizer(
                            supportedDevices: const {PointerDeviceKind.mouse},
                          ),
                          (instance) {
                            instance
                              ..onDown = _handleBlankDragDown
                              ..onStart = _handleBlankDragStart
                              ..onUpdate = _handleBlankDragUpdate
                              ..onEnd = _handleBlankDragEnd
                              ..onCancel = _cancelBlankScrollDrag;
                          },
                        ),
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header(
    BuildContext c,
    FluentDesignTokens tokens,
    Color ac,
    double asciiWidth,
    double charW,
  ) {
    final r = _radixLabel;
    return Container(
      height: _headerHeight,
      padding: const EdgeInsets.only(left: _hPad, right: _gap),
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: _addressColWidth,
            child: Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onTap: _cycleRadix,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: FluentSpacing.s4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: ac.withValues(alpha: 0.12),
                      borderRadius: FluentRadius.smBorder,
                    ),
                    child: Text(
                      'offset($r)',
                      style: fluentText(
                        size: FluentFontSizes.bodyXs,
                        color: ac,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: _gap),
          _buildHeaderHexRow(c, charW, tokens),
          SizedBox(width: charW * 3),
          SizedBox(
            width: asciiWidth,
            child: Text(
              'ASCII',
              style: fluentText(
                size: FluentFontSizes.bodyXs,
                weight: FontWeight.w600,
                color: tokens.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext c, FluentDesignTokens tokens) => Center(
    child: Text(
      c.l10n.toolboxHexViewerEmpty,
      style: fluentText(
        size: FluentFontSizes.bodyMd,
        color: tokens.textSecondary,
      ),
    ),
  );

  Widget _buildHeaderHexRow(
    BuildContext c,
    double charW,
    FluentDesignTokens tokens,
  ) {
    final headerStyle = _mono(c).copyWith(color: tokens.textSecondary);
    final cellW = charW * 2;
    return Row(
      children: [
        for (var i = 0; i < _bytesPerLine; i++) ...[
          if (i > 0) SizedBox(width: charW),
          SizedBox(
            width: cellW,
            child: Center(
              child: Text(
                _fmtHdr(i),
                maxLines: 1,
                softWrap: false,
                textScaler: TextScaler.noScaling,
                style: headerStyle,
              ),
            ),
          ),
        ],
      ],
    );
  }

  String _fmtHdr(int i) => switch (_addressRadix) {
    8 => i.toRadixString(8).padLeft(2, '0').toUpperCase(),
    10 => i.toString().padLeft(2, '0'),
    _ => i.toRadixString(16).padLeft(2, '0').toUpperCase(),
  };
  String get _radixLabel => switch (_addressRadix) {
    8 => 'o',
    10 => 'd',
    _ => 'h',
  };

  void _cycleRadix() {
    const r = [16, 8, 10];
    final i = r.indexOf(_addressRadix);
    setState(() => _addressRadix = r[(i + 1) % 3]);
  }

  int _getByte(int o) => (o < 0 || o >= widget.bytes.length)
      ? 0
      : (_editBuffer[o] ?? widget.bytes[o]);

  void _discardDraft() {
    _editBuffer.clear();
    _highNibble = true;
  }

  int _hitByteInRow(
    double dx,
    int firstByte,
    double width,
    double asciiWidth,
    double cw, {
    bool clampHorizontal = false,
  }) {
    final rowBytes = (widget.bytes.length - firstByte).clamp(0, _bytesPerLine);
    if (rowBytes <= 0) return -1;
    final maxCol = rowBytes - 1;

    final addrRight = _hPad + _addressColWidth;
    final hexStart = addrRight + _gap;
    final hexEnd = hexStart + (_bytesPerLine * 3 - 1) * cw;
    final aStart = hexEnd + cw * 3;
    final aEnd = _dataAreaEnd(asciiWidth, cw);
    final hexAsciiMid = (hexEnd + aStart) / 2;
    final pitch = cw * 3;

    if (!clampHorizontal && (dx < addrRight || dx >= aEnd)) {
      return -1;
    }

    int column;
    if (dx < hexAsciiMid) {
      // HEX 区域及字节间空白：按列中心中点就近吸附到相邻字节。
      final offX = dx - hexStart;
      column = ((offX + cw * 0.5) / pitch).floor().clamp(0, maxCol);
    } else {
      // ASCII 区域及靠近 ASCII 一侧的间隔：就近吸附到对应 ASCII 字节。
      column = ((dx - aStart) / cw).floor().clamp(0, maxCol);
    }

    return firstByte + column;
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent e) {
    final k = e.logicalKey;

    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      if (e is! KeyDownEvent) return KeyEventResult.ignored;

      // Alt+Insert: 复制当前位置
      if (keyboard.isAltPressed &&
          !keyboard.isControlPressed &&
          k == LogicalKeyboardKey.insert) {
        if (widget.onAction?.call(HexViewerAction.copyOffset) == true) {
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      }

      if (keyboard.isControlPressed && !keyboard.isAltPressed) {
        final action = switch (k) {
          LogicalKeyboardKey.keyZ => HexViewerAction.undo,
          LogicalKeyboardKey.keyX => HexViewerAction.cut,
          LogicalKeyboardKey.keyC => HexViewerAction.copy,
          LogicalKeyboardKey.keyV => HexViewerAction.insertPaste,
          LogicalKeyboardKey.keyB => HexViewerAction.overwritePaste,
          LogicalKeyboardKey.keyE => HexViewerAction.selectRange,
          LogicalKeyboardKey.keyA => HexViewerAction.selectAll,
          _ => null,
        };
        if (action != null) {
          if (action == HexViewerAction.copy) {
            if (_controller.hasSelection &&
                widget.onAction?.call(HexViewerAction.copy) == true) {
              return KeyEventResult.handled;
            }
            if (_cursorOffset >= 0) {
              final start = _cursorOffset ~/ _bytesPerLine * _bytesPerLine;
              final end = (start + _bytesPerLine).clamp(0, widget.bytes.length);
              final line = HexAsciiLineFormatter.formatLine(
                bytes: widget.bytes,
                start: start,
                end: end,
                address: widget.baseAddress + start,
              );
              unawaited(
                Clipboard.setData(
                  ClipboardData(
                    text: '${line.offset}  ${line.hex}  ${line.ascii}',
                  ),
                ),
              );
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          }
          if (widget.onAction?.call(action) == true) {
            return KeyEventResult.handled;
          }
          if (action == HexViewerAction.selectAll && widget.bytes.isNotEmpty) {
            _controller.selectAll(widget.bytes.length);
            return KeyEventResult.handled;
          }
        }
      }
      return KeyEventResult.ignored;
    }

    if (e is KeyDownEvent &&
        k == LogicalKeyboardKey.delete &&
        widget.onAction?.call(HexViewerAction.delete) == true) {
      return KeyEventResult.handled;
    }

    // --- Arrow key navigation (common: preview + edit) ---
    final isArrow =
        k == LogicalKeyboardKey.arrowLeft ||
        k == LogicalKeyboardKey.arrowRight ||
        k == LogicalKeyboardKey.arrowUp ||
        k == LogicalKeyboardKey.arrowDown;

    if (_cursorOffset < 0) {
      if (e is! KeyDownEvent || !isArrow || !_scrollCtrl.hasClients) {
        return KeyEventResult.ignored;
      }
      final row = (_scrollCtrl.offset / _lineHeight).ceil();
      setState(() {
        _cursorOffset = (row * _bytesPerLine).clamp(0, widget.bytes.length - 1);
      });
      _scrollToCursor();
      return KeyEventResult.handled;
    }

    if (isArrow && e is KeyDownEvent) {
      _highNibble = true;
      _doNav(k); // always move one step

      _navDelayTimer?.cancel();
      _navRepeatTimer?.cancel();

      final now = e.timeStamp.inMicroseconds;
      final isDoubleClick =
          _lastNavUpKey == k && now - _lastNavUpMicros < _doubleClickWindowUs;

      if (isDoubleClick) {
        _navDirection = k;
        _navDelayTimer = Timer(
          const Duration(milliseconds: _navInitialDelayMs),
          () {
            _navRepeatTimer = Timer.periodic(
              const Duration(microseconds: _navIntervalUs),
              (_) {
                final dir = _navDirection;
                if (dir != null) _doNav(dir);
              },
            );
          },
        );
      }

      return KeyEventResult.handled;
    }

    if (isArrow && e is KeyUpEvent) {
      _lastNavUpKey = k;
      _lastNavUpMicros = e.timeStamp.inMicroseconds;
      _navDelayTimer?.cancel();
      _navRepeatTimer?.cancel();
      _navDelayTimer = null;
      _navRepeatTimer = null;
      _navDirection = null;
      return KeyEventResult.handled;
    }

    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final isRepeat = e is KeyRepeatEvent;

    // --- Preview mode: enter + escape ---
    if (widget.onByteChanged == null) {
      if (k == LogicalKeyboardKey.enter) {
        _discardDraft();
        if (_cursorOffset < widget.bytes.length - 1) _cursorOffset++;
        _scrollToCursor();
        setState(() {});
        return KeyEventResult.handled;
      }

      if (k == LogicalKeyboardKey.escape) {
        _discardDraft();
        _cursorOffset = -1;
        _highNibble = true;
        _focusNode.unfocus();
        setState(() {});
        return KeyEventResult.handled;
      }

      return KeyEventResult.ignored;
    }

    // --- Edit mode: hex input ---
    if (k == LogicalKeyboardKey.escape) {
      _discardDraft();
      _cursorOffset = -1;
      _highNibble = true;
      _focusNode.unfocus();
      setState(() {});
      return KeyEventResult.handled;
    }

    if (k == LogicalKeyboardKey.enter) {
      _discardDraft();
      _highNibble = true;
      if (_cursorOffset < widget.bytes.length - 1) _cursorOffset++;
      _scrollToCursor();
      setState(() {});
      return KeyEventResult.handled;
    }

    if (!isRepeat) {
      final h = _keyHex(k);
      if (h != null) {
        _inputHex(h);
        _scrollToCursor();
        setState(() {});
        return KeyEventResult.handled;
      }
    }

    return KeyEventResult.ignored;
  }

  void _doNav(LogicalKeyboardKey k) {
    if (_cursorOffset < 0) return;
    _discardDraft();
    var next = _cursorOffset;
    if (k == LogicalKeyboardKey.arrowLeft) {
      if (next > 0) next--;
    } else if (k == LogicalKeyboardKey.arrowRight) {
      if (next < widget.bytes.length - 1) next++;
    } else if (k == LogicalKeyboardKey.arrowUp) {
      if (next >= _bytesPerLine) next -= _bytesPerLine;
    } else if (k == LogicalKeyboardKey.arrowDown) {
      if (next + _bytesPerLine < widget.bytes.length) {
        next += _bytesPerLine;
      }
    }
    final shift = HardwareKeyboard.instance.isShiftPressed;
    _controller.setCursor(next, extendSelection: shift);
    _scrollToCursor();
  }

  void _inputHex(int hv) {
    final target = _cursorOffset;
    if (target < 0 || target >= widget.bytes.length) return;
    if (_highNibble) {
      _editBuffer[target] = (hv << 4) | (widget.bytes[target] & 0x0F);
      _highNibble = false;
    } else {
      final value = (_getByte(target) & 0xF0) | hv;
      _discardDraft();
      widget.onByteChanged?.call(target, value);
      if (target < widget.bytes.length - 1) {
        _controller.setCursor(target + 1);
      } else {
        _controller.clearSelection();
      }
    }
  }

  int? _keyHex(LogicalKeyboardKey k) => switch (k) {
    LogicalKeyboardKey.digit0 => 0,
    LogicalKeyboardKey.digit1 => 1,
    LogicalKeyboardKey.digit2 => 2,
    LogicalKeyboardKey.digit3 => 3,
    LogicalKeyboardKey.digit4 => 4,
    LogicalKeyboardKey.digit5 => 5,
    LogicalKeyboardKey.digit6 => 6,
    LogicalKeyboardKey.digit7 => 7,
    LogicalKeyboardKey.digit8 => 8,
    LogicalKeyboardKey.digit9 => 9,
    LogicalKeyboardKey.keyA => 0xA,
    LogicalKeyboardKey.keyB => 0xB,
    LogicalKeyboardKey.keyC => 0xC,
    LogicalKeyboardKey.keyD => 0xD,
    LogicalKeyboardKey.keyE => 0xE,
    LogicalKeyboardKey.keyF => 0xF,
    _ => null,
  };

  void _scrollToCursor() => _scrollToOffset(_cursorOffset);

  void _scrollToOffset(int offset) {
    if (offset < 0) return;
    final y = (offset ~/ _bytesPerLine) * _lineHeight;
    if (!_scrollCtrl.hasClients) return;
    final vp = _scrollCtrl.position;
    if (y < vp.pixels) {
      _scrollCtrl.jumpTo(y);
    } else if (y + _lineHeight > vp.pixels + vp.viewportDimension) {
      final t = y + _lineHeight - vp.viewportDimension;
      _scrollCtrl.jumpTo(t.clamp(0, vp.maxScrollExtent));
    }
  }

  TextStyle _mono(BuildContext context) => fluentMono(
    size: FluentFontSizes.bodyBase,
    color: context.fluentTokens.textPrimary,
  ).copyWith(height: 1.35);
}

class HexPainterCache {
  static const int _maxAddressCache = 256;

  final Color hexColor, asciiColor, addressColor, highlightColor;
  final Color? holeColor;
  final TextStyle monoStyle;
  final TextStyle _addressStyle;
  final List<TextPainter> hexTP, ascTP, hexHighlightTP, ascHighlightTP;
  final TextPainter? hexHoleTP, ascHoleTP;
  final LinkedHashMap<String, TextPainter> _addrCache = LinkedHashMap();

  HexPainterCache({
    required this.hexColor,
    required this.asciiColor,
    required this.addressColor,
    required this.highlightColor,
    this.holeColor,
    required this.monoStyle,
  }) : _addressStyle = monoStyle.copyWith(color: addressColor),
       hexHoleTP = _holePainter(
         HexLookupTables.hexTable[0xFF],
         monoStyle,
         holeColor,
       ),
       ascHoleTP = _holePainter(
         HexLookupTables.asciiTable[0xFF],
         monoStyle,
         holeColor,
       ),
       hexTP = List<TextPainter>.generate(256, (i) {
         final tp = TextPainter(
           text: TextSpan(
             text: HexLookupTables.hexTable[i],
             style: monoStyle.copyWith(color: hexColor),
           ),
           textDirection: TextDirection.ltr,
         )..layout();
         return tp;
       }, growable: false),
       ascTP = List<TextPainter>.generate(256, (i) {
         final tp = TextPainter(
           text: TextSpan(
             text: HexLookupTables.asciiTable[i],
             style: monoStyle.copyWith(color: asciiColor),
           ),
           textDirection: TextDirection.ltr,
         )..layout();
         return tp;
       }, growable: false),
       hexHighlightTP = List<TextPainter>.generate(256, (i) {
         final tp = TextPainter(
           text: TextSpan(
             text: HexLookupTables.hexTable[i],
             style: monoStyle.copyWith(
               color: highlightColor,
               fontWeight: FontWeight.w600,
             ),
           ),
           textDirection: TextDirection.ltr,
         )..layout();
         return tp;
       }, growable: false),
       ascHighlightTP = List<TextPainter>.generate(256, (i) {
         final tp = TextPainter(
           text: TextSpan(
             text: HexLookupTables.asciiTable[i],
             style: monoStyle.copyWith(
               color: highlightColor,
               fontWeight: FontWeight.w600,
             ),
           ),
           textDirection: TextDirection.ltr,
         )..layout();
         return tp;
       }, growable: false);

  // 空洞只有 FF 和对应的 ASCII 占位字符，无需再缓存两套 256 个字形。
  static TextPainter? _holePainter(String text, TextStyle style, Color? color) {
    if (color == null) return null;
    return TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  TextPainter addressPainter(String label) {
    final existing = _addrCache.remove(label);
    if (existing != null) {
      _addrCache[label] = existing;
      return existing;
    }
    final tp = TextPainter(
      text: TextSpan(text: label, style: _addressStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    if (_addrCache.length >= _maxAddressCache) {
      final evicted = _addrCache.remove(_addrCache.keys.first);
      evicted?.dispose();
    }
    _addrCache[label] = tp;
    return tp;
  }

  void dispose() {
    hexHoleTP?.dispose();
    ascHoleTP?.dispose();
    for (final painter in hexTP) {
      painter.dispose();
    }
    for (final painter in ascTP) {
      painter.dispose();
    }
    for (final painter in hexHighlightTP) {
      painter.dispose();
    }
    for (final painter in ascHighlightTP) {
      painter.dispose();
    }
    for (final painter in _addrCache.values) {
      painter.dispose();
    }
    _addrCache.clear();
  }
}

class HexEditorPainter extends CustomPainter {
  static const _bpl = 16;
  final List<int> bytes;
  final int baseAddress;
  final List<HexSegmentBoundary> boundaries;
  final List<HexByteRange> highlightedTextRanges;
  final List<HexColoredByteRange> overlayHighlightRanges;
  final int? draftByte;
  final int cursorOffset;
  final int selectionStart;
  final int selectionEnd;
  final bool highNibble;
  final int addressRadix;
  final double addressColWidth, asciiColWidth, gap, hPad;
  final bool editable;
  final Color cursorColor;
  final double charWidth;
  final int firstByte;
  final HexPainterCache cache;

  HexEditorPainter({
    required this.bytes,
    required this.baseAddress,
    this.boundaries = const [],
    this.highlightedTextRanges = const [],
    this.overlayHighlightRanges = const [],
    required this.draftByte,
    required this.cursorOffset,
    this.selectionStart = -1,
    this.selectionEnd = -1,
    required this.highNibble,
    required this.addressRadix,
    required this.addressColWidth,
    required this.asciiColWidth,
    required this.gap,
    required this.hPad,
    required this.editable,
    required this.cursorColor,
    required this.charWidth,
    required this.firstByte,
    required this.cache,
  });

  double get _cw => charWidth;
  double get _cellW => _cw * 2;

  bool _isHighlighted(int index) {
    for (final r in highlightedTextRanges) {
      if (index >= r.start && index <= r.end) return true;
    }
    return false;
  }

  @override
  void paint(Canvas cv, Size sz) {
    if (sz.width <= 0 || bytes.isEmpty) return;
    final hStart = hPad + addressColWidth + gap;
    final aStart = hStart + (_bpl * 3 - 1) * _cw + _cw * 3;
    final addrX = hPad;

    const y = 0.0;
    final lineHeight = sz.height;
    final bo = firstByte;
    final end = (bo + _bpl).clamp(0, bytes.length);

    final addr = baseAddress + bo;
    final atp = cache.addressPainter(_fmtAddr(addr));
    atp.paint(cv, Offset(addrX, y + (lineHeight - atp.height) / 2));

    // 覆盖写入字节高亮：在 HEX 与 ASCII 两列绘制柔和主题底色与底部强调线。
    if (overlayHighlightRanges.isNotEmpty) {
      final step = _cellW + _cw;
      for (final r in overlayHighlightRanges) {
        final lo = math.max(r.start, bo);
        final hi = math.min(r.end, end - 1);
        if (hi < lo) continue;
        final leftCol = lo - bo;
        final cols = hi - lo + 1;
        final bgPaint = Paint()..color = r.color.withValues(alpha: 0.16);
        final linePaint = Paint()
          ..color = r.color.withValues(alpha: 0.85)
          ..strokeWidth = 1.5;

        final hexLeft = hStart + leftCol * step - 1;
        final hexW = cols * step - _cw + 2;
        cv.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(hexLeft, y + 2, hexW, lineHeight - 4),
            const Radius.circular(FluentRadius.sm),
          ),
          bgPaint,
        );
        cv.drawLine(
          Offset(hexLeft + 1, y + lineHeight - 2),
          Offset(hexLeft + hexW - 1, y + lineHeight - 2),
          linePaint,
        );

        final ascLeft = aStart + leftCol * _cw;
        final ascW = cols * _cw;
        cv.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(ascLeft, y + 2, ascW, lineHeight - 4),
            const Radius.circular(FluentRadius.sm),
          ),
          bgPaint,
        );
        cv.drawLine(
          Offset(ascLeft, y + lineHeight - 2),
          Offset(ascLeft + ascW, y + lineHeight - 2),
          linePaint,
        );
      }
    }

    // 将本行内连续选区合并为至多 1 个 HEX 矩形 + 1 个 ASCII 矩形，减少 Impeller 碎片绘制命令。
    final rowSelStart = selectionStart >= 0 && selectionEnd >= selectionStart
        ? math.max(selectionStart, bo)
        : -1;
    final rowSelEnd = rowSelStart >= 0 ? math.min(selectionEnd, end - 1) : -1;
    final hasRowSelection = rowSelStart >= 0 && rowSelEnd >= rowSelStart;
    Paint? selectionPaint;
    if (hasRowSelection) {
      selectionPaint = Paint()..color = cursorColor.withValues(alpha: 0.2);
      final selLeftCol = rowSelStart - bo;
      final selCols = rowSelEnd - rowSelStart + 1;
      final step = _cellW + _cw;
      cv.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            hStart + selLeftCol * step - 1,
            y + 2,
            selCols * step,
            lineHeight - 4,
          ),
          const Radius.circular(FluentRadius.sm),
        ),
        selectionPaint,
      );
      cv.drawRect(
        Rect.fromLTWH(
          aStart + selLeftCol * _cw,
          y + 2,
          selCols * _cw,
          lineHeight - 4,
        ),
        selectionPaint,
      );
    }

    // 每个可见字节只查一次片段，HEX 和 ASCII 共享数据来源与着色结果。
    final source = bytes;
    final sparse =
        cache.holeColor != null && source is SparseBytes && source.hasHoles
        ? source
        : null;
    var x = hStart;
    var asciiX = aStart;
    for (var i = bo; i < end; i++) {
      if (i == cursorOffset) {
        final cursorFillPaint = Paint()
          ..color = cursorColor.withValues(alpha: 0.28);
        cv.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y + 2, _cellW, lineHeight - 4),
            const Radius.circular(FluentRadius.sm),
          ),
          cursorFillPaint,
        );
        cv.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(asciiX, y + 2, _cw, lineHeight - 4),
            const Radius.circular(FluentRadius.sm),
          ),
          cursorFillPaint,
        );
        if (editable) {
          final no = highNibble ? 0.0 : _cw;
          cv.drawLine(
            Offset(x + no + 1, y + 2),
            Offset(x + no + 1, y + lineHeight - 2),
            Paint()
              ..color = cursorColor
              ..strokeWidth = 1.5,
          );
        }
      }
      // 仅无数据的地址返回 null，草稿和有效字节（包括 FF）均按原样显示。
      final draft = i == cursorOffset ? draftByte : null;
      final value =
          draft ?? (sparse == null ? source[i] : sparse.dataByteAt(i));
      final TextPainter hex, ascii;
      if (value == null) {
        hex = cache.hexHoleTP!;
        ascii = cache.ascHoleTP!;
      } else {
        final b = value & 0xFF;
        final highlight = _isHighlighted(i);
        hex = highlight ? cache.hexHighlightTP[b] : cache.hexTP[b];
        ascii = highlight ? cache.ascHighlightTP[b] : cache.ascTP[b];
      }
      hex.paint(
        cv,
        Offset(x + (_cellW - hex.width) / 2, y + (lineHeight - hex.height) / 2),
      );
      ascii.paint(cv, Offset(asciiX, y + (lineHeight - ascii.height) / 2));
      x += _cellW + _cw;
      asciiX += _cw;
    }

    if (boundaries.isNotEmpty) {
      _paintBoundaries(cv, sz, hStart, aStart, lineHeight, bo);
    }
  }

  void _paintBoundaries(
    Canvas cv,
    Size sz,
    double hStart,
    double aStart,
    double lineHeight,
    int bo,
  ) {
    final step = _cellW + _cw;
    final hexEnd = hStart + (_bpl * 3 - 1) * _cw;
    final asciiEnd = aStart + _bpl * _cw;

    for (final boundary in boundaries) {
      final col = boundary.byteOffset - bo;
      if (col < 0 || col >= _bpl) continue;
      final linePaint = Paint()
        ..color = boundary.color.withValues(alpha: 0.85)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;

      if (col == 0) {
        // 16 字节对齐边界：沿本行顶边绘制贯穿地址、HEX、ASCII 的清晰分界线，并在左侧加色标。
        cv.drawLine(
          Offset(hPad, 0.75),
          Offset(asciiEnd, 0.75),
          linePaint,
        );
        cv.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(2, 2, 3, lineHeight - 4),
            const Radius.circular(1.5),
          ),
          Paint()..color = boundary.color,
        );
      } else {
        // 非 16 字节对齐边界：在 HEX 与 ASCII 两列同步绘制像素级阶梯分界线。
        final hexSplitX = hStart + col * step - _cw / 2;
        final hexPath = Path()
          ..moveTo(hStart, lineHeight - 0.75)
          ..lineTo(hexSplitX, lineHeight - 0.75)
          ..lineTo(hexSplitX, 0.75)
          ..lineTo(hexEnd, 0.75);
        cv.drawPath(hexPath, linePaint);

        final asciiSplitX = aStart + col * _cw;
        final asciiPath = Path()
          ..moveTo(aStart, lineHeight - 0.75)
          ..lineTo(asciiSplitX, lineHeight - 0.75)
          ..lineTo(asciiSplitX, 0.75)
          ..lineTo(asciiEnd, 0.75);
        cv.drawPath(asciiPath, linePaint);
      }
    }
  }

  String _fmtAddr(int a) => switch (addressRadix) {
    8 => a.toRadixString(8).padLeft(8, '0').toUpperCase(),
    10 => a.toString().padLeft(8, '0'),
    _ => a.toRadixString(16).padLeft(8, '0').toUpperCase(),
  };

  (int, int) _clippedSelection() {
    if (selectionStart < 0 || selectionEnd < selectionStart) return (-1, -1);
    final rowEnd = firstByte + _bpl - 1;
    if (selectionEnd < firstByte || selectionStart > rowEnd) return (-1, -1);
    return (
      math.max(selectionStart, firstByte),
      math.min(selectionEnd, rowEnd),
    );
  }

  bool _boundariesEqual(List<HexSegmentBoundary> other) {
    if (identical(boundaries, other)) return true;
    if (boundaries.length != other.length) return false;
    for (var i = 0; i < boundaries.length; i++) {
      if (boundaries[i] != other[i]) return false;
    }
    return true;
  }

  bool _highlightsEqual(List<HexByteRange> other) {
    if (identical(highlightedTextRanges, other)) return true;
    if (highlightedTextRanges.length != other.length) return false;
    for (var i = 0; i < highlightedTextRanges.length; i++) {
      if (highlightedTextRanges[i] != other[i]) return false;
    }
    return true;
  }

  bool _overlayHighlightsEqual(List<HexColoredByteRange> other) {
    if (identical(overlayHighlightRanges, other)) return true;
    if (overlayHighlightRanges.length != other.length) return false;
    for (var i = 0; i < overlayHighlightRanges.length; i++) {
      if (overlayHighlightRanges[i] != other[i]) return false;
    }
    return true;
  }

  @override
  bool shouldRepaint(HexEditorPainter o) =>
      bytes != o.bytes ||
      draftByte != o.draftByte ||
      cursorOffset != o.cursorOffset ||
      _clippedSelection() != o._clippedSelection() ||
      highNibble != o.highNibble ||
      addressRadix != o.addressRadix ||
      firstByte != o.firstByte ||
      cache != o.cache ||
      editable != o.editable ||
      asciiColWidth != o.asciiColWidth ||
      baseAddress != o.baseAddress ||
      cursorColor != o.cursorColor ||
      !_boundariesEqual(o.boundaries) ||
      !_highlightsEqual(o.highlightedTextRanges) ||
      !_overlayHighlightsEqual(o.overlayHighlightRanges);
}

/// 在 HEX 数据区右侧空白列绘制支持自动换行与防重叠的分界提示徽标。
class _HexBoundaryLabelsPainter extends CustomPainter {
  const _HexBoundaryLabelsPainter({
    required this.boundaries,
    required this.scrollOffset,
    required this.lineHeight,
    required this.bytesPerLine,
    required this.labelX,
    required this.totalBytes,
  });

  final List<HexSegmentBoundary> boundaries;
  final double scrollOffset;
  final double lineHeight;
  final int bytesPerLine;
  final double labelX;
  final int totalBytes;

  @override
  void paint(Canvas canvas, Size size) {
    final availW = size.width - labelX - 8;
    if (availW < 48 || totalBytes <= 0 || boundaries.isEmpty) return;

    const padH = 6.0;
    const padV = 3.0;
    const minGap = 4.0;
    final textMaxW = math.max(24.0, availW - padH * 2);

    var lastBottomY = double.negativeInfinity;
    for (final boundary in boundaries) {
      if (boundary.byteOffset < 0 || boundary.byteOffset >= totalBytes) {
        continue;
      }
      final label = boundary.label?.trim();
      if (label == null || label.isEmpty) continue;

      final row = boundary.byteOffset ~/ bytesPerLine;
      final anchorY = row * lineHeight - scrollOffset;
      // 跳过远离当前视口的分界项，减少 TextPainter 布局开销。
      if (anchorY > size.height + 40) break;
      if (anchorY < -320) continue;

      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: fluentText(
            size: FluentFontSizes.bodyXs,
            weight: FontWeight.w600,
            color: boundary.color,
          ).copyWith(height: 1.3),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: textMaxW);

      final pillW = math.min(availW, tp.width + padH * 2);
      final pillH = tp.height + padV * 2;
      final singleLineCenterOffset = math.max(
        2.0,
        (lineHeight - (tp.preferredLineHeight + padV * 2)) / 2,
      );
      var pillY = anchorY + singleLineCenterOffset;
      if (pillY < lastBottomY + minGap) {
        pillY = lastBottomY + minGap;
      }
      lastBottomY = pillY + pillH;

      if (pillY + pillH < 0 || pillY > size.height) {
        tp.dispose();
        continue;
      }

      final rect = Rect.fromLTWH(labelX, pillY, pillW, pillH);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(FluentRadius.sm)),
        Paint()..color = boundary.color.withValues(alpha: 0.12),
      );
      tp.paint(canvas, Offset(labelX + padH, pillY + padV));
      tp.dispose();
    }
  }

  bool _boundariesEqual(List<HexSegmentBoundary> other) {
    if (identical(boundaries, other)) return true;
    if (boundaries.length != other.length) return false;
    for (var i = 0; i < boundaries.length; i++) {
      if (boundaries[i] != other[i]) return false;
    }
    return true;
  }

  @override
  bool shouldRepaint(_HexBoundaryLabelsPainter old) =>
      scrollOffset != old.scrollOffset ||
      labelX != old.labelX ||
      totalBytes != old.totalBytes ||
      lineHeight != old.lineHeight ||
      bytesPerLine != old.bytesPerLine ||
      !_boundariesEqual(old.boundaries);
}
