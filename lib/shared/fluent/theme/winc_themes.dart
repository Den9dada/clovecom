import 'package:flutter/widgets.dart';

import 'terminal_color_schemes.dart';

/// 默认浅色 Winc 主题 ID（Winc 晴昼）。
const String defaultWincLightThemeId = 'winc-day';

/// 默认深色 Winc 主题 ID（Winc 夜航）。
const String defaultWincDarkThemeId = 'winc-night';

/// Winc 主题系列分类。
enum WincThemeSeries {
  winc('Winc 系列'),
  classic('经典系列'),
  veil('幕（高对比）'),
  custom('自定义');

  const WincThemeSeries(this.label);

  final String label;
}

/// 对应 Winc `Tokens` 的 17 项核心输入令牌。
@immutable
class WincThemeTokens {
  const WincThemeTokens({
    required this.dark,
    required this.tintedTab,
    required this.frame,
    required this.card,
    required this.popup,
    required this.text,
    required this.textMuted,
    required this.textDim,
    required this.accent,
    required this.accentFill,
    required this.selection,
    required this.gutterNormal,
    required this.gutterCurrent,
    required this.error,
    required this.warning,
    required this.gitModified,
    required this.gitAdded,
    required this.gitDeleted,
    required this.gitConflict,
    required this.syntax,
    required this.ansi,
  });

  final bool dark;
  final bool tintedTab;
  final Color frame;
  final Color card;
  final Color popup;
  final Color text;
  final Color textMuted;
  final Color textDim;
  final Color accent;
  final Color accentFill;
  final Color selection;
  final Color gutterNormal;
  final Color gutterCurrent;
  final Color error;
  final Color warning;
  final Color gitModified;
  final Color gitAdded;
  final Color gitDeleted;
  final Color gitConflict;

  /// 语法高亮 10 槽位：
  /// `[0]` text, `[1]` keyword, `[2]` type/builtin, `[3]` string,
  /// `[4]` number, `[5]` comment, `[6]` function, `[7]` decorator,
  /// `[8]` property, `[9]` interpolation/operator。
  final List<Color> syntax;

  /// 终端 16 色 ANSI 调色板（0..7 标准色，8..15 高亮色）。
  final List<Color> ansi;

  WincThemeTokens copyWith({
    bool? dark,
    bool? tintedTab,
    Color? frame,
    Color? card,
    Color? popup,
    Color? text,
    Color? textMuted,
    Color? textDim,
    Color? accent,
    Color? accentFill,
    Color? selection,
    Color? gutterNormal,
    Color? gutterCurrent,
    Color? error,
    Color? warning,
    Color? gitModified,
    Color? gitAdded,
    Color? gitDeleted,
    Color? gitConflict,
    List<Color>? syntax,
    List<Color>? ansi,
  }) => WincThemeTokens(
    dark: dark ?? this.dark,
    tintedTab: tintedTab ?? this.tintedTab,
    frame: frame ?? this.frame,
    card: card ?? this.card,
    popup: popup ?? this.popup,
    text: text ?? this.text,
    textMuted: textMuted ?? this.textMuted,
    textDim: textDim ?? this.textDim,
    accent: accent ?? this.accent,
    accentFill: accentFill ?? this.accentFill,
    selection: selection ?? this.selection,
    gutterNormal: gutterNormal ?? this.gutterNormal,
    gutterCurrent: gutterCurrent ?? this.gutterCurrent,
    error: error ?? this.error,
    warning: warning ?? this.warning,
    gitModified: gitModified ?? this.gitModified,
    gitAdded: gitAdded ?? this.gitAdded,
    gitDeleted: gitDeleted ?? this.gitDeleted,
    gitConflict: gitConflict ?? this.gitConflict,
    syntax: syntax ?? this.syntax,
    ansi: ansi ?? this.ansi,
  );
}

/// 对应 Winc 内置特例覆写（如 `sky` 的 `adjust_light`、`ember` 的 `adjust_ember`）。
@immutable
class WincThemeAdjustments {
  const WincThemeAdjustments({
    this.currentLine,
    this.searchMatch,
    this.searchCurrent,
    this.matchBrace,
    this.occurrence,
  });

  final Color? currentLine;
  final Color? searchMatch;
  final Color? searchCurrent;
  final Color? matchBrace;
  final Color? occurrence;
}

/// 对应 Winc `Palette::build` 派生的完整运行时调色板。
@immutable
class WincThemePalette {
  const WincThemePalette({
    required this.dark,
    required this.frameBg,
    required this.sidebarBg,
    required this.editorBg,
    required this.popupBg,
    required this.tabFill,
    required this.tabEdge,
    required this.groupBg,
    required this.border,
    required this.popupBorder,
    required this.shadow,
    required this.scrim,
    required this.scrimStrong,
    required this.hover,
    required this.currentFile,
    required this.selected,
    required this.selectedInactive,
    required this.selectedUnfocused,
    required this.currentLine,
    required this.caret,
    required this.selection,
    required this.selectionInactive,
    required this.indentGuide,
    required this.indentGuideActive,
    required this.searchMatch,
    required this.searchCurrent,
    required this.matchBrace,
    required this.occurrence,
    required this.scrollbar,
    required this.scrollbarActive,
  });

  final bool dark;
  final Color frameBg;
  final Color sidebarBg;
  final Color editorBg;
  final Color popupBg;
  final Color tabFill;
  final Color tabEdge;
  final Color groupBg;
  final Color border;
  final Color popupBorder;
  final Color shadow;
  final Color scrim;
  final Color scrimStrong;
  final Color hover;
  final Color currentFile;
  final Color selected;
  final Color selectedInactive;
  final Color selectedUnfocused;
  final Color currentLine;
  final Color caret;
  final Color selection;
  final Color selectionInactive;
  final Color indentGuide;
  final Color indentGuideActive;
  final Color searchMatch;
  final Color searchCurrent;
  final Color matchBrace;
  final Color occurrence;
  final Color scrollbar;
  final Color scrollbarActive;

  /// 按 Winc `Palette::build` 公式从 `WincThemeTokens` 派生调色板。
  factory WincThemePalette.build(
    WincThemeTokens t, {
    WincThemeAdjustments? adjustments,
  }) {
    final dark = t.dark;
    final ink = dark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
    Color mix(Color fg, Color bg, double ratio) => Color.lerp(bg, fg, ratio)!;

    final tabFill = t.tintedTab
        ? mix(t.accentFill, t.card, dark ? 0.24 : 0.10)
        : mix(ink, t.card, dark ? 0.085 : 0.04);
    final tabEdge = t.tintedTab
        ? mix(t.accentFill, t.card, dark ? 0.60 : 0.45)
        : mix(ink, t.card, dark ? 0.14 : 0.11);

    return WincThemePalette(
      dark: dark,
      frameBg: t.frame,
      sidebarBg: t.card,
      editorBg: t.card,
      popupBg: t.popup,
      tabFill: tabFill,
      tabEdge: tabEdge,
      groupBg: mix(ink, t.card, dark ? 0.035 : 0.03),
      border: mix(ink, t.card, dark ? 0.07 : 0.09),
      popupBorder: ink.withValues(alpha: dark ? 0.09 : 0.08),
      shadow: const Color(0xFF000000).withValues(alpha: dark ? 0.50 : 0.14),
      scrim: const Color(0xFF000000).withValues(alpha: dark ? 0.40 : 0.08),
      scrimStrong: const Color(0xFF000000).withValues(alpha: dark ? 0.50 : 0.30),
      hover: ink.withValues(alpha: dark ? 0.05 : 0.045),
      currentFile: ink.withValues(alpha: dark ? 0.08 : 0.07),
      selected: mix(t.accentFill, t.card, dark ? 0.32 : 0.16),
      selectedInactive: mix(ink, t.card, dark ? 0.12 : 0.07),
      selectedUnfocused: mix(t.accentFill, t.card, dark ? 0.16 : 0.08),
      currentLine:
          adjustments?.currentLine ?? ink.withValues(alpha: dark ? 0.03 : 0.025),
      caret: dark ? mix(const Color(0xFFFFFFFF), t.text, 0.4) : const Color(0xFF000000),
      selection: t.selection,
      selectionInactive: mix(
        t.selection,
        mix(ink, t.card, dark ? 0.12 : 0.08),
        0.3,
      ),
      indentGuide: ink.withValues(alpha: dark ? 0.07 : 0.08),
      indentGuideActive: ink.withValues(alpha: dark ? 0.20 : 0.24),
      searchMatch:
          adjustments?.searchMatch ??
          t.gitAdded.withValues(alpha: dark ? 0.34 : 0.24),
      searchCurrent:
          adjustments?.searchCurrent ??
          t.gitAdded.withValues(alpha: dark ? 0.62 : 0.46),
      matchBrace:
          adjustments?.matchBrace ?? ink.withValues(alpha: dark ? 0.12 : 0.10),
      occurrence:
          adjustments?.occurrence ??
          t.accent.withValues(alpha: dark ? 0.14 : 0.10),
      scrollbar: ink.withValues(alpha: dark ? 0.16 : 0.18),
      scrollbarActive: ink.withValues(alpha: dark ? 0.32 : 0.36),
    );
  }
}

/// 单套 Winc 主题定义（内置 16 套与用户自定义 JSON 主题共用同一模型）。
@immutable
class WincThemeDefinition {
  const WincThemeDefinition({
    required this.id,
    required this.name,
    required this.series,
    required this.tokens,
    this.isCustom = false,
    this.baseId,
    this.adjustments,
    this.revision = 0,
  });

  final String id;
  final String name;
  final WincThemeSeries series;
  final WincThemeTokens tokens;
  final bool isCustom;
  final String? baseId;
  final WincThemeAdjustments? adjustments;

  /// 用于区分热重载/覆盖后的自定义主题缓存键。
  final int revision;

  bool get isDark => tokens.dark;

  String get cacheKey => 'winc:$id:${isCustom ? 'custom:$revision' : 'builtin'}';

  WincThemePalette buildPalette() =>
      WincThemePalette.build(tokens, adjustments: adjustments);

  /// 转换为终端与串口日志使用的 `TerminalColorScheme`。
  TerminalColorScheme toTerminalColorScheme() {
    final palette = buildPalette();
    return TerminalColorScheme.fromAnsi(
      id: id,
      revisionKey: cacheKey,
      name: name,
      isDark: tokens.dark,
      background: tokens.card,
      foreground: tokens.text,
      selection: tokens.selection,
      ansi: tokens.ansi,
      toolbarBackground: Color.lerp(tokens.frame, tokens.card, 0.45),
      scrollbarTrack: tokens.frame,
      scrollbarThumb: palette.scrollbar,
    );
  }

  /// 序列化为标准 Winc 自定义主题 JSON（可直接被 Winc 与 CloveCOM 互相加载）。
  Map<String, Object?> toWincJson({String? overrideName, String? overrideBase}) {
    String hex(Color color) {
      final r = (color.r * 255).round().clamp(0, 255);
      final g = (color.g * 255).round().clamp(0, 255);
      final b = (color.b * 255).round().clamp(0, 255);
      return '#'
          '${r.toRadixString(16).padLeft(2, '0')}'
          '${g.toRadixString(16).padLeft(2, '0')}'
          '${b.toRadixString(16).padLeft(2, '0')}'
          .toUpperCase();
    }

    return {
      'name': overrideName ?? name,
      'base': overrideBase ?? baseId ?? (isCustom ? defaultWincTheme(dark: isDark).id : id),
      'dark': tokens.dark,
      'tintedTab': tokens.tintedTab,
      'colors': {
        'frame': hex(tokens.frame),
        'card': hex(tokens.card),
        'popup': hex(tokens.popup),
        'text': hex(tokens.text),
        'textMuted': hex(tokens.textMuted),
        'textDim': hex(tokens.textDim),
        'accent': hex(tokens.accent),
        'accentFill': hex(tokens.accentFill),
        'selection': hex(tokens.selection),
        'error': hex(tokens.error),
        'warning': hex(tokens.warning),
        'gutter': {
          'normal': hex(tokens.gutterNormal),
          'current': hex(tokens.gutterCurrent),
        },
        'git': {
          'modified': hex(tokens.gitModified),
          'added': hex(tokens.gitAdded),
          'deleted': hex(tokens.gitDeleted),
          'conflict': hex(tokens.gitConflict),
        },
        'syntax': {
          'text': hex(tokens.syntax[0]),
          'keyword': hex(tokens.syntax[1]),
          'type': hex(tokens.syntax[2]),
          'string': hex(tokens.syntax[3]),
          'number': hex(tokens.syntax[4]),
          'comment': hex(tokens.syntax[5]),
          'function': hex(tokens.syntax[6]),
          'decorator': hex(tokens.syntax[7]),
          'property': hex(tokens.syntax[8]),
          'interpolation': hex(tokens.syntax[9]),
        },
        'ansi': {
          'black': hex(tokens.ansi[0]),
          'red': hex(tokens.ansi[1]),
          'green': hex(tokens.ansi[2]),
          'yellow': hex(tokens.ansi[3]),
          'blue': hex(tokens.ansi[4]),
          'magenta': hex(tokens.ansi[5]),
          'cyan': hex(tokens.ansi[6]),
          'white': hex(tokens.ansi[7]),
          'brightBlack': hex(tokens.ansi[8]),
          'brightRed': hex(tokens.ansi[9]),
          'brightGreen': hex(tokens.ansi[10]),
          'brightYellow': hex(tokens.ansi[11]),
          'brightBlue': hex(tokens.ansi[12]),
          'brightMagenta': hex(tokens.ansi[13]),
          'brightCyan': hex(tokens.ansi[14]),
          'brightWhite': hex(tokens.ansi[15]),
        },
      },
    };
  }
}

/// Winc 全部 16 套内置明暗主题（8 套浅色 + 8 套深色），色值与 DEEIX-AI/winc 源码逐一对齐。
const List<WincThemeDefinition> builtInWincThemes = [
  // ===========================================================================
  // 浅色主题（8 套）
  // ===========================================================================
  WincThemeDefinition(
    id: 'winc-day',
    name: 'Winc 晴昼',
    series: WincThemeSeries.winc,
    tokens: WincThemeTokens(
      dark: false,
      tintedTab: true,
      frame: Color(0xFFE9EBEF),
      card: Color(0xFFFBFBFC),
      popup: Color(0xFFFFFFFF),
      text: Color(0xFF24272E),
      textMuted: Color(0xFF5C6370),
      textDim: Color(0xFF9AA0AB),
      accent: Color(0xFF2B66D2),
      accentFill: Color(0xFF2B66D2),
      selection: Color(0xFFC9DCFA),
      gutterNormal: Color(0xFFA4AAB5),
      gutterCurrent: Color(0xFF5A606B),
      error: Color(0xFFC2373A),
      warning: Color(0xFF9A6200),
      gitModified: Color(0xFF2B66D2),
      gitAdded: Color(0xFF16805F),
      gitDeleted: Color(0xFFC4432F),
      gitConflict: Color(0xFFA43F98),
      syntax: [
        Color(0xFF24272E),
        Color(0xFFA43E3A),
        Color(0xFF156686),
        Color(0xFF1D691A),
        Color(0xFF58309D),
        Color(0xFF6B717D),
        Color(0xFF0A59CA),
        Color(0xFF574504),
        Color(0xFF7E2166),
        Color(0xFF0A59CA),
      ],
      ansi: [
        Color(0xFF24272E),
        Color(0xFFC23B3B),
        Color(0xFF2E7D32),
        Color(0xFF8A6400),
        Color(0xFF2563C9),
        Color(0xFF8E3FB0),
        Color(0xFF0F7480),
        Color(0xFF6B7280),
        Color(0xFF575E6A),
        Color(0xFFD14B4B),
        Color(0xFF3C8F3F),
        Color(0xFF9E7400),
        Color(0xFF3577E0),
        Color(0xFFA052C4),
        Color(0xFF1A8794),
        Color(0xFFB4B9C2),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'winc-paper',
    name: 'Winc 宣纸',
    series: WincThemeSeries.winc,
    tokens: WincThemeTokens(
      dark: false,
      tintedTab: true,
      frame: Color(0xFFEAE6DE),
      card: Color(0xFFF7F4EE),
      popup: Color(0xFFFCFAF6),
      text: Color(0xFF2A2824),
      textMuted: Color(0xFF5F5A52),
      textDim: Color(0xFF9C968C),
      accent: Color(0xFF2A62C8),
      accentFill: Color(0xFF2A62C8),
      selection: Color(0xFFD6E0EE),
      gutterNormal: Color(0xFFA9A398),
      gutterCurrent: Color(0xFF5F5A52),
      error: Color(0xFFBB3434),
      warning: Color(0xFF935C00),
      gitModified: Color(0xFF2A62C8),
      gitAdded: Color(0xFF157A5A),
      gitDeleted: Color(0xFFBC402C),
      gitConflict: Color(0xFF9D3B92),
      syntax: [
        Color(0xFF2A2824),
        Color(0xFF9C3934),
        Color(0xFF12607E),
        Color(0xFF1B6318),
        Color(0xFF542D96),
        Color(0xFF6A665E),
        Color(0xFF0954C0),
        Color(0xFF524000),
        Color(0xFF781E5F),
        Color(0xFF0954C0),
      ],
      ansi: [
        Color(0xFF2A2824),
        Color(0xFFBA3737),
        Color(0xFF2C772F),
        Color(0xFF846000),
        Color(0xFF245EC0),
        Color(0xFF8A3CA9),
        Color(0xFF0E6E7A),
        Color(0xFF67625A),
        Color(0xFF55504A),
        Color(0xFFC94646),
        Color(0xFF388839),
        Color(0xFF966E00),
        Color(0xFF3370D6),
        Color(0xFF9A4FBC),
        Color(0xFF18818D),
        Color(0xFFB3ADA2),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'sky',
    name: '晴空',
    series: WincThemeSeries.classic,
    adjustments: WincThemeAdjustments(
      currentLine: Color(0xFFF5F8FE),
      occurrence: Color(0xFFEDEBFC),
    ),
    tokens: WincThemeTokens(
      dark: false,
      tintedTab: true,
      frame: Color(0xFFEBECF0),
      card: Color(0xFFFFFFFF),
      popup: Color(0xFFFFFFFF),
      text: Color(0xFF1E1F22),
      textMuted: Color(0xFF6C707E),
      textDim: Color(0xFFA8ADBD),
      accent: Color(0xFF3574F0),
      accentFill: Color(0xFF3574F0),
      selection: Color(0xFFA6D2FF),
      gutterNormal: Color(0xFFAEB3C2),
      gutterCurrent: Color(0xFF767A8A),
      error: Color(0xFFE55765),
      warning: Color(0xFFC27D04),
      gitModified: Color(0xFF3A6FD8),
      gitAdded: Color(0xFF3E8F48),
      gitDeleted: Color(0xFF8C8F99),
      gitConflict: Color(0xFFD5441B),
      syntax: [
        Color(0xFF080808),
        Color(0xFF0033B3),
        Color(0xFF871094),
        Color(0xFF057414),
        Color(0xFF1750EB),
        Color(0xFF767676),
        Color(0xFF00627A),
        Color(0xFF736207),
        Color(0xFF871094),
        Color(0xFF0033B3),
      ],
      ansi: [
        Color(0xFF000000),
        Color(0xFFC7222D),
        Color(0xFF067D17),
        Color(0xFF9E7B0A),
        Color(0xFF1750EB),
        Color(0xFF871094),
        Color(0xFF00627A),
        Color(0xFF6C707E),
        Color(0xFF5E6066),
        Color(0xFFE55765),
        Color(0xFF3E8F48),
        Color(0xFFC27D04),
        Color(0xFF3574F0),
        Color(0xFFA33EB5),
        Color(0xFF0E8C9E),
        Color(0xFFA8ADBD),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'paper',
    name: '素纸',
    series: WincThemeSeries.classic,
    tokens: WincThemeTokens(
      dark: false,
      tintedTab: false,
      frame: Color(0xFFF0F0F0),
      card: Color(0xFFFFFFFF),
      popup: Color(0xFFFFFFFF),
      text: Color(0xFF3B3B3B),
      textMuted: Color(0xFF6E6E6E),
      textDim: Color(0xFFA0A0A0),
      accent: Color(0xFF005FB8),
      accentFill: Color(0xFF005FB8),
      selection: Color(0xFFADD6FF),
      gutterNormal: Color(0xFF6E7681),
      gutterCurrent: Color(0xFF171184),
      error: Color(0xFFC72E0F),
      warning: Color(0xFFBF8803),
      gitModified: Color(0xFF1F7ACC),
      gitAdded: Color(0xFF388A34),
      gitDeleted: Color(0xFFD1402E),
      gitConflict: Color(0xFFAD0707),
      syntax: [
        Color(0xFF1F1F1F),
        Color(0xFF0000FF),
        Color(0xFF1F6B82),
        Color(0xFFA31515),
        Color(0xFF06724A),
        Color(0xFF008000),
        Color(0xFF795E26),
        Color(0xFFA500CE),
        Color(0xFF001080),
        Color(0xFF005FB8),
      ],
      ansi: [
        Color(0xFF000000),
        Color(0xFFCD3131),
        Color(0xFF1A7F1A),
        Color(0xFF856A00),
        Color(0xFF0451A5),
        Color(0xFFBC05BC),
        Color(0xFF0598BC),
        Color(0xFF555555),
        Color(0xFF666666),
        Color(0xFFCD3131),
        Color(0xFF14A314),
        Color(0xFFB08600),
        Color(0xFF0451A5),
        Color(0xFFBC05BC),
        Color(0xFF0598BC),
        Color(0xFFA5A5A5),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'vermilion',
    name: '朱砂',
    series: WincThemeSeries.classic,
    tokens: WincThemeTokens(
      dark: false,
      tintedTab: false,
      frame: Color(0xFFEFF2F5),
      card: Color(0xFFFFFFFF),
      popup: Color(0xFFFFFFFF),
      text: Color(0xFF1F2328),
      textMuted: Color(0xFF656D76),
      textDim: Color(0xFF8C959F),
      accent: Color(0xFF0969DA),
      accentFill: Color(0xFF1F883D),
      selection: Color(0xFFB6DCFF),
      gutterNormal: Color(0xFF8C959F),
      gutterCurrent: Color(0xFF1F2328),
      error: Color(0xFFCF222E),
      warning: Color(0xFF9A6700),
      gitModified: Color(0xFF0969DA),
      gitAdded: Color(0xFF1A7F37),
      gitDeleted: Color(0xFFCF222E),
      gitConflict: Color(0xFFBC4C00),
      syntax: [
        Color(0xFF1F2328),
        Color(0xFFC11F2A),
        Color(0xFF953800),
        Color(0xFF0A3069),
        Color(0xFF0550AE),
        Color(0xFF6E7781),
        Color(0xFF7547C9),
        Color(0xFF116329),
        Color(0xFF0550AE),
        Color(0xFF0A3069),
      ],
      ansi: [
        Color(0xFF24292F),
        Color(0xFFCF222E),
        Color(0xFF116329),
        Color(0xFF4D2D00),
        Color(0xFF0969DA),
        Color(0xFF8250DF),
        Color(0xFF1B7C83),
        Color(0xFF6E7781),
        Color(0xFF57606A),
        Color(0xFFA40E26),
        Color(0xFF1A7F37),
        Color(0xFF633C01),
        Color(0xFF218BFF),
        Color(0xFFA475F9),
        Color(0xFF3192AA),
        Color(0xFF8C959F),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'mist',
    name: '晨雾',
    series: WincThemeSeries.classic,
    tokens: WincThemeTokens(
      dark: false,
      tintedTab: false,
      frame: Color(0xFFE8E8E9),
      card: Color(0xFFFAFAFA),
      popup: Color(0xFFFFFFFF),
      text: Color(0xFF383A42),
      textMuted: Color(0xFF696C77),
      textDim: Color(0xFFA0A1A7),
      accent: Color(0xFF4078F2),
      accentFill: Color(0xFF4078F2),
      selection: Color(0xFFE5E5E6),
      gutterNormal: Color(0xFF9D9D9F),
      gutterCurrent: Color(0xFF383A42),
      error: Color(0xFFE45649),
      warning: Color(0xFFC18401),
      gitModified: Color(0xFF4078F2),
      gitAdded: Color(0xFF50A14F),
      gitDeleted: Color(0xFFE45649),
      gitConflict: Color(0xFFC18401),
      syntax: [
        Color(0xFF383A42),
        Color(0xFFA325A1),
        Color(0xFF825800),
        Color(0xFF336C33),
        Color(0xFF9A4900),
        Color(0xFF737378),
        Color(0xFF2F5BBB),
        Color(0xFF016693),
        Color(0xFFA73D33),
        Color(0xFF2F5BBB),
      ],
      ansi: [
        Color(0xFF383A42),
        Color(0xFFE45649),
        Color(0xFF50A14F),
        Color(0xFFC18401),
        Color(0xFF4078F2),
        Color(0xFFA626A4),
        Color(0xFF0184BC),
        Color(0xFF696C77),
        Color(0xFF80838C),
        Color(0xFFCA1243),
        Color(0xFF3E953A),
        Color(0xFF986801),
        Color(0xFF2F5BBB),
        Color(0xFF8B2A8A),
        Color(0xFF016693),
        Color(0xFFC8C8CA),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'veil-snow',
    name: '雪幕',
    series: WincThemeSeries.veil,
    tokens: WincThemeTokens(
      dark: false,
      tintedTab: true,
      frame: Color(0xFFEDEFF2),
      card: Color(0xFFFCFCFD),
      popup: Color(0xFFFFFFFF),
      text: Color(0xFF14171C),
      textMuted: Color(0xFF4C5462),
      textDim: Color(0xFF717986),
      accent: Color(0xFF194DA8),
      accentFill: Color(0xFF194DA8),
      selection: Color(0xFFC4D8F7),
      gutterNormal: Color(0xFF737883),
      gutterCurrent: Color(0xFF2C323C),
      error: Color(0xFF831C16),
      warning: Color(0xFF5E3D00),
      gitModified: Color(0xFF194DA8),
      gitAdded: Color(0xFF0F5D3E),
      gitDeleted: Color(0xFF942D19),
      gitConflict: Color(0xFF84288F),
      syntax: [
        Color(0xFF14171C),
        Color(0xFF70310A),
        Color(0xFF064B4E),
        Color(0xFF164D2A),
        Color(0xFF602E76),
        Color(0xFF565E6B),
        Color(0xFF14408A),
        Color(0xFF574000),
        Color(0xFF792441),
        Color(0xFF14408A),
      ],
      ansi: [
        Color(0xFF14171C),
        Color(0xFF942D19),
        Color(0xFF164D2A),
        Color(0xFF574000),
        Color(0xFF14408A),
        Color(0xFF602E76),
        Color(0xFF064B4E),
        Color(0xFF565E6B),
        Color(0xFF4C5462),
        Color(0xFFB3261E),
        Color(0xFF1E6B3A),
        Color(0xFF7A5A00),
        Color(0xFF1A56B8),
        Color(0xFF7A3A96),
        Color(0xFF08676B),
        Color(0xFFB4B9C2),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'veil-linen',
    name: '纱幕',
    series: WincThemeSeries.veil,
    tokens: WincThemeTokens(
      dark: false,
      tintedTab: true,
      frame: Color(0xFFF0ECE4),
      card: Color(0xFFFDFBF7),
      popup: Color(0xFFFFFFFF),
      text: Color(0xFF1C1814),
      textMuted: Color(0xFF574E42),
      textDim: Color(0xFF7D7365),
      accent: Color(0xFF7C4307),
      accentFill: Color(0xFF7C4307),
      selection: Color(0xFFF0DDBF),
      gutterNormal: Color(0xFF80786B),
      gutterCurrent: Color(0xFF362F27),
      error: Color(0xFF801F16),
      warning: Color(0xFF5E3D00),
      gitModified: Color(0xFF225097),
      gitAdded: Color(0xFF305C26),
      gitDeleted: Color(0xFF90321C),
      gitConflict: Color(0xFF82317C),
      syntax: [
        Color(0xFF1C1814),
        Color(0xFF742D0B),
        Color(0xFF164B48),
        Color(0xFF334A13),
        Color(0xFF6A2D5C),
        Color(0xFF655C4F),
        Color(0xFF5C3E00),
        Color(0xFF1F437B),
        Color(0xFF7B2435),
        Color(0xFF5C3E00),
      ],
      ansi: [
        Color(0xFF1C1814),
        Color(0xFF90321C),
        Color(0xFF334A13),
        Color(0xFF5C3E00),
        Color(0xFF1F437B),
        Color(0xFF6A2D5C),
        Color(0xFF164B48),
        Color(0xFF655C4F),
        Color(0xFF574E42),
        Color(0xFFB02A1E),
        Color(0xFF4A6B1C),
        Color(0xFF7A5200),
        Color(0xFF2A5CA8),
        Color(0xFF8A3A78),
        Color(0xFF1F6A66),
        Color(0xFFBDB5A8),
      ],
    ),
  ),

  // ===========================================================================
  // 深色主题（8 套）
  // ===========================================================================
  WincThemeDefinition(
    id: 'winc-night',
    name: 'Winc 夜航',
    series: WincThemeSeries.winc,
    tokens: WincThemeTokens(
      dark: true,
      tintedTab: true,
      frame: Color(0xFF15171C),
      card: Color(0xFF1B1E24),
      popup: Color(0xFF23272E),
      text: Color(0xFFD4D8DF),
      textMuted: Color(0xFF959CA8),
      textDim: Color(0xFF656C78),
      accent: Color(0xFF78AEF2),
      accentFill: Color(0xFF3D6FC4),
      selection: Color(0xFF2C4468),
      gutterNormal: Color(0xFF4E5562),
      gutterCurrent: Color(0xFFA9B0BC),
      error: Color(0xFFF07F7F),
      warning: Color(0xFFE2BA6A),
      gitModified: Color(0xFF72A7EC),
      gitAdded: Color(0xFF5FBFA0),
      gitDeleted: Color(0xFFEB7F6C),
      gitConflict: Color(0xFFD898E0),
      syntax: [
        Color(0xFFD4D8DF),
        Color(0xFFD7915C),
        Color(0xFF6DDAD6),
        Color(0xFF75B18B),
        Color(0xFFC28EC4),
        Color(0xFF7F8796),
        Color(0xFF6FB7F0),
        Color(0xFFE4CF7A),
        Color(0xFFF9AEB9),
        Color(0xFF78AEF2),
      ],
      ansi: [
        Color(0xFF2A2E36),
        Color(0xFFEC7A7A),
        Color(0xFF8EC48A),
        Color(0xFFDDBB6E),
        Color(0xFF6FA6EE),
        Color(0xFFC890D0),
        Color(0xFF5FC6C2),
        Color(0xFFC9CED6),
        Color(0xFF6B7280),
        Color(0xFFF59A98),
        Color(0xFFA6D6A0),
        Color(0xFFEBCD88),
        Color(0xFF91BCF5),
        Color(0xFFDAAAE0),
        Color(0xFF80DAD6),
        Color(0xFFEEF0F4),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'winc-slate',
    name: 'Winc 远山',
    series: WincThemeSeries.winc,
    tokens: WincThemeTokens(
      dark: true,
      tintedTab: true,
      frame: Color(0xFF1E2127),
      card: Color(0xFF252930),
      popup: Color(0xFF2C3038),
      text: Color(0xFFCED3DB),
      textMuted: Color(0xFF99A0AC),
      textDim: Color(0xFF6C7380),
      accent: Color(0xFF7DB2F2),
      accentFill: Color(0xFF4472C2),
      selection: Color(0xFF35496B),
      gutterNormal: Color(0xFF575E6B),
      gutterCurrent: Color(0xFFADB4BF),
      error: Color(0xFFF08585),
      warning: Color(0xFFE2BD70),
      gitModified: Color(0xFF78ABEC),
      gitAdded: Color(0xFF66C2A5),
      gitDeleted: Color(0xFFEC8573),
      gitConflict: Color(0xFFDA9DE2),
      syntax: [
        Color(0xFFCED3DB),
        Color(0xFFDB9763),
        Color(0xFF72DCD8),
        Color(0xFF7DB892),
        Color(0xFFC895CA),
        Color(0xFF8A92A0),
        Color(0xFF76BCF2),
        Color(0xFFE6D282),
        Color(0xFFF9B3BE),
        Color(0xFF9ECBFF),
      ],
      ansi: [
        Color(0xFF343943),
        Color(0xFFEE8080),
        Color(0xFF93C88F),
        Color(0xFFDFBF74),
        Color(0xFF76ABEE),
        Color(0xFFCC96D4),
        Color(0xFF66CAC6),
        Color(0xFFCED3DB),
        Color(0xFF767D8A),
        Color(0xFFF6A09E),
        Color(0xFFABD9A5),
        Color(0xFFECD08E),
        Color(0xFF97C0F5),
        Color(0xFFDCAFE2),
        Color(0xFF86DCD8),
        Color(0xFFF0F2F5),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'ink',
    name: '墨蓝',
    series: WincThemeSeries.classic,
    tokens: WincThemeTokens(
      dark: true,
      tintedTab: true,
      frame: Color(0xFF101114),
      card: Color(0xFF181A1E),
      popup: Color(0xFF212328),
      text: Color(0xFFDFE1E5),
      textMuted: Color(0xFF8C9098),
      textDim: Color(0xFF5F636B),
      accent: Color(0xFF548AF7),
      accentFill: Color(0xFF3574F0),
      selection: Color(0xFF214283),
      gutterNormal: Color(0xFF4B5059),
      gutterCurrent: Color(0xFFA1A3AB),
      error: Color(0xFFF75464),
      warning: Color(0xFFF2C55C),
      gitModified: Color(0xFF6C9FE8),
      gitAdded: Color(0xFF73BD79),
      gitDeleted: Color(0xFF868A91),
      gitConflict: Color(0xFFE06C75),
      syntax: [
        Color(0xFFBCBEC4),
        Color(0xFFCF8E6D),
        Color(0xFFC77DBB),
        Color(0xFF6AAB73),
        Color(0xFF2AACB8),
        Color(0xFF7A7E85),
        Color(0xFF56A8F5),
        Color(0xFFB3AE60),
        Color(0xFFC77DBB),
        Color(0xFF548AF7),
      ],
      ansi: [
        Color(0xFF2B2D30),
        Color(0xFFF75464),
        Color(0xFF5FB865),
        Color(0xFFD6AE58),
        Color(0xFF548AF7),
        Color(0xFFC77DBB),
        Color(0xFF2AACB8),
        Color(0xFFDFE1E5),
        Color(0xFF6F737A),
        Color(0xFFFF7A86),
        Color(0xFF73BD79),
        Color(0xFFF2C55C),
        Color(0xFF6BA0FF),
        Color(0xFFD896CB),
        Color(0xFF4CC3CE),
        Color(0xFFFFFFFF),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'ember',
    name: '炭火',
    series: WincThemeSeries.classic,
    adjustments: WincThemeAdjustments(
      searchMatch: Color(0xFF32593D),
      searchCurrent: Color(0xFF3F7F4E),
      matchBrace: Color(0xFF3B514D),
      occurrence: Color(0xFF344134),
    ),
    tokens: WincThemeTokens(
      dark: true,
      tintedTab: true,
      frame: Color(0xFF313335),
      card: Color(0xFF2B2B2B),
      popup: Color(0xFF3C3F41),
      text: Color(0xFFBBBBBB),
      textMuted: Color(0xFF8C8C8C),
      textDim: Color(0xFF666666),
      accent: Color(0xFF589DF6),
      accentFill: Color(0xFF365880),
      selection: Color(0xFF214283),
      gutterNormal: Color(0xFF606366),
      gutterCurrent: Color(0xFFA4A3A3),
      error: Color(0xFFFF6B68),
      warning: Color(0xFFBBB529),
      gitModified: Color(0xFF6897BB),
      gitAdded: Color(0xFF629755),
      gitDeleted: Color(0xFF6C6C6C),
      gitConflict: Color(0xFFD5756C),
      syntax: [
        Color(0xFFA9B7C6),
        Color(0xFFCC7832),
        Color(0xFF9876AA),
        Color(0xFF6A8759),
        Color(0xFF6897BB),
        Color(0xFF808080),
        Color(0xFFFFC66D),
        Color(0xFFBBB529),
        Color(0xFF9876AA),
        Color(0xFF589DF6),
      ],
      ansi: [
        Color(0xFF3C3F41),
        Color(0xFFFF6B68),
        Color(0xFFA8C023),
        Color(0xFFD6BF55),
        Color(0xFF5394EC),
        Color(0xFFAE8ABE),
        Color(0xFF299999),
        Color(0xFFBBBBBB),
        Color(0xFF787878),
        Color(0xFFFF8785),
        Color(0xFFB8D433),
        Color(0xFFE8D06B),
        Color(0xFF7EAEF1),
        Color(0xFFC69DD6),
        Color(0xFF6CDADA),
        Color(0xFFFFFFFF),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'midnight',
    name: '深夜',
    series: WincThemeSeries.classic,
    tokens: WincThemeTokens(
      dark: true,
      tintedTab: false,
      frame: Color(0xFF181A1C),
      card: Color(0xFF121514),
      popup: Color(0xFF1E2022),
      text: Color(0xFFC0C2C1),
      textMuted: Color(0xFF8C8E90),
      textDim: Color(0xFF5E6163),
      accent: Color(0xFF3FA2CC),
      accentFill: Color(0xFF2A7BA3),
      selection: Color(0xFF264F78),
      gutterNormal: Color(0xFF6E7681),
      gutterCurrent: Color(0xFFCCCCCC),
      error: Color(0xFFF48771),
      warning: Color(0xFFCCA700),
      gitModified: Color(0xFF4F9FD6),
      gitAdded: Color(0xFF73C991),
      gitDeleted: Color(0xFFE5534B),
      gitConflict: Color(0xFFE4676B),
      syntax: [
        Color(0xFFCCCCCC),
        Color(0xFF569CD6),
        Color(0xFF4EC9B0),
        Color(0xFFCE9178),
        Color(0xFFB5CEA8),
        Color(0xFF6A9955),
        Color(0xFFDCDCAA),
        Color(0xFFC586C0),
        Color(0xFF9CDCFE),
        Color(0xFF3FA2CC),
      ],
      ansi: [
        Color(0xFF000000),
        Color(0xFFCD3131),
        Color(0xFF0DBC79),
        Color(0xFFE5E510),
        Color(0xFF2472C8),
        Color(0xFFBC3FBC),
        Color(0xFF11A8CD),
        Color(0xFFE5E5E5),
        Color(0xFF666666),
        Color(0xFFF14C4C),
        Color(0xFF23D18B),
        Color(0xFFF5F543),
        Color(0xFF3B8EEA),
        Color(0xFFD670D6),
        Color(0xFF29B8DB),
        Color(0xFFFFFFFF),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'dusk',
    name: '暮紫',
    series: WincThemeSeries.classic,
    tokens: WincThemeTokens(
      dark: true,
      tintedTab: false,
      frame: Color(0xFF1E2227),
      card: Color(0xFF282C34),
      popup: Color(0xFF2F343E),
      text: Color(0xFFABB2BF),
      textMuted: Color(0xFF929BAB),
      textDim: Color(0xFF737D8F),
      accent: Color(0xFF61AFEF),
      accentFill: Color(0xFF4D78CC),
      selection: Color(0xFF3E4451),
      gutterNormal: Color(0xFF5C6370),
      gutterCurrent: Color(0xFFABB2BF),
      error: Color(0xFFE06C75),
      warning: Color(0xFFE5C07B),
      gitModified: Color(0xFF61AFEF),
      gitAdded: Color(0xFF98C379),
      gitDeleted: Color(0xFFE06C75),
      gitConflict: Color(0xFFD19A66),
      syntax: [
        Color(0xFFABB2BF),
        Color(0xFFC678DD),
        Color(0xFFE5C07B),
        Color(0xFF98C379),
        Color(0xFFD19A66),
        Color(0xFF8993A5),
        Color(0xFF61AFEF),
        Color(0xFF56B6C2),
        Color(0xFFE06C75),
        Color(0xFF61AFEF),
      ],
      ansi: [
        Color(0xFF3F4451),
        Color(0xFFE06C75),
        Color(0xFF98C379),
        Color(0xFFE5C07B),
        Color(0xFF61AFEF),
        Color(0xFFC678DD),
        Color(0xFF56B6C2),
        Color(0xFFABB2BF),
        Color(0xFF838C9D),
        Color(0xFFEF7B84),
        Color(0xFFA9D18D),
        Color(0xFFF0CD8E),
        Color(0xFF7ABEF5),
        Color(0xFFD394E5),
        Color(0xFF6CC5D0),
        Color(0xFFD7DAE0),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'veil-night',
    name: '夜幕',
    series: WincThemeSeries.veil,
    tokens: WincThemeTokens(
      dark: true,
      tintedTab: true,
      frame: Color(0xFF0A0B0D),
      card: Color(0xFF101114),
      popup: Color(0xFF1C1E23),
      text: Color(0xFFF4F5F8),
      textMuted: Color(0xFFA8AFBC),
      textDim: Color(0xFF828995),
      accent: Color(0xFF8DBBFF),
      accentFill: Color(0xFF3A6FCC),
      selection: Color(0xFF2B4A78),
      gutterNormal: Color(0xFF848992),
      gutterCurrent: Color(0xFFC9CFD7),
      error: Color(0xFFFFBFBF),
      warning: Color(0xFFF1C97B),
      gitModified: Color(0xFF90BCF6),
      gitAdded: Color(0xFF66D0A8),
      gitDeleted: Color(0xFFF7A494),
      gitConflict: Color(0xFFE4A2EA),
      syntax: [
        Color(0xFFF4F5F8),
        Color(0xFFF5C5A1),
        Color(0xFF7FE3DE),
        Color(0xFFA3DBB3),
        Color(0xFFE3C4E8),
        Color(0xFFA2A9B6),
        Color(0xFFA3D3FF),
        Color(0xFFF0D987),
        Color(0xFFFFBDC8),
        Color(0xFF8DBBFF),
      ],
      ansi: [
        Color(0xFF2A2E36),
        Color(0xFFF7A494),
        Color(0xFFA3DBB3),
        Color(0xFFF0D987),
        Color(0xFF90BCF6),
        Color(0xFFE3C4E8),
        Color(0xFF7FE3DE),
        Color(0xFFD5DAE2),
        Color(0xFF808794),
        Color(0xFFFFBFBF),
        Color(0xFFB9E8C6),
        Color(0xFFF7E6A6),
        Color(0xFFB4D4FF),
        Color(0xFFEED6F2),
        Color(0xFFA6F0EC),
        Color(0xFFF4F5F8),
      ],
    ),
  ),
  WincThemeDefinition(
    id: 'veil-umber',
    name: '檀幕',
    series: WincThemeSeries.veil,
    tokens: WincThemeTokens(
      dark: true,
      tintedTab: true,
      frame: Color(0xFF0D0B09),
      card: Color(0xFF14110E),
      popup: Color(0xFF221D18),
      text: Color(0xFFF8F5EF),
      textMuted: Color(0xFFB8AD9E),
      textDim: Color(0xFF91877A),
      accent: Color(0xFFF0B463),
      accentFill: Color(0xFF9A5E14),
      selection: Color(0xFF4A3A22),
      gutterNormal: Color(0xFF8F887D),
      gutterCurrent: Color(0xFFD7CDBE),
      error: Color(0xFFFFBFB7),
      warning: Color(0xFFF2C96D),
      gitModified: Color(0xFF92BDEF),
      gitAdded: Color(0xFF8FCB8A),
      gitDeleted: Color(0xFFF5A691),
      gitConflict: Color(0xFFE2A6DA),
      syntax: [
        Color(0xFFF8F5EF),
        Color(0xFFF6C4A6),
        Color(0xFF9FDACB),
        Color(0xFFC1D79D),
        Color(0xFFEAC4DA),
        Color(0xFFB0A89C),
        Color(0xFFF2CE7A),
        Color(0xFFB7D1F2),
        Color(0xFFF7C3B6),
        Color(0xFFF0B463),
      ],
      ansi: [
        Color(0xFF2E2924),
        Color(0xFFF5A691),
        Color(0xFFC1D79D),
        Color(0xFFF2CE7A),
        Color(0xFF92BDEF),
        Color(0xFFEAC4DA),
        Color(0xFF9FDACB),
        Color(0xFFDDD4C6),
        Color(0xFF8F887D),
        Color(0xFFFFBFB7),
        Color(0xFFD3E4B5),
        Color(0xFFF7DC9A),
        Color(0xFFB7D1F2),
        Color(0xFFF2D6E6),
        Color(0xFFB8E6DA),
        Color(0xFFF8F5EF),
      ],
    ),
  ),
];

final Map<String, WincThemeDefinition> _builtInWincThemesById = {
  for (final theme in builtInWincThemes) theme.id: theme,
};

/// 根据 ID 查找内置 Winc 主题。
WincThemeDefinition? findBuiltInWincTheme(String id) =>
    _builtInWincThemesById[id];

/// 返回浅色或深色默认 Winc 主题（`winc-day` / `winc-night`）。
WincThemeDefinition defaultWincTheme({required bool dark}) =>
    _builtInWincThemesById[
        dark ? defaultWincDarkThemeId : defaultWincLightThemeId]!;
