import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../application/terminal/terminal_engine.dart';
import '../../../../shared/fluent/fluent.dart';
import 'terminal_text_highlighter.dart';
import '../session/session_gutter_kernel.dart';

/// 终端等宽字体名（统一来源于 `AppTypography` 深模块）。
const kTerminalFontFamily = AppTypography.terminalFontFamily;

/// 视口内的一组预排版渲染指令（可跨帧按行 ID 缓存复用）。
class _CachedRowRender {
  _CachedRowRender({
    required this.bgRuns,
    required this.textSegments,
    required this.decorations,
  });

  final List<_BgRun> bgRuns;
  final List<_TextSegment> textSegments;
  final List<_DecorationRun> decorations;

  void dispose() {
    for (final seg in textSegments) {
      seg.paragraph.dispose();
    }
  }
}

class _BgRun {
  const _BgRun(this.startCol, this.spanCols, this.color);
  final int startCol;
  final int spanCols;
  final Color color;
}

class _TextSegment {
  const _TextSegment(this.col, this.paragraph);
  final int col;
  final ui.Paragraph paragraph;
}

enum _DecorationKind { underline, strikethrough, overline }

class _DecorationRun {
  const _DecorationRun({
    required this.startCol,
    required this.spanCols,
    required this.color,
    required this.kind,
    this.underlineStyle = 0,
  });

  final int startCol;
  final int spanCols;
  final Color color;
  final _DecorationKind kind;
  final int underlineStyle;
}

/// 高性能自定义终端画布（LeafRenderObjectWidget）。
///
/// - 单一 `RenderBox` 直接操作 `Canvas`，不创建单元格/行级 Widget 树；
/// - 强制使用随应用打包的 `MapleMonoCN` 2:1 中英等宽字体；
/// - 基于 `GhosttyRenderStateRowId` 做行级 `ui.Paragraph` LRU 缓存；
/// - 纯 ASCII 行走整行快路径，含 CJK/宽字符行按 `col * cellWidth` 精确网格定位；
/// - 支持原生跟踪选区、全回滚搜索高亮、动态配色、细分下划线、光标及 Windows IME 预编辑预览。
class RenderTerminal extends LeafRenderObjectWidget {
  const RenderTerminal({
    super.key,
    required this.engine,
    required this.scheme,
    required this.fontSize,
    required this.repaintVersion,
    required this.hasFocus,
    this.repaintListenable,
    this.fixedCols,
    this.semanticHighlight = true,
    this.showLineNumbers = true,
    this.showTimestamps = true,
    this.timestampMillis = false,
    this.gutterPadding = true,
    this.wideGutterPadding = false,
    this.searchMatches = const [],
    this.composingText = '',
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    this.onGridSizeChanged,
    this.onCaretRectChanged,
  });

  final TerminalEngine engine;
  final TerminalColorScheme scheme;
  final double fontSize;
  final int repaintVersion;
  final bool hasFocus;
  final Listenable? repaintListenable;
  final int? fixedCols;
  final bool semanticHighlight;
  final bool showLineNumbers;
  final bool showTimestamps;
  final bool timestampMillis;
  final bool gutterPadding;
  final bool wideGutterPadding;
  final List<TerminalSearchMatch> searchMatches;
  final String composingText;
  final EdgeInsets padding;
  final void Function(int cols, int rows, int cellW, int cellH)?
  onGridSizeChanged;
  final void Function(Rect caretLocalRect)? onCaretRectChanged;

  @override
  RenderTerminalBox createRenderObject(BuildContext context) {
    return RenderTerminalBox(
      engine: engine,
      scheme: scheme,
      fontSize: fontSize,
      repaintVersion: repaintVersion,
      hasFocus: hasFocus,
      repaintListenable: repaintListenable,
      fixedCols: fixedCols,
      semanticHighlight: semanticHighlight,
      showLineNumbers: showLineNumbers,
      showTimestamps: showTimestamps,
      timestampMillis: timestampMillis,
      gutterPadding: gutterPadding,
      wideGutterPadding: wideGutterPadding,
      searchMatches: searchMatches,
      composingText: composingText,
      padding: padding,
      onGridSizeChanged: onGridSizeChanged,
      onCaretRectChanged: onCaretRectChanged,
    );
  }

  @override
  void updateRenderObject(BuildContext context, RenderTerminalBox renderObject) {
    renderObject
      ..engine = engine
      ..scheme = scheme
      ..fontSize = fontSize
      ..repaintVersion = repaintVersion
      ..hasFocus = hasFocus
      ..repaintListenable = repaintListenable
      ..fixedCols = fixedCols
      ..semanticHighlight = semanticHighlight
      ..showLineNumbers = showLineNumbers
      ..showTimestamps = showTimestamps
      ..timestampMillis = timestampMillis
      ..gutterPadding = gutterPadding
      ..wideGutterPadding = wideGutterPadding
      ..searchMatches = searchMatches
      ..composingText = composingText
      ..padding = padding
      ..onGridSizeChanged = onGridSizeChanged
      ..onCaretRectChanged = onCaretRectChanged;
  }
}

class RenderTerminalBox extends RenderBox {
  RenderTerminalBox({
    required this._engine,
    required this._scheme,
    required this._fontSize,
    required this._repaintVersion,
    required this._hasFocus,
    this._repaintListenable,
    this._fixedCols,
    this._semanticHighlight = true,
    this._showLineNumbers = true,
    this._showTimestamps = true,
    this._timestampMillis = false,
    this._gutterPadding = true,
    this._wideGutterPadding = false,
    this._searchMatches = const [],
    this._composingText = '',
    this._padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    this.onGridSizeChanged,
    this.onCaretRectChanged,
  }) {
    _measureCellMetrics();
  }

  TerminalEngine _engine;
  TerminalColorScheme _scheme;
  double _fontSize;
  int _repaintVersion;
  bool _hasFocus;
  Listenable? _repaintListenable;
  int? _fixedCols;
  bool _semanticHighlight;
  bool _showLineNumbers;
  bool _showTimestamps;
  bool _timestampMillis;
  bool _gutterPadding;
  bool _wideGutterPadding;
  List<TerminalSearchMatch> _searchMatches;
  String _composingText;
  EdgeInsets _padding;

  void Function(int cols, int rows, int cellW, int cellH)? onGridSizeChanged;
  void Function(Rect caretLocalRect)? onCaretRectChanged;

  double _cellWidth = 8.0;
  double _cellHeight = 16.0;
  int _lastCols = 0;
  int _lastRows = 0;
  int _lastLineNumDigits = 4;
  Rect? _lastReportedCaretRect;
  final Paint _bgPaint = Paint()..isAntiAlias = false;
  final Paint _rectPaint = Paint()..isAntiAlias = false;
  final Paint _selPaint = Paint()..isAntiAlias = false;

  static const Duration _semanticsThrottle = Duration(milliseconds: 300);
  Timer? _semanticsTimer;
  DateTime? _lastSemanticsUpdate;

  static const int _maxRowCache = 512;
  final LinkedHashMap<String, _CachedRowRender> _rowCache = LinkedHashMap();
  final _semanticsRows = <int, SemanticsNode>{};
  final SessionGutterParagraphCache _gutterCache =
      SessionGutterParagraphCache();

  double get cellWidth => _cellWidth;
  double get cellHeight => _cellHeight;
  EdgeInsets get padding => _padding;

  double get _gutterFontSize => _fontSize;

  SessionGutterMetrics get _gutterMetrics => SessionGutterMetrics.forTerminal(
    config: SessionGutterConfig(
      padding: _gutterPadding,
      widePadding: _wideGutterPadding,
      lineNumbers: _showLineNumbers,
      timestamps: _showTimestamps,
      timestampMillis: _timestampMillis,
    ),
    cellWidth: _cellWidth,
    totalRows: _engine.scrollbar.total,
  );

  int get _lineNumDigits => _gutterMetrics.lineNumberDigits;

  /// 左侧边距栏总宽度（未开启行号与时间戳时为 0）。
  double get gutterWidth => _gutterMetrics.totalWidth;

  /// 终端字符网格左起偏移（含左边距栏与画布左内边距）。
  double get contentLeft => gutterWidth + _padding.left;

  set engine(TerminalEngine value) {
    if (identical(_engine, value)) return;
    _engine = value;
    _clearCache();
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  set scheme(TerminalColorScheme value) {
    if (_scheme.id == value.id) return;
    _scheme = value;
    _clearCache();
    markNeedsPaint();
  }

  set fontSize(double value) {
    if (_fontSize == value) return;
    _fontSize = value;
    _measureCellMetrics();
    _clearCache();
    markNeedsLayout();
  }

  set repaintVersion(int value) {
    if (_repaintVersion == value) return;
    _repaintVersion = value;
    _onContentRepaint();
  }

  set repaintListenable(Listenable? value) {
    if (identical(_repaintListenable, value)) return;
    if (attached) {
      _repaintListenable?.removeListener(_onContentRepaint);
    }
    _repaintListenable = value;
    if (attached) {
      _repaintListenable?.addListener(_onContentRepaint);
    }
  }

  void _onContentRepaint() {
    _scheduleSemanticsUpdate();
    if (_showLineNumbers && _lineNumDigits != _lastLineNumDigits) {
      _lastLineNumDigits = _lineNumDigits;
      markNeedsLayout();
      return;
    }
    markNeedsPaint();
  }

  /// 对无障碍语义树更新施加 300ms 尾沿节流：画面渲染零延迟，滚屏停止后自动补刷最终语义快照。
  void _scheduleSemanticsUpdate() {
    if (!attached) return;
    final now = DateTime.now();
    final last = _lastSemanticsUpdate;
    if (last == null || now.difference(last) >= _semanticsThrottle) {
      _semanticsTimer?.cancel();
      _semanticsTimer = null;
      _lastSemanticsUpdate = now;
      markNeedsSemanticsUpdate();
      return;
    }
    _semanticsTimer ??= Timer(_semanticsThrottle, () {
      _semanticsTimer = null;
      if (!attached) return;
      _lastSemanticsUpdate = DateTime.now();
      markNeedsSemanticsUpdate();
    });
  }

  set hasFocus(bool value) {
    if (_hasFocus == value) return;
    _hasFocus = value;
    markNeedsPaint();
  }

  set fixedCols(int? value) {
    if (_fixedCols == value) return;
    _fixedCols = value;
    markNeedsLayout();
  }

  set semanticHighlight(bool value) {
    if (_semanticHighlight == value) return;
    _semanticHighlight = value;
    _clearCache();
    markNeedsPaint();
  }

  set showLineNumbers(bool value) {
    if (_showLineNumbers == value) return;
    _showLineNumbers = value;
    markNeedsLayout();
  }

  set showTimestamps(bool value) {
    if (_showTimestamps == value) return;
    _showTimestamps = value;
    markNeedsLayout();
  }

  set timestampMillis(bool value) {
    if (_timestampMillis == value) return;
    _timestampMillis = value;
    markNeedsLayout();
  }

  set gutterPadding(bool value) {
    if (_gutterPadding == value) return;
    _gutterPadding = value;
    markNeedsLayout();
  }

  set wideGutterPadding(bool value) {
    if (_wideGutterPadding == value) return;
    _wideGutterPadding = value;
    markNeedsLayout();
  }

  set searchMatches(List<TerminalSearchMatch> value) {
    if (identical(_searchMatches, value)) return;
    _searchMatches = value;
    markNeedsPaint();
  }

  set composingText(String value) {
    if (_composingText == value) return;
    _composingText = value;
    markNeedsPaint();
  }

  set padding(EdgeInsets value) {
    if (_padding == value) return;
    _padding = value;
    markNeedsLayout();
  }

  /// 将局部像素坐标转换为视口单元格坐标。
  TerminalCellPos hitTestCell(Offset localOffset) {
    final col = ((localOffset.dx - contentLeft) / _cellWidth)
        .floor()
        .clamp(0, (_engine.cols - 1).clamp(0, 511));
    final row = ((localOffset.dy - _padding.top) / _cellHeight)
        .floor()
        .clamp(0, (_engine.rows - 1).clamp(0, 255));
    return TerminalCellPos(col, row);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    PaintingBinding.instance.systemFonts.addListener(_onSystemFontsChanged);
    _repaintListenable?.addListener(_onContentRepaint);
  }

  @override
  void detach() {
    _semanticsTimer?.cancel();
    _semanticsTimer = null;
    _repaintListenable?.removeListener(_onContentRepaint);
    PaintingBinding.instance.systemFonts.removeListener(_onSystemFontsChanged);
    super.detach();
  }

  void _onSystemFontsChanged() {
    _measureCellMetrics();
    _clearCache();
    markNeedsLayout();
  }

  void _measureCellMetrics() {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        fontFamily: kTerminalFontFamily,
        fontSize: _fontSize,
        height: 1.25,
      ),
    )..pushStyle(
        ui.TextStyle(
          fontFamily: kTerminalFontFamily,
          fontFamilyFallback: const [
            'Consolas',
            'Menlo',
            'Courier New',
            'Microsoft YaHei',
          ],
          fontSize: _fontSize,
          height: 1.25,
        ),
      )
      ..addText('MMMMMMMMMM');
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));
    _cellWidth = paragraph.maxIntrinsicWidth / 10.0;
    _cellHeight = paragraph.height.ceilToDouble();
    paragraph.dispose();
  }

  void _clearCache() {
    for (final item in _rowCache.values) {
      item.dispose();
    }
    _rowCache.clear();
    _gutterCache.clear();
  }

  @override
  void dispose() {
    _clearCache();
    super.dispose();
  }

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void performLayout() {
    size = constraints.biggest;
    final gw = gutterWidth;
    final availW = (size.width - gw - _padding.horizontal).clamp(32.0, 16384.0);
    final availH = (size.height - _padding.vertical).clamp(16.0, 16384.0);
    final cols = _fixedCols ?? (availW / _cellWidth).floor().clamp(8, 512);
    final rows = (availH / _cellHeight).floor().clamp(2, 256);

    final cw = _cellWidth.round().clamp(1, 256);
    final ch = _cellHeight.round().clamp(1, 256);
    if (!_engine.disposed) {
      _engine.updateMouseGeometry(
        screenWidth: size.width.round(),
        screenHeight: size.height.round(),
        cellWidth: cw,
        cellHeight: ch,
        paddingTop: _padding.top.round(),
        paddingBottom: _padding.bottom.round(),
        paddingLeft: (gw + _padding.left).round(),
        paddingRight: _padding.right.round(),
      );
    }

    if (cols != _lastCols || rows != _lastRows) {
      _lastCols = cols;
      _lastRows = rows;
      final cb = onGridSizeChanged;
      if (cb != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          cb(cols, rows, cw, ch);
        });
      }
    }
    markNeedsSemanticsUpdate();
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..isSemanticBoundary = true
      ..explicitChildNodes = true
      ..textDirection = ui.TextDirection.ltr
      ..label = '终端';
  }

  @override
  void assembleSemanticsNode(
    SemanticsNode node,
    SemanticsConfiguration config,
    Iterable<SemanticsNode> children,
  ) {
    final rows = <SemanticsNode>[];
    if (!_engine.disposed) {
      final viewport = Offset.zero & size;
      final left = contentLeft;
      final cols = math.max(0, ((size.width - left) / _cellWidth).ceil());
      if (cols > 0) {
        final snapshots = _engine.rowsData;
        for (var index = 0; index < snapshots.length; index++) {
          final top = _padding.top + index * _cellHeight;
          if (top >= size.height) break;
          final snapshot = snapshots[index];
          if (snapshot == null) continue;
          final text = _visibleRowText(snapshot, cols);
          if (text.trim().isEmpty) continue;
          final child = _semanticsRows.putIfAbsent(index, SemanticsNode.new);
          child.rect = Rect.fromLTWH(
            left,
            top,
            math.min(cols, snapshot.cells.length) * _cellWidth,
            _cellHeight,
          ).intersect(viewport);
          child.updateWith(
            config: SemanticsConfiguration()
              ..textDirection = ui.TextDirection.ltr
              ..sortKey = OrdinalSortKey(index.toDouble())
              ..label = text,
          );
          rows.add(child);
        }
      }
    }
    node.updateWith(
      config: config,
      childrenInInversePaintOrder: rows.reversed.toList(),
    );
  }

  static String _visibleRowText(TerminalRowSnapshot row, int cols) {
    final text = StringBuffer();
    for (var col = 0; col < math.min(cols, row.cells.length); col++) {
      final cell = row.cells[col];
      if (cell.wide >= 2) continue;
      if (cell.isInvisible || cell.text.isEmpty) {
        text.write(cell.wide == 1 ? '  ' : ' ');
      } else {
        text.write(cell.text);
      }
    }
    return text.toString().trimRight();
  }

  @override
  void clearSemantics() {
    super.clearSemantics();
    _semanticsRows.clear();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final dynamicColors = _engine.colors;
    final fallbackTokens = _scheme.isDark
        ? FluentDesignTokens.fallbackDark
        : FluentDesignTokens.fallbackLight;
    final defaultBg = dynamicColors != null
        ? Color(0xFF000000 | dynamicColors.backgroundRgb)
        : (_scheme.background ?? fallbackTokens.bgPanel);
    final defaultFg = dynamicColors != null
        ? Color(0xFF000000 | dynamicColors.foregroundRgb)
        : (_scheme.foreground ?? fallbackTokens.textPrimary);
    final cursorColor = dynamicColors?.cursorRgb != null
        ? Color(0xFF000000 | dynamicColors!.cursorRgb!)
        : defaultFg;
    final selectionColor = _scheme.selection ?? fallbackTokens.accentSubtle;
    final colorsVersion = dynamicColors?.version ?? 0;

    canvas.save();
    canvas.clipRect(offset & size);
    _bgPaint.color = defaultBg;
    canvas.drawRect(offset & size, _bgPaint);

    final gw = gutterWidth;
    final originX = offset.dx + gw + _padding.left;
    final originY = offset.dy + _padding.top;
    final rows = _engine.rowsData;

    if (gw > 0) {
      _paintLeftGutter(canvas, offset, gw, originY, rows, defaultBg, defaultFg);
    }

    final rectPaint = _rectPaint;
    final selPaint = _selPaint..color = selectionColor;
    final rowKeyPrefix =
        '${_scheme.revisionKey}:$colorsVersion:${_semanticHighlight ? 1 : 0}:$_fontSize:';

    for (var y = 0; y < rows.length; y++) {
      final row = rows[y];
      if (row == null) continue;
      final rowTop = originY + y * _cellHeight;
      if (rowTop > offset.dy + size.height) break;

      final key = '$rowKeyPrefix${row.cacheKey}';
      var cached = _rowCache.remove(key);
      if (cached != null) {
        _rowCache[key] = cached;
      } else {
        cached = _buildRowRender(row, defaultBg, defaultFg, dynamicColors);
        _rowCache[key] = cached;
        if (_rowCache.length > _maxRowCache) {
          final oldestKey = _rowCache.keys.first;
          _rowCache.remove(oldestKey)?.dispose();
        }
      }

      for (final bg in cached.bgRuns) {
        rectPaint.color = bg.color;
        canvas.drawRect(
          Rect.fromLTWH(
            originX + bg.startCol * _cellWidth,
            rowTop,
            bg.spanCols * _cellWidth + 0.5,
            _cellHeight,
          ),
          rectPaint,
        );
      }

      // 选区背景须绘制在文字之前，避免 Winc 等不透明选区色遮盖选中文字。
      if (row.hasSelection) {
        final c0 = row.selectionStartCol!.clamp(0, _engine.cols - 1);
        final c1 = row.selectionEndCol!.clamp(0, _engine.cols - 1);
        if (c1 >= c0) {
          canvas.drawRect(
            Rect.fromLTWH(
              originX + c0 * _cellWidth,
              rowTop,
              (c1 - c0 + 1) * _cellWidth,
              _cellHeight,
            ),
            selPaint,
          );
        }
      }

      for (final seg in cached.textSegments) {
        canvas.drawParagraph(
          seg.paragraph,
          Offset(originX + seg.col * _cellWidth, rowTop),
        );
      }

      for (final deco in cached.decorations) {
        _paintDecoration(canvas, originX, rowTop, deco);
      }
    }

    // 查找匹配高亮
    if (_searchMatches.isNotEmpty) {
      _paintSearchMatches(canvas, originX, originY);
    }

    // 光标与 Windows IME 预编辑预览
    final cursor = _engine.cursor;
    Rect? caretLocalRect;
    if (cursor.inViewport) {
      final cx = originX + cursor.x * _cellWidth;
      final cy = originY + cursor.y * _cellHeight;
      caretLocalRect = Rect.fromLTWH(
        gw + _padding.left + cursor.x * _cellWidth,
        _padding.top + cursor.y * _cellHeight,
        _cellWidth,
        _cellHeight,
      );

      if (cursor.visible) {
        _paintCursor(canvas, cx, cy, cursorColor, cursor.style);
      }

      if (_composingText.isNotEmpty) {
        _paintComposingPreview(canvas, cx, cy, defaultFg, defaultBg);
      }
    }

    canvas.restore();

    if (caretLocalRect != null && caretLocalRect != _lastReportedCaretRect) {
      _lastReportedCaretRect = caretLocalRect;
      final cb = onCaretRectChanged;
      if (cb != null) {
        final rect = caretLocalRect;
        WidgetsBinding.instance.addPostFrameCallback((_) => cb(rect));
      }
    }
  }

  static bool _rowHasVisibleContent(TerminalRowSnapshot row) {
    for (final c in row.cells) {
      final t = c.text;
      if (t.isEmpty) continue;
      if (t.length == 1) {
        final code = t.codeUnitAt(0);
        if (code != 0x20 && code != 0x09 && code != 0x00) return true;
      } else if (t.trim().isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  void _paintLeftGutter(
    Canvas canvas,
    Offset offset,
    double gw,
    double originY,
    List<TerminalRowSnapshot?> rows,
    Color defaultBg,
    Color defaultFg,
  ) {
    // 仅渲染到最后一行有内容或光标所在行，避免空白尾部行堆积假时间戳
    final cursor = _engine.cursor;
    var lastActiveRow = cursor.inViewport ? cursor.y : -1;
    for (var y = rows.length - 1; y > lastActiveRow; y--) {
      final row = rows[y];
      if (row == null) continue;
      if (_rowHasVisibleContent(row)) {
        lastActiveRow = y;
        break;
      }
    }
    if (lastActiveRow < 0) return;

    final sbOffset = _engine.scrollbar.offset;
    final metrics = _gutterMetrics;
    final pad = metrics.pad;
    final tsW = metrics.timestampWidth;
    final numW = metrics.lineNumberWidth;
    final tsColor =
        _scheme.gutterTimestamp ?? defaultFg.withValues(alpha: 0.48);
    final numColor =
        _scheme.gutterLineNumber ?? defaultFg.withValues(alpha: 0.48);
    final gutterFontSize = _gutterFontSize;

    for (var y = 0; y <= lastActiveRow && y < rows.length; y++) {
      final row = rows[y];
      if (row == null) continue;
      final rowTop = originY + y * _cellHeight;
      if (rowTop > offset.dy + size.height) break;

      var x = offset.dx + pad;
      if (_showTimestamps) {
        final ts = row.timestamp;
        if (ts != null) {
          _drawGutterLabel(
            canvas,
            formatSessionTimestamp(ts, millis: _timestampMillis),
            x: x,
            y: rowTop,
            width: tsW,
            color: tsColor,
            fontSize: gutterFontSize,
            align: ui.TextAlign.left,
          );
        }
        x += tsW + pad;
      }
      if (_showLineNumbers) {
        _drawGutterLabel(
          canvas,
          '${sbOffset + y + 1}',
          x: x,
          y: rowTop,
          width: numW,
          color: numColor,
          fontSize: gutterFontSize,
          align: ui.TextAlign.right,
        );
      }
    }
  }

  void _drawGutterLabel(
    Canvas canvas,
    String text, {
    required double x,
    required double y,
    required double width,
    required Color color,
    required double fontSize,
    required ui.TextAlign align,
  }) {
    final para = _gutterCache.obtain(
      text: text,
      fontFamily: kTerminalFontFamily,
      fontSize: fontSize,
      width: width,
      color: color,
      align: align,
    );
    final dy = y + (_cellHeight - para.height) * 0.5;
    canvas.drawParagraph(para, Offset(x, dy));
  }

  void _paintDecoration(
    Canvas canvas,
    double originX,
    double rowTop,
    _DecorationRun deco,
  ) {
    final x0 = originX + deco.startCol * _cellWidth;
    final x1 = x0 + deco.spanCols * _cellWidth;
    final paint = Paint()
      ..color = deco.color
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    switch (deco.kind) {
      case _DecorationKind.strikethrough:
        final dy = rowTop + _cellHeight * 0.52;
        canvas.drawLine(Offset(x0, dy), Offset(x1, dy), paint);
      case _DecorationKind.overline:
        final dy = rowTop + 1.0;
        canvas.drawLine(Offset(x0, dy), Offset(x1, dy), paint);
      case _DecorationKind.underline:
        final dy = rowTop + _cellHeight - 2.0;
        final style = deco.underlineStyle;
        if (style == 2) {
          canvas.drawLine(Offset(x0, dy - 1.5), Offset(x1, dy - 1.5), paint);
          canvas.drawLine(Offset(x0, dy + 0.5), Offset(x1, dy + 0.5), paint);
        } else if (style == 3) {
          final path = Path();
          const waveLen = 4.0;
          const amp = 1.3;
          path.moveTo(x0, dy);
          var x = x0;
          var up = true;
          while (x < x1) {
            final next = math.min(x + waveLen / 2, x1);
            final mid = (x + next) * 0.5;
            path.quadraticBezierTo(mid, up ? dy - amp : dy + amp, next, dy);
            x = next;
            up = !up;
          }
          canvas.drawPath(path, paint);
        } else if (style == 4) {
          for (var x = x0; x < x1; x += 3.0) {
            canvas.drawLine(
              Offset(x, dy),
              Offset(math.min(x + 1.2, x1), dy),
              paint,
            );
          }
        } else if (style == 5) {
          for (var x = x0; x < x1; x += 6.0) {
            canvas.drawLine(
              Offset(x, dy),
              Offset(math.min(x + 3.5, x1), dy),
              paint,
            );
          }
        } else {
          canvas.drawLine(Offset(x0, dy), Offset(x1, dy), paint);
        }
    }
  }

  void _paintSearchMatches(Canvas canvas, double originX, double originY) {
    final fallbackWarning = _scheme.isDark
        ? FluentDesignTokens.fallbackDark.statusWarning
        : FluentDesignTokens.fallbackLight.statusWarning;
    final normalColor = (_scheme.warning ?? fallbackWarning).withValues(
      alpha: 0.30,
    );
    final activeColor = (_scheme.warning ?? fallbackWarning).withValues(
      alpha: 0.68,
    );
    final paint = Paint();
    for (final m in _searchMatches) {
      paint.color = m.isActive ? activeColor : normalColor;
      canvas.drawRect(
        Rect.fromLTWH(
          originX + m.startCol * _cellWidth,
          originY + m.row * _cellHeight,
          (m.endCol - m.startCol + 1) * _cellWidth,
          _cellHeight,
        ),
        paint,
      );
    }
  }

  void _paintCursor(
    Canvas canvas,
    double cx,
    double cy,
    Color cursorColor,
    TerminalCursorStyle style,
  ) {
    if (!_hasFocus) {
      canvas.drawRect(
        Rect.fromLTWH(cx + 0.5, cy + 0.5, _cellWidth - 1, _cellHeight - 1),
        Paint()
          ..color = cursorColor.withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
      return;
    }

    final paint = Paint()..color = cursorColor.withValues(alpha: 0.82);
    switch (style) {
      case TerminalCursorStyle.bar:
        canvas.drawRect(Rect.fromLTWH(cx, cy, 2.0, _cellHeight), paint);
      case TerminalCursorStyle.underline:
        canvas.drawRect(
          Rect.fromLTWH(cx, cy + _cellHeight - 2.0, _cellWidth, 2.0),
          paint,
        );
      case TerminalCursorStyle.blockHollow:
        canvas.drawRect(
          Rect.fromLTWH(cx + 0.5, cy + 0.5, _cellWidth - 1, _cellHeight - 1),
          Paint()
            ..color = cursorColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      case TerminalCursorStyle.block:
        canvas.drawRect(Rect.fromLTWH(cx, cy, _cellWidth, _cellHeight), paint);
    }
  }

  void _paintComposingPreview(
    Canvas canvas,
    double cx,
    double cy,
    Color defaultFg,
    Color defaultBg,
  ) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        fontFamily: kTerminalFontFamily,
        fontSize: _fontSize,
        height: 1.25,
      ),
    )..pushStyle(
        ui.TextStyle(
          fontFamily: kTerminalFontFamily,
          fontFamilyFallback: const [],
          fontSize: _fontSize,
          height: 1.25,
          color: defaultFg,
          decoration: TextDecoration.underline,
          decorationColor: _scheme.tx,
        ),
      )
      ..addText(_composingText);
    final para = builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));
    canvas.drawRect(
      Rect.fromLTWH(cx, cy, para.maxIntrinsicWidth + 4, _cellHeight),
      Paint()
        ..color = Color.alphaBlend(_scheme.tx.withValues(alpha: 0.16), defaultBg),
    );
    canvas.drawParagraph(para, Offset(cx + 1, cy));
    para.dispose();
  }

  _CachedRowRender _buildRowRender(
    TerminalRowSnapshot row,
    Color defaultBg,
    Color defaultFg,
    TerminalColorsSnapshot? dynamicColors,
  ) {
    final cells = row.cells;
    final bgRuns = <_BgRun>[];
    final decorations = <_DecorationRun>[];
    final textSegments = <_TextSegment>[];
    final semanticCols = _semanticHighlight
        ? _computeSemanticColumns(cells)
        : null;

    Color? activeBg;
    var bgStart = 0;
    for (var col = 0; col < cells.length; col++) {
      final cell = cells[col];
      final resolved = _resolveCellColors(
        cell,
        defaultBg,
        defaultFg,
        dynamicColors,
        semantic: semanticCols?[col],
      );
      final cellBg = resolved.bg;
      final isCustomBg = cellBg != defaultBg;
      if (isCustomBg) {
        if (activeBg != cellBg) {
          if (activeBg != null) {
            bgRuns.add(_BgRun(bgStart, col - bgStart, activeBg));
          }
          activeBg = cellBg;
          bgStart = col;
        }
      } else if (activeBg != null) {
        bgRuns.add(_BgRun(bgStart, col - bgStart, activeBg));
        activeBg = null;
      }

      final span = cell.wide == 1 ? 2 : 1;
      if (cell.hasUnderline && cell.wide != 2) {
        final ulColor = cell.underlineColor.isNone
            ? resolved.fg
            : _resolveColor(cell.underlineColor, resolved.fg, dynamicColors);
        decorations.add(
          _DecorationRun(
            startCol: col,
            spanCols: span,
            color: ulColor,
            kind: _DecorationKind.underline,
            underlineStyle: cell.underlineStyle,
          ),
        );
      }
      if (cell.isStrikethrough && cell.wide != 2) {
        decorations.add(
          _DecorationRun(
            startCol: col,
            spanCols: span,
            color: resolved.fg,
            kind: _DecorationKind.strikethrough,
          ),
        );
      }
      if (cell.isOverline && cell.wide != 2) {
        decorations.add(
          _DecorationRun(
            startCol: col,
            spanCols: span,
            color: resolved.fg,
            kind: _DecorationKind.overline,
          ),
        );
      }
    }
    if (activeBg != null) {
      bgRuns.add(_BgRun(bgStart, cells.length - bgStart, activeBg));
    }

    if (!row.hasWideOrComplex) {
      final para = _buildAsciiParagraph(
        cells,
        0,
        cells.length,
        defaultBg,
        defaultFg,
        dynamicColors,
        semanticCols,
      );
      if (para != null) {
        textSegments.add(_TextSegment(0, para));
      }
    } else {
      var col = 0;
      while (col < cells.length) {
        final cell = cells[col];
        if (cell.wide == 2 ||
            cell.wide == 3 ||
            cell.text.isEmpty ||
            cell.isInvisible) {
          col++;
          continue;
        }
        if (cell.wide == 0 &&
            cell.text.length == 1 &&
            cell.text.codeUnitAt(0) <= 0x7F) {
          final start = col;
          while (col < cells.length) {
            final next = cells[col];
            if (next.wide != 0 ||
                next.text.length != 1 ||
                next.text.codeUnitAt(0) > 0x7F ||
                next.isInvisible) {
              break;
            }
            col++;
          }
          final para = _buildAsciiParagraph(
            cells,
            start,
            col,
            defaultBg,
            defaultFg,
            dynamicColors,
            semanticCols,
          );
          if (para != null) {
            textSegments.add(_TextSegment(start, para));
          }
        } else {
          if (cell.text.trim().isNotEmpty) {
            final sem = semanticCols?[col];
            final resolved = _resolveCellColors(
              cell,
              defaultBg,
              defaultFg,
              dynamicColors,
              semantic: sem,
            );
            final builder = ui.ParagraphBuilder(
              ui.ParagraphStyle(
                fontFamily: kTerminalFontFamily,
                fontSize: _fontSize,
                height: 1.25,
              ),
            )..pushStyle(
                ui.TextStyle(
                  fontFamily: kTerminalFontFamily,
                  fontFamilyFallback: AppTypography.terminalFontFallback,
                  fontSize: _fontSize,
                  height: 1.25,
                  color: resolved.fg,
                  // 严格维持 w400，避免 DirectWrite 伪粗体微幅增宽破坏 2:1 栅格对齐；
                  // ANSI Bold 通过亮色调色板 ansi[8..15] 表达视觉强调。
                  fontWeight: FontWeight.w400,
                  fontStyle: cell.isItalic ? FontStyle.italic : FontStyle.normal,
                ),
              )
              ..addText(cell.text);
            final para = builder.build()
              ..layout(const ui.ParagraphConstraints(width: double.infinity));
            textSegments.add(_TextSegment(col, para));
          }
          col++;
        }
      }
    }

    return _CachedRowRender(
      bgRuns: bgRuns,
      textSegments: textSegments,
      decorations: decorations,
    );
  }

  /// 为当前行无显式 ANSI 颜色的单元格计算语义关键词高亮（与调试模式配色一致）。
  List<({Color color, bool bold})?>? _computeSemanticColumns(
    List<TerminalCell> cells,
  ) {
    final sb = StringBuffer();
    final charToCol = <int>[];
    for (var c = 0; c < cells.length; c++) {
      final text = cells[c].text;
      if (text.isEmpty) continue;
      sb.write(text);
      for (var k = 0; k < text.length; k++) {
        charToCol.add(c);
      }
    }
    final line = sb.toString().replaceFirst(RegExp(r'\s+$'), '');
    if (line.isEmpty) return null;

    final matches = matchTerminalSemanticHighlights(line, _scheme);
    if (matches.isEmpty) return null;

    final colStyles = List<({Color color, bool bold})?>.filled(
      cells.length,
      null,
    );
    var applied = false;
    for (final m in matches) {
      final endIdx = math.min(m.end, charToCol.length);
      for (var i = m.start; i < endIdx; i++) {
        final col = charToCol[i];
        final cell = cells[col];
        // 仅对设备未指定 ANSI 颜色的纯文本单元格着色，绝不覆盖对端 SGR 配色
        if (cell.fg.isNone && cell.bg.isNone && !cell.isInverse) {
          colStyles[col] = (color: m.color, bold: m.bold);
          applied = true;
        }
      }
    }
    return applied ? colStyles : null;
  }

  ui.Paragraph? _buildAsciiParagraph(
    List<TerminalCell> cells,
    int start,
    int end,
    Color defaultBg,
    Color defaultFg,
    TerminalColorsSnapshot? dynamicColors,
    List<({Color color, bool bold})?>? semanticCols,
  ) {
    var lastVisible = end - 1;
    while (lastVisible >= start && cells[lastVisible].text == ' ') {
      lastVisible--;
    }
    if (lastVisible < start) return null;

    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        fontFamily: kTerminalFontFamily,
        fontSize: _fontSize,
        height: 1.25,
      ),
    );

    var i = start;
    while (i <= lastVisible) {
      final first = cells[i];
      final firstSem = semanticCols?[i];
      final resolved = _resolveCellColors(
        first,
        defaultBg,
        defaultFg,
        dynamicColors,
        semantic: firstSem,
      );
      final bold = first.isBold || (firstSem?.bold ?? false);
      final italic = first.isItalic;
      final invisible = first.isInvisible;

      final runBuf = StringBuffer();
      while (i <= lastVisible) {
        final cur = cells[i];
        final curSem = semanticCols?[i];
        final curResolved = _resolveCellColors(
          cur,
          defaultBg,
          defaultFg,
          dynamicColors,
          semantic: curSem,
        );
        final curBold = cur.isBold || (curSem?.bold ?? false);
        if (curResolved.fg != resolved.fg ||
            curBold != bold ||
            cur.isItalic != italic ||
            cur.isInvisible != invisible) {
          break;
        }
        runBuf.write(invisible ? ' ' : cur.text);
        i++;
      }

      builder.pushStyle(
        ui.TextStyle(
          fontFamily: kTerminalFontFamily,
          fontFamilyFallback: AppTypography.terminalFontFallback,
          fontSize: _fontSize,
          height: 1.25,
          color: resolved.fg,
          fontWeight: FontWeight.w400,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        ),
      );
      builder.addText(runBuf.toString());
      builder.pop();
    }

    final para = builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));
    return para;
  }

  ({Color fg, Color bg}) _resolveCellColors(
    TerminalCell cell,
    Color defaultBg,
    Color defaultFg,
    TerminalColorsSnapshot? dynamicColors, {
    ({Color color, bool bold})? semantic,
  }) {
    var fg = (semantic != null && cell.fg.isNone && !cell.isInverse)
        ? semantic.color
        : _resolveColor(
            cell.fg,
            defaultFg,
            dynamicColors,
            brightBold: cell.isBold,
          );
    var bg = _resolveColor(cell.bg, defaultBg, dynamicColors);
    if (cell.isInverse) {
      final tmp = fg;
      fg = bg;
      bg = tmp;
    }
    if (cell.isFaint) {
      fg = fg.withValues(alpha: 0.55);
    }
    return (fg: fg, bg: bg);
  }

  Color _resolveColor(
    TerminalColor color,
    Color fallback,
    TerminalColorsSnapshot? dynamicColors, {
    bool brightBold = false,
  }) {
    if (color.isNone) return fallback;
    if (color.tag == 2) {
      return Color(0xFF000000 | color.value);
    }
    var idx = color.value;
    if (brightBold && idx >= 0 && idx < 8) {
      idx += 8;
    }
    if (dynamicColors != null && idx >= 0 && idx < 256) {
      return Color(0xFF000000 | dynamicColors.paletteRgb[idx]);
    }
    if (idx >= 0 && idx < 16 && idx < _scheme.ansi.length) {
      return _scheme.ansi[idx];
    }
    if (idx >= 16 && idx <= 231) {
      final n = idx - 16;
      final r = n ~/ 36;
      final g = (n % 36) ~/ 6;
      final b = n % 6;
      int level(int v) => v == 0 ? 0 : 55 + v * 40;
      return Color.fromARGB(255, level(r), level(g), level(b));
    }
    if (idx >= 232 && idx <= 255) {
      final gray = 8 + (idx - 232) * 10;
      return Color.fromARGB(255, gray, gray, gray);
    }
    return fallback;
  }
}
