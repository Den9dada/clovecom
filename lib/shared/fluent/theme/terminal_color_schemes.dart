import 'package:flutter/widgets.dart';

import 'winc_themes.dart';

/// 会话终端配色方案值对象（由 Winc 主题的 `ansi[16]` 与核心令牌派生）。
///
/// 涵盖终端背景、前景、16 色 ANSI 调色板、边栏（时间戳/行号/方向标记）、
/// 工具栏、选区高亮、滚动条及终端文本语义着色。
class TerminalColorScheme {
  const TerminalColorScheme({
    required this.id,
    String? revisionKey,
    required this.name,
    required this.isDark,
    required this.rx,
    required this.tx,
    required this.ansi,
    required this.palette,
    this.background,
    this.foreground,
    this.gutterTimestamp,
    this.gutterLineNumber,
    this.notice,
    this.warning,
    this.info,
    this.debug,
    this.number,
    this.banner,
    this.toolbarBackground,
    this.toolbarForeground,
    this.selection,
    this.scrollbarTrack,
    this.scrollbarThumb,
  }) : revisionKey = revisionKey ?? id;

  /// 通过 16 色 ANSI 调色板构造完整终端配色。
  factory TerminalColorScheme.fromAnsi({
    required String id,
    String? revisionKey,
    required String name,
    required bool isDark,
    required Color background,
    required Color foreground,
    required Color selection,
    required List<Color> ansi,
    Color? toolbarBackground,
    Color? scrollbarTrack,
    Color? scrollbarThumb,
  }) {
    assert(ansi.length == 16);
    final rx = isDark ? ansi[10] : ansi[2];
    final tx = isDark ? ansi[13] : ansi[5];
    final notice = isDark ? ansi[9] : ansi[1];
    final warning = isDark ? ansi[11] : ansi[3];
    final debug = isDark ? ansi[14] : ansi[6];
    final gutterTimestamp = ansi[8];
    final gutterLineNumber = isDark ? ansi[14] : ansi[6];
    final banner = isDark ? ansi[15] : ansi[0];
    return TerminalColorScheme(
      id: id,
      revisionKey: revisionKey,
      name: name,
      isDark: isDark,
      background: background,
      foreground: foreground,
      rx: rx,
      tx: tx,
      ansi: ansi,
      gutterTimestamp: gutterTimestamp,
      gutterLineNumber: gutterLineNumber,
      notice: notice,
      warning: warning,
      info: rx,
      debug: debug,
      number: tx,
      banner: banner,
      toolbarBackground: toolbarBackground,
      toolbarForeground: foreground.withValues(alpha: 0.78),
      selection: selection,
      scrollbarTrack: scrollbarTrack,
      scrollbarThumb:
          scrollbarThumb ?? gutterTimestamp.withValues(alpha: isDark ? 0.6 : 0.55),
      palette: [
        rx,
        tx,
        debug,
        warning,
        isDark ? ansi[12] : ansi[4],
        notice,
        foreground,
      ],
    );
  }

  final String id;

  /// 区分同名自定义主题覆盖/热重载后的唯一修订键（与 `WincThemeDefinition.cacheKey` 对齐）。
  final String revisionKey;
  final String name;
  final bool isDark;

  /// 终端数据区背景色；为 null 时跟随应用当前表面色。
  final Color? background;

  /// 默认前景色；为 null 时跟随 RX 配色或应用默认文字色。
  final Color? foreground;

  /// 接收数据（RX）标记及 HEX 颜色。
  final Color rx;

  /// 发送数据（TX）标记及文本颜色。
  final Color tx;

  /// 标准 16 色 ANSI 调色板（0..7 普通色，8..15 高亮色）。
  final List<Color> ansi;

  /// 左侧边栏时间戳颜色。
  final Color? gutterTimestamp;

  /// 左侧边栏行号颜色。
  final Color? gutterLineNumber;

  /// 会话提示/错误行及 `[E/...]` 错误标签颜色。
  final Color? notice;

  /// `[W/...]` 警告标签颜色。
  final Color? warning;

  /// `[I/...]` 信息标签颜色。
  final Color? info;

  /// `[D/...]` 调试标签颜色。
  final Color? debug;

  /// 数字与十六进制字面量颜色。
  final Color? number;

  /// 标题横幅（如 `--- ... ---`、`=== ... ===`）颜色。
  final Color? banner;

  /// 会话工具栏背景色。
  final Color? toolbarBackground;

  /// 会话工具栏文字与图标色。
  final Color? toolbarForeground;

  /// 文本选区高亮色。
  final Color? selection;

  /// 历史滚动条轨道色。
  final Color? scrollbarTrack;

  /// 历史滚动条滑块色。
  final Color? scrollbarThumb;

  /// 用于单向“切换接收/发送配色”循环的候选颜色列表。
  final List<Color> palette;
}

/// 默认终端配色方案（由 Winc 默认浅色主题派生）。
final TerminalColorScheme defaultTerminalColorScheme =
    defaultWincTheme(dark: false).toTerminalColorScheme();

/// 旧版 version 1 主题配置迁移用的已退役深色方案 ID 集合。
const Set<String> _kLegacyDarkSchemeIds = {
  'dracula',
  'one-half-dark',
  'solarized-dark',
  'nord',
  'gruvbox-dark',
  'tokyo-night',
  'catppuccin-mocha',
  'monokai-soda',
  'github-dark',
  'ayu-dark',
  'cobalt2',
  'tomorrow-night',
  'everforest-dark',
  'rose-pine',
  'snazzy',
};

/// 判断旧版 version 1 主题配置中的 `scheme` ID 是否属于深色方案。
bool isLegacyDarkSchemeId(String id) => _kLegacyDarkSchemeIds.contains(id);
