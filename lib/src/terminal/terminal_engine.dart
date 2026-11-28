import 'dart:typed_data';

import 'ghostty_key_mapper.dart';

/// 终端引擎不可用异常（如原生动态库缺失、ABI 版本不匹配或句柄初始化失败）。
class TerminalUnavailableException implements Exception {
  const TerminalUnavailableException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() =>
      cause == null ? message : '$message（底层原因：$cause）';
}

/// 终端光标形状（纯 Dart 领域枚举，不暴露底层 C ABI）。
enum TerminalCursorStyle { bar, block, underline, blockHollow }

/// 单帧渲染脏区域级别。
enum TerminalDirtyKind { none, partial, full }

/// 终端内容格式化导出类型。
enum TerminalExportFormat { plain, vt, html }

/// 终端上报的鼠标光标形状。
enum TerminalMouseCursor {
  defaultCursor,
  contextMenu,
  help,
  pointer,
  progress,
  wait,
  cell,
  crosshair,
  text,
  verticalText,
  alias,
  copy,
  move,
  noDrop,
  notAllowed,
  grab,
  grabbing,
  allScroll,
  colResize,
  rowResize,
  nResize,
  eResize,
  sResize,
  wResize,
  neResize,
  nwResize,
  seResize,
  swResize,
  ewResize,
  nsResize,
  neswResize,
  nwseResize,
  zoomIn,
  zoomOut,
}

/// 终端鼠标事件动作类型。
enum TerminalMouseAction { press, release, motion }

/// 终端全回滚搜索执行状态。
enum TerminalSearchStatus { running, complete }

/// 选区拖拽超出视口边界时的自动滚动方向。
enum TerminalSelectionAutoscroll { none, up, down }

/// 终端鼠标按键类型。
enum TerminalMouseButton {
  left,
  right,
  middle,
  wheelUp,
  wheelDown,
  back,
  forward,
}

/// 终端单元格样式位掩码常量（与 libghostty-vt 位定义对齐，不引入 FFI 依赖）。
abstract final class TerminalStyleFlags {
  static const int bold = 1 << 0;
  static const int italic = 1 << 1;
  static const int faint = 1 << 2;
  static const int blink = 1 << 3;
  static const int inverse = 1 << 4;
  static const int invisible = 1 << 5;
  static const int strikethrough = 1 << 6;
  static const int overline = 1 << 7;
  static const int underlineShift = 8;
  static const int underlineMask = 0x7 << underlineShift;
}

/// 终端单元格位置（视口坐标，0 起始）。
class TerminalCellPos {
  const TerminalCellPos(this.col, this.row);

  final int col;
  final int row;

  @override
  bool operator ==(Object other) =>
      other is TerminalCellPos && other.col == col && other.row == row;

  @override
  int get hashCode => Object.hash(col, row);
}

/// 终端视口内的一处查找匹配区间。
class TerminalSearchMatch {
  const TerminalSearchMatch({
    required this.row,
    required this.startCol,
    required this.endCol,
    this.isActive = false,
  });

  final int row;
  final int startCol;
  final int endCol; // inclusive
  final bool isActive;
}

/// 全回滚搜索状态快照。
class TerminalSearchSnapshot {
  const TerminalSearchSnapshot({
    required this.query,
    required this.totalMatches,
    required this.selectedIndex,
    required this.viewportMatches,
    required this.complete,
  });

  static const empty = TerminalSearchSnapshot(
    query: '',
    totalMatches: 0,
    selectedIndex: -1,
    viewportMatches: [],
    complete: true,
  );

  final String query;
  final int totalMatches;

  /// 当前选中匹配的全局索引（0 = 最新匹配；-1 表示无选中）。
  final int selectedIndex;

  /// 当前可见视口内的匹配高亮区间。
  final List<TerminalSearchMatch> viewportMatches;

  final bool complete;
}

/// 终端单元格颜色编码：
/// - `tag == 0`: 默认色
/// - `tag == 1`: 256 色调色板索引（`value` 为 0..255）
/// - `tag == 2`: 24-bit RGB（`value` 为 `0x00RRGGBB`）
class TerminalColor {
  const TerminalColor.none() : tag = 0, value = 0;
  const TerminalColor.palette(this.value) : tag = 1;
  const TerminalColor.rgb(int r, int g, int b)
    : tag = 2,
      value = ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF);

  final int tag;
  final int value;

  bool get isNone => tag == 0;

  @override
  bool operator ==(Object other) =>
      other is TerminalColor && other.tag == tag && other.value == value;

  @override
  int get hashCode => Object.hash(tag, value);
}

/// 渲染态实时配色快照（含对端 OSC 4/10/11/12 动态覆盖后的有效颜色）。
class TerminalColorsSnapshot {
  const TerminalColorsSnapshot({
    required this.backgroundRgb,
    required this.foregroundRgb,
    required this.cursorRgb,
    required this.paletteRgb,
    required this.version,
  });

  /// 24-bit RGB (`0x00RRGGBB`)。
  final int backgroundRgb;
  final int foregroundRgb;
  final int? cursorRgb;
  final Int32List paletteRgb;
  final int version;
}

/// 单元格渲染快照。
class TerminalCell {
  const TerminalCell({
    required this.text,
    required this.wide,
    required this.fg,
    required this.bg,
    required this.flags,
    this.underlineColor = const TerminalColor.none(),
  });

  static const empty = TerminalCell(
    text: ' ',
    wide: 0,
    fg: TerminalColor.none(),
    bg: TerminalColor.none(),
    flags: 0,
  );

  /// 单元格文本（空单元格为空格，宽字符尾占位为空字符串）。
  final String text;

  /// 0 = 窄字符(1列), 1 = 宽字符主格(2列), 2 = 宽字符尾占位, 3 = 软换行头占位。
  final int wide;

  final TerminalColor fg;
  final TerminalColor bg;
  final TerminalColor underlineColor;

  /// `TerminalStyleFlags` 位掩码。
  final int flags;

  bool get isBold => (flags & TerminalStyleFlags.bold) != 0;
  bool get isItalic => (flags & TerminalStyleFlags.italic) != 0;
  bool get isFaint => (flags & TerminalStyleFlags.faint) != 0;
  bool get isInverse => (flags & TerminalStyleFlags.inverse) != 0;
  bool get isInvisible => (flags & TerminalStyleFlags.invisible) != 0;
  bool get isStrikethrough => (flags & TerminalStyleFlags.strikethrough) != 0;
  bool get isOverline => (flags & TerminalStyleFlags.overline) != 0;

  /// 下划线样式值（0=none, 1=single, 2=double, 3=curly, 4=dotted, 5=dashed）。
  int get underlineStyle =>
      (flags & TerminalStyleFlags.underlineMask) >>
      TerminalStyleFlags.underlineShift;

  bool get hasUnderline => underlineStyle != 0;
}

/// 单行渲染快照，带 128-bit 行身份 ID（用于行级缓存）。
class TerminalRowSnapshot {
  TerminalRowSnapshot({
    required this.id0,
    required this.id1,
    required this.cells,
    required this.hasWideOrComplex,
    required this.version,
    this.timestamp,
    this.selectionStartCol,
    this.selectionEndCol,
  });

  final int id0;
  final int id1;
  final List<TerminalCell> cells;
  final bool hasWideOrComplex;
  final int version;
  final DateTime? timestamp;
  int? selectionStartCol;
  int? selectionEndCol;

  bool get hasSelection => selectionStartCol != null && selectionEndCol != null;

  String get cacheKey => '$id0:$id1:$version';
}

/// 光标渲染状态。
class TerminalCursorSnapshot {
  const TerminalCursorSnapshot({
    required this.visible,
    required this.inViewport,
    required this.x,
    required this.y,
    required this.style,
    required this.blinking,
  });

  static const hidden = TerminalCursorSnapshot(
    visible: false,
    inViewport: false,
    x: 0,
    y: 0,
    style: TerminalCursorStyle.block,
    blinking: false,
  );

  final bool visible;
  final bool inViewport;
  final int x;
  final int y;
  final TerminalCursorStyle style;
  final bool blinking;
}

/// 滚动条状态。
class TerminalScrollbarSnapshot {
  const TerminalScrollbarSnapshot({
    required this.total,
    required this.offset,
    required this.len,
  });

  static const empty = TerminalScrollbarSnapshot(total: 0, offset: 0, len: 0);

  final int total;
  final int offset;
  final int len;

  int get maxOffset => total > len ? total - len : 0;
  bool get isAtBottom => offset >= maxOffset;
  int get linesBelow => maxOffset - offset;
}

/// 单帧同步统计。
class TerminalSyncMetrics {
  const TerminalSyncMetrics({
    required this.dirtyKind,
    required this.dirtyRows,
    required this.syncMicroseconds,
  });

  final TerminalDirtyKind dirtyKind;
  final int dirtyRows;
  final int syncMicroseconds;
}

/// 终端引擎抽象 seam：生产侧由 `GhosttyTerminalEngine`（FFI adapter）实现，
/// 测试侧由内存 `FakeTerminalEngine` 实现，彻底解耦上层控制器与视图。
abstract class TerminalEngine {
  bool get disposed;
  int get cols;
  int get rows;
  List<TerminalRowSnapshot?> get rowsData;
  TerminalCursorSnapshot get cursor;
  TerminalScrollbarSnapshot get scrollbar;
  TerminalColorsSnapshot? get colors;
  bool get renderHeld;
  int get bellCount;
  String get title;
  bool get hasSelection;
  bool get isBracketedPasteMode;
  bool get isMouseTracking;
  TerminalMouseCursor get mouseShape;
  String get searchQuery;

  void writeBytes(List<int> bytes, {bool implicitCrOnLf = false});
  void writeString(String text, {bool implicitCrOnLf = false});
  List<Uint8List> takePendingPtyWrites();
  void clearPendingPtyWrites();

  void resize(int cols, int rows, {int cellWidthPx = 0, int cellHeightPx = 0});
  void setScrollbackMaxBytes(int maxBytes);
  void syncDefaultColors({
    required int foregroundRgb,
    required int backgroundRgb,
    int? cursorRgb,
    required List<int> ansi16Rgb,
  });
  TerminalSyncMetrics syncRenderState();

  void scrollDelta(int lines);
  void scrollToTop();
  void scrollToBottom();
  void scrollToRow(int rowOffset);

  void clearScreen();
  void reset();

  Uint8List encodeKeyEvent(MappedGhosttyKeyEvent mapped);
  bool isPasteSafe(String text);
  Uint8List encodePaste(String text, {required bool bracketed});
  Uint8List encodeMouseEvent({
    required TerminalMouseAction action,
    TerminalMouseButton? button,
    required int mods,
    required double x,
    required double y,
    required bool anyButtonPressed,
  });
  void updateMouseGeometry({
    required int screenWidth,
    required int screenHeight,
    required int cellWidth,
    required int cellHeight,
    int paddingTop = 0,
    int paddingBottom = 0,
    int paddingLeft = 0,
    int paddingRight = 0,
  });

  bool handleSelectionPress({
    required int col,
    required int row,
    required double x,
    required double y,
    required int timeNs,
  });
  bool handleSelectionDrag({
    required int col,
    required int row,
    required double x,
    required double y,
    required bool rectangle,
    required int cellWidth,
    required int paddingLeft,
    required int screenHeight,
  });
  void handleSelectionRelease({int? col, int? row});
  bool handleSelectionAutoscrollTick({
    required int col,
    required int row,
    required double x,
    required double y,
    required bool rectangle,
    required int cellWidth,
    required int paddingLeft,
    required int screenHeight,
  });
  TerminalSelectionAutoscroll get selectionAutoscroll;
  bool selectAll();
  void clearSelection();
  String formatSelectionPlain();
  String formatTerminal(
    TerminalExportFormat format, {
    bool unwrap = true,
    bool trim = true,
  });

  void setSearchQuery(String query);
  TerminalSearchStatus stepSearch({int maxTicks = 16});
  void runSearchToCompletion();
  TerminalSearchSnapshot readSearchSnapshot();
  bool selectNextMatch();
  bool selectPrevMatch();
  List<TerminalSearchMatch> searchViewport(String query);

  void dispose();
}

/// 终端引擎工厂签名，用于 `TerminalSessionController` 依赖注入（默认 `GhosttyTerminalEngine.new`）。
typedef TerminalEngineFactory =
    TerminalEngine Function({
      required int cols,
      required int rows,
      void Function(bool held)? onRenderHoldChanged,
      void Function()? onBell,
      void Function(String title)? onTitleChanged,
    });
