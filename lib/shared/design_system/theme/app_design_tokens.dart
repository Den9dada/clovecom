/// CloveCOM 语义化设计令牌（Design Tokens）体系。
///
/// 严格遵循 `DESIGN.md` 规范：
/// 1. 零硬编码色值：所有页面与组件均通过 `context.tokens` 引用语义令牌。
/// 2. 表面 / 边框 / 文字 / 动态主题强调色 / 独立语义状态色 / 独立代码语法色分层解耦。
/// 3. 统一 4px 栅格尺度、圆角（4 / 6 / 8）与控件高度（24 / 28 / 32）。
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'winc_themes.dart';

/// 统一圆角尺度体系。
abstract final class AppRadius {
  /// 徽章、小标签。
  static const double sm = 4;

  /// 按钮、输入框、下拉框、列表选中项、胶囊开关。
  static const double md = 6;

  /// 浮层、弹窗、独立表单分组容器。
  static const double lg = 8;

  /// 全圆角胶囊/圆点。
  static const double full = 999;

  static const BorderRadius smBorder = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdBorder = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgBorder = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius fullBorder = BorderRadius.all(
    Radius.circular(full),
  );
}

/// 以 4px 为基准的统一间距栅格。
abstract final class AppSpacing {
  static const double s2 = 2;
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;
}

/// 统一交互控件高度体系。
abstract final class AppControlHeight {
  /// 紧凑行内控件。
  static const double sm = 24;

  /// 标准控件（按钮、输入框、下拉框、工具条操作）。
  static const double md = 28;

  /// 表单宽松控件 / 顶部二级导航栏内高。
  static const double lg = 32;

  /// 顶部二级导航条与分屏标题栏标准高度。
  static const double bar = 36;
}

/// 代码语法高亮令牌（用于 Lua 协议编辑区等，直接映射 Winc `syntax[10]` 与编辑区令牌）。
@immutable
class CodeSyntaxTokens {
  const CodeSyntaxTokens({
    required this.background,
    required this.gutterBackground,
    required this.lineNumber,
    required this.focusedLineNumber,
    required this.plain,
    required this.keyword,
    required this.string,
    required this.number,
    required this.comment,
    required this.function,
    required this.operator,
    required this.type,
    required this.builtIn,
    required this.decorator,
    required this.property,
    required this.literal,
    required this.selection,
    required this.cursor,
    required this.highlightLine,
    required this.searchMatch,
  });

  final Color background;
  final Color gutterBackground;
  final Color lineNumber;
  final Color focusedLineNumber;
  final Color plain;
  final Color keyword;
  final Color string;
  final Color number;
  final Color comment;
  final Color function;
  final Color operator;
  final Color type;
  final Color builtIn;
  final Color decorator;
  final Color property;
  final Color literal;
  final Color selection;
  final Color cursor;
  final Color highlightLine;
  final Color searchMatch;

  /// 由 Winc 主题令牌与派生调色板构造完整代码语法高亮令牌。
  factory CodeSyntaxTokens.fromWinc(
    WincThemeTokens tokens,
    WincThemePalette palette,
  ) => CodeSyntaxTokens(
    background: tokens.card,
    gutterBackground: tokens.frame,
    lineNumber: tokens.gutterNormal,
    focusedLineNumber: tokens.gutterCurrent,
    plain: tokens.syntax[0],
    keyword: tokens.syntax[1],
    type: tokens.syntax[2],
    builtIn: tokens.syntax[2],
    string: tokens.syntax[3],
    number: tokens.syntax[4],
    literal: tokens.syntax[4],
    comment: tokens.syntax[5],
    function: tokens.syntax[6],
    decorator: tokens.syntax[7],
    property: tokens.syntax[8],
    operator: tokens.syntax[9],
    selection: palette.selection,
    cursor: palette.caret,
    highlightLine: palette.currentLine,
    searchMatch: palette.searchMatch,
  );

  static const CodeSyntaxTokens light = CodeSyntaxTokens(
    background: Color(0xFFFBFBFC),
    gutterBackground: Color(0xFFE9EBEF),
    lineNumber: Color(0xFFA4AAB5),
    focusedLineNumber: Color(0xFF5A606B),
    plain: Color(0xFF24272E),
    keyword: Color(0xFFA43E3A),
    type: Color(0xFF156686),
    builtIn: Color(0xFF156686),
    string: Color(0xFF1D691A),
    number: Color(0xFF58309D),
    literal: Color(0xFF58309D),
    comment: Color(0xFF6B717D),
    function: Color(0xFF0A59CA),
    decorator: Color(0xFF574504),
    property: Color(0xFF7E2166),
    operator: Color(0xFF0A59CA),
    selection: Color(0xFFC9DCFA),
    cursor: Color(0xFF000000),
    highlightLine: Color(0x06000000),
    searchMatch: Color(0x3D16805F),
  );

  static const CodeSyntaxTokens dark = CodeSyntaxTokens(
    background: Color(0xFF1B1E24),
    gutterBackground: Color(0xFF15171C),
    lineNumber: Color(0xFF4E5562),
    focusedLineNumber: Color(0xFFA9B0BC),
    plain: Color(0xFFD4D8DF),
    keyword: Color(0xFFD7915C),
    type: Color(0xFF6DDAD6),
    builtIn: Color(0xFF6DDAD6),
    string: Color(0xFF75B18B),
    number: Color(0xFFC28EC4),
    literal: Color(0xFFC28EC4),
    comment: Color(0xFF7F8796),
    function: Color(0xFF6FB7F0),
    decorator: Color(0xFFE4CF7A),
    property: Color(0xFFF9AEB9),
    operator: Color(0xFF78AEF2),
    selection: Color(0xFF2C4468),
    cursor: Color(0xFFE5E8EC),
    highlightLine: Color(0x08FFFFFF),
    searchMatch: Color(0x575FBFA0),
  );
}

/// CloveCOM 语义化颜色令牌集合，挂载于 `ThemeData.extensions`。
@immutable
class AppDesignTokens extends ThemeExtension<AppDesignTokens> {
  const AppDesignTokens({
    required this.isDark,
    required this.bgCanvas,
    required this.bgSidebar,
    required this.bgPanel,
    required this.bgElevated,
    Color? bgControl,
    Color? bgInput,
    required this.bgHover,
    required this.bgActive,
    required this.borderSubtle,
    required this.borderDefault,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textDisabled,
    required this.accentPrimary,
    required this.accentHover,
    required this.accentPressed,
    required this.accentSubtle,
    required this.accentBorder,
    required this.accentFg,
    Color? accentFill,
    Color? accentFillHover,
    Color? accentFillPressed,
    Color? accentFillFg,
    required this.statusSuccess,
    required this.statusSuccessBg,
    required this.statusWarning,
    required this.statusWarningBg,
    required this.statusError,
    required this.statusErrorBg,
    required this.statusInfo,
    required this.statusInfoBg,
    required this.shadowColor,
    required this.dataPalette,
    required this.code,
  }) : bgControl = bgControl ?? bgElevated,
       bgInput = bgInput ?? bgElevated,
       accentFill = accentFill ?? accentPrimary,
       accentFillHover = accentFillHover ?? accentHover,
       accentFillPressed = accentFillPressed ?? accentPressed,
       accentFillFg = accentFillFg ?? accentFg;

  final bool isDark;

  // --- 表面层级 ---
  final Color bgCanvas;
  final Color bgSidebar;
  final Color bgPanel;
  final Color bgElevated;

  /// 内嵌控件底色（次要按钮、下拉按钮、分组卡片），与当前主题面板自然融合。
  final Color bgControl;

  /// 输入框与输入型下拉框底色，与当前主题面板保持柔和同色系层次（不生硬泛白）。
  final Color bgInput;
  final Color bgHover;
  final Color bgActive;

  // --- 线条层级 ---
  final Color borderSubtle;
  final Color borderDefault;
  final Color borderStrong;

  // --- 文字层级 ---
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textDisabled;

  // --- 动态主题强调色 ---
  final Color accentPrimary;
  final Color accentHover;
  final Color accentPressed;
  final Color accentSubtle;
  final Color accentBorder;
  final Color accentFg;

  // --- Winc 实心主按钮 / 开关填充色（与细线/图标 accentPrimary 区分） ---
  final Color accentFill;
  final Color accentFillHover;
  final Color accentFillPressed;
  final Color accentFillFg;

  // --- 独立语义状态色（与主题强调色解耦） ---
  final Color statusSuccess;
  final Color statusSuccessBg;
  final Color statusWarning;
  final Color statusWarningBg;
  final Color statusError;
  final Color statusErrorBg;
  final Color statusInfo;
  final Color statusInfoBg;

  // --- 瞬态浮层阴影与语义数据可视化色板 ---
  final Color shadowColor;
  final List<Color> dataPalette;

  // --- 独立代码语法色 ---
  final CodeSyntaxTokens code;

  /// 按索引稳定获取语义数据可视化色板颜色（用于 BIN 拼接片段、协议长度覆盖等）。
  Color dataColorAt(int index) => dataPalette[index.abs() % dataPalette.length];

  static const List<Color> _lightDataPalette = [
    Color(0xFF0969DA), // Cobalt
    Color(0xFF1A7F37), // Emerald
    Color(0xFF9A6700), // Amber
    Color(0xFF8250DF), // Violet
    Color(0xFF0E7490), // Cyan-Teal
    Color(0xFFBF3989), // Magenta
    Color(0xFF3B5BDB), // Indigo
    Color(0xFF116329), // Deep Pine
  ];

  static const List<Color> _darkDataPalette = [
    Color(0xFF58A6FF), // Sky Blue
    Color(0xFF3FB950), // Luminous Mint
    Color(0xFFD29922), // Warm Amber
    Color(0xFFD2A8FF), // Soft Lavender
    Color(0xFF39C5CF), // Bright Teal
    Color(0xFFF778BA), // Soft Pink
    Color(0xFF748FFC), // Soft Indigo
    Color(0xFF56D364), // Fresh Green
  ];

  /// 根据当前主题的底色、前景色与强调色构造完整语义令牌体系。
  factory AppDesignTokens.derive({
    required bool isDark,
    required Color baseBackground,
    required Color baseForeground,
    required Color accent,
    Color? sidebarBackground,
  }) {
    final bgPanel = baseBackground;
    final bgSidebar =
        sidebarBackground ??
        (isDark
            ? Color.lerp(bgPanel, Colors.black, 0.16)!
            : Color.lerp(bgPanel, const Color(0xFF000000), 0.03)!);
    final bgCanvas = isDark
        ? Color.lerp(bgSidebar, Colors.black, 0.14)!
        : Color.lerp(bgSidebar, const Color(0xFF000000), 0.025)!;
    final bgElevated = isDark
        ? Color.lerp(bgPanel, Colors.white, 0.055)!
        : Color.lerp(bgPanel, Colors.white, 0.65)!;
    final bgControl = isDark
        ? Color.lerp(bgPanel, Colors.white, 0.035)!
        : Color.lerp(bgPanel, bgCanvas, 0.25)!;
    final bgInput = isDark
        ? Color.lerp(bgPanel, Colors.black, 0.14)!
        : Color.lerp(bgPanel, bgCanvas, 0.45)!;
    // 悬停与按下态使用基于前景色的半透明中性叠加层：
    // 1) 在 bgSidebar / bgPanel / bgElevated / bgCanvas 任意底色上均能自然呈现清晰层次；
    // 2) 与同色相零透明过渡时 RGB 不变，彻底避免向 Colors.transparent (0x00000000) 插值发黑。
    final bgHover = baseForeground.withValues(alpha: isDark ? 0.08 : 0.06);
    final bgActive = baseForeground.withValues(alpha: isDark ? 0.14 : 0.11);

    final borderSubtle = baseForeground.withValues(alpha: isDark ? 0.12 : 0.11);
    final borderDefault = Color.lerp(
      baseForeground,
      bgPanel,
      isDark ? 0.68 : 0.74,
    )!;
    final borderStrong = Color.lerp(
      baseForeground,
      bgPanel,
      isDark ? 0.48 : 0.54,
    )!;

    final textPrimary = baseForeground;
    final textSecondary = Color.lerp(
      baseForeground,
      bgPanel,
      isDark ? 0.28 : 0.30,
    )!;
    final textMuted = Color.lerp(
      baseForeground,
      bgPanel,
      isDark ? 0.48 : 0.50,
    )!;
    final textDisabled = baseForeground.withValues(alpha: 0.38);

    final accentPrimary = _calibrateAccent(accent, isDark: isDark);
    final accentHover = isDark
        ? Color.lerp(accentPrimary, Colors.white, 0.14)!
        : Color.lerp(accentPrimary, Colors.black, 0.12)!;
    final accentPressed = isDark
        ? Color.lerp(accentPrimary, Colors.black, 0.16)!
        : Color.lerp(accentPrimary, Colors.black, 0.22)!;
    // 统一使用主色叠加 12%（浅色）/ 15%（深色）透明度实现，确保任意主题色自动协调。
    final accentSubtle = accentPrimary.withValues(alpha: isDark ? 0.15 : 0.12);
    final accentBorder = accentPrimary.withValues(alpha: isDark ? 0.42 : 0.35);
    final accentFg = _bestContrastForeground(accentPrimary);

    // 独立语义状态色：不随主题强调色变化，防止红/绿主题与连接或报错语义混淆。
    final statusSuccess = isDark
        ? const Color(0xFF3FB950)
        : const Color(0xFF1A7F37);
    final statusSuccessBg = isDark
        ? const Color(0x293FB950)
        : const Color(0x1F1A7F37);
    final statusWarning = isDark
        ? const Color(0xFFD29922)
        : const Color(0xFF9A6700);
    final statusWarningBg = isDark
        ? const Color(0x29D29922)
        : const Color(0x1F9A6700);
    final statusError = isDark
        ? const Color(0xFFF85149)
        : const Color(0xFFCF222E);
    final statusErrorBg = isDark
        ? const Color(0x29F85149)
        : const Color(0x1FCF222E);
    final statusInfo = isDark
        ? const Color(0xFF58A6FF)
        : const Color(0xFF0969DA);
    final statusInfoBg = isDark
        ? const Color(0x2958A6FF)
        : const Color(0x1F0969DA);

    return AppDesignTokens(
      isDark: isDark,
      bgCanvas: bgCanvas,
      bgSidebar: bgSidebar,
      bgPanel: bgPanel,
      bgElevated: bgElevated,
      bgControl: bgControl,
      bgInput: bgInput,
      bgHover: bgHover,
      bgActive: bgActive,
      borderSubtle: borderSubtle,
      borderDefault: borderDefault,
      borderStrong: borderStrong,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      textMuted: textMuted,
      textDisabled: textDisabled,
      accentPrimary: accentPrimary,
      accentHover: accentHover,
      accentPressed: accentPressed,
      accentSubtle: accentSubtle,
      accentBorder: accentBorder,
      accentFg: accentFg,
      statusSuccess: statusSuccess,
      statusSuccessBg: statusSuccessBg,
      statusWarning: statusWarning,
      statusWarningBg: statusWarningBg,
      statusError: statusError,
      statusErrorBg: statusErrorBg,
      statusInfo: statusInfo,
      statusInfoBg: statusInfoBg,
      shadowColor: isDark
          ? const Color(0x52000000)
          : const Color(0x1A1F2328),
      dataPalette: isDark ? _darkDataPalette : _lightDataPalette,
      code: isDark ? CodeSyntaxTokens.dark : CodeSyntaxTokens.light,
    );
  }

  /// 直接由 Winc 主题定义构建完整语义令牌（全量沿用 Winc 配色，跳过 `_calibrateAccent`）。
  factory AppDesignTokens.fromWinc(WincThemeDefinition theme) {
    final t = theme.tokens;
    final palette = theme.buildPalette();
    final isDark = t.dark;
    final ink = isDark ? const Color(0xFFFFFFFF) : const Color(0xFF000000);

    final bgCanvas = t.frame;
    final bgPanel = t.card;
    // 保留 CloveCOM 桌面侧栏层次感：介于 frame 与 card 之间。
    final bgSidebar = Color.lerp(t.frame, t.card, 0.45)!;
    final bgElevated = t.popup;
    // 内嵌控件底色与输入框底色全部由当前主题的 card / frame 同色系派生，
    // 避免浅色主题下使用纯白 popup 造成控件突兀发白、深色主题下输入框过亮。
    final bgControl = isDark
        ? palette.groupBg
        : Color.lerp(t.card, t.frame, 0.22)!;
    final frameIsDarker =
        t.frame.computeLuminance() < t.card.computeLuminance();
    final bgInput = isDark
        ? (frameIsDarker
              ? Color.lerp(t.card, t.frame, 0.45)!
              : Color.lerp(t.card, const Color(0xFF000000), 0.14)!)
        : Color.lerp(t.card, t.frame, 0.36)!;

    // 悬停与按下态使用基于前景/ink 的半透明中性叠加层，避免向 Colors.transparent 插值发黑。
    final bgHover = ink.withValues(alpha: isDark ? 0.08 : 0.06);
    final bgActive = ink.withValues(alpha: isDark ? 0.14 : 0.11);

    // 强化各明暗主题下的分割线与控件边界可见度（在极暗/极浅主题下仍清晰可辨）。
    final borderSubtle = Color.lerp(t.card, ink, isDark ? 0.12 : 0.11)!;
    final borderDefault = Color.lerp(t.card, ink, isDark ? 0.24 : 0.22)!;
    final borderStrong = Color.lerp(t.card, ink, isDark ? 0.42 : 0.38)!;

    final textPrimary = t.text;
    final textSecondary = t.textMuted;
    // 确保占位符/次要提示文字在输入框底色上具备清晰可读性（至少 ~3.2:1）。
    final textMuted = _ensureReadableMuted(
      t.textDim,
      fallback: t.textMuted,
      background: bgInput,
    );
    final textDisabled = t.text.withValues(alpha: isDark ? 0.44 : 0.40);

    // 全量沿用 Winc 原生 OKLCH/WCAG 校准色值，跳过 _calibrateAccent。
    final accentPrimary = t.accent;
    final accentHover = isDark
        ? Color.lerp(accentPrimary, Colors.white, 0.12)!
        : Color.lerp(accentPrimary, Colors.black, 0.10)!;
    final accentPressed = isDark
        ? Color.lerp(accentPrimary, Colors.black, 0.14)!
        : Color.lerp(accentPrimary, Colors.black, 0.20)!;
    final accentSubtle = accentPrimary.withValues(alpha: isDark ? 0.15 : 0.12);
    final accentBorder = accentPrimary.withValues(alpha: isDark ? 0.42 : 0.35);
    final accentFg = _bestContrastForeground(accentPrimary);

    final accentFill = t.accentFill;
    final accentFillHover = isDark
        ? Color.lerp(accentFill, Colors.white, 0.12)!
        : Color.lerp(accentFill, Colors.black, 0.10)!;
    final accentFillPressed = isDark
        ? Color.lerp(accentFill, Colors.black, 0.16)!
        : Color.lerp(accentFill, Colors.black, 0.20)!;
    final accentFillFg = _bestContrastForeground(accentFill);

    // 业务状态色全部直接沿用 Winc 主题令牌。
    final statusBgAlpha = isDark ? 0.16 : 0.12;
    final statusSuccess = t.gitAdded;
    final statusSuccessBg = statusSuccess.withValues(alpha: statusBgAlpha);
    final statusWarning = t.warning;
    final statusWarningBg = statusWarning.withValues(alpha: statusBgAlpha);
    final statusError = t.error;
    final statusErrorBg = statusError.withValues(alpha: statusBgAlpha);
    final statusInfo = t.accent;
    final statusInfoBg = statusInfo.withValues(alpha: statusBgAlpha);

    // 数据可视化色板从 Winc 主题令牌直接派生 8 槽位。
    final dataPalette = List<Color>.unmodifiable([
      t.accent,
      t.gitAdded,
      t.warning,
      t.syntax[4], // number
      t.syntax[2], // type
      t.syntax[8], // property
      t.syntax[6], // function
      t.error,
    ]);

    return AppDesignTokens(
      isDark: isDark,
      bgCanvas: bgCanvas,
      bgSidebar: bgSidebar,
      bgPanel: bgPanel,
      bgElevated: bgElevated,
      bgControl: bgControl,
      bgInput: bgInput,
      bgHover: bgHover,
      bgActive: bgActive,
      borderSubtle: borderSubtle,
      borderDefault: borderDefault,
      borderStrong: borderStrong,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      textMuted: textMuted,
      textDisabled: textDisabled,
      accentPrimary: accentPrimary,
      accentHover: accentHover,
      accentPressed: accentPressed,
      accentSubtle: accentSubtle,
      accentBorder: accentBorder,
      accentFg: accentFg,
      accentFill: accentFill,
      accentFillHover: accentFillHover,
      accentFillPressed: accentFillPressed,
      accentFillFg: accentFillFg,
      statusSuccess: statusSuccess,
      statusSuccessBg: statusSuccessBg,
      statusWarning: statusWarning,
      statusWarningBg: statusWarningBg,
      statusError: statusError,
      statusErrorBg: statusErrorBg,
      statusInfo: statusInfo,
      statusInfoBg: statusInfoBg,
      shadowColor: palette.shadow,
      dataPalette: dataPalette,
      code: CodeSyntaxTokens.fromWinc(t, palette),
    );
  }

  /// 默认浅色回退令牌（对齐 Winc 晴昼 `winc-day`）。
  static final AppDesignTokens fallbackLight = AppDesignTokens.fromWinc(
    defaultWincTheme(dark: false),
  );

  /// 默认深色回退令牌（对齐 Winc 夜航 `winc-night`）。
  static final AppDesignTokens fallbackDark = AppDesignTokens.fromWinc(
    defaultWincTheme(dark: true),
  );

  /// 校准主强调色的饱和度与明度，保证浅色耐看、深色不刺眼。
  static Color _calibrateAccent(Color color, {required bool isDark}) {
    final hsl = HSLColor.fromColor(color);
    final maxSat = isDark ? 0.72 : 0.76;
    final clampedSat = math.min(hsl.saturation, maxSat);
    final clampedLight = isDark
        ? hsl.lightness.clamp(0.56, 0.74)
        : hsl.lightness.clamp(0.36, 0.50);
    return hsl
        .withSaturation(clampedSat)
        .withLightness(clampedLight)
        .toColor();
  }

  /// 计算 WCAG 相对亮度对比度，确保主色实心按钮文字对比度 >= 4.5:1。
  static Color _bestContrastForeground(Color background) {
    const white = Color(0xFFFFFFFF);
    const dark = Color(0xFF111827);
    final whiteRatio = _contrastRatio(white, background);
    final darkRatio = _contrastRatio(dark, background);
    return whiteRatio >= darkRatio ? white : dark;
  }

  static double _contrastRatio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final lighter = math.max(la, lb);
    final darker = math.min(la, lb);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// 若主题自带的 `textDim` 在输入底色上对比度偏低，则向 `textMuted` 平滑靠拢以保障可读性。
  static Color _ensureReadableMuted(
    Color candidate, {
    required Color fallback,
    required Color background,
  }) {
    if (_contrastRatio(candidate, background) >= 3.2) return candidate;
    for (final step in const [0.35, 0.65, 1.0]) {
      final mixed = Color.lerp(candidate, fallback, step)!;
      if (_contrastRatio(mixed, background) >= 3.2) return mixed;
    }
    return fallback;
  }

  @override
  AppDesignTokens copyWith({
    bool? isDark,
    Color? bgCanvas,
    Color? bgSidebar,
    Color? bgPanel,
    Color? bgElevated,
    Color? bgControl,
    Color? bgInput,
    Color? bgHover,
    Color? bgActive,
    Color? borderSubtle,
    Color? borderDefault,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? textDisabled,
    Color? accentPrimary,
    Color? accentHover,
    Color? accentPressed,
    Color? accentSubtle,
    Color? accentBorder,
    Color? accentFg,
    Color? accentFill,
    Color? accentFillHover,
    Color? accentFillPressed,
    Color? accentFillFg,
    Color? statusSuccess,
    Color? statusSuccessBg,
    Color? statusWarning,
    Color? statusWarningBg,
    Color? statusError,
    Color? statusErrorBg,
    Color? statusInfo,
    Color? statusInfoBg,
    Color? shadowColor,
    List<Color>? dataPalette,
    CodeSyntaxTokens? code,
  }) => AppDesignTokens(
    isDark: isDark ?? this.isDark,
    bgCanvas: bgCanvas ?? this.bgCanvas,
    bgSidebar: bgSidebar ?? this.bgSidebar,
    bgPanel: bgPanel ?? this.bgPanel,
    bgElevated: bgElevated ?? this.bgElevated,
    bgControl: bgControl ?? this.bgControl,
    bgInput: bgInput ?? this.bgInput,
    bgHover: bgHover ?? this.bgHover,
    bgActive: bgActive ?? this.bgActive,
    borderSubtle: borderSubtle ?? this.borderSubtle,
    borderDefault: borderDefault ?? this.borderDefault,
    borderStrong: borderStrong ?? this.borderStrong,
    textPrimary: textPrimary ?? this.textPrimary,
    textSecondary: textSecondary ?? this.textSecondary,
    textMuted: textMuted ?? this.textMuted,
    textDisabled: textDisabled ?? this.textDisabled,
    accentPrimary: accentPrimary ?? this.accentPrimary,
    accentHover: accentHover ?? this.accentHover,
    accentPressed: accentPressed ?? this.accentPressed,
    accentSubtle: accentSubtle ?? this.accentSubtle,
    accentBorder: accentBorder ?? this.accentBorder,
    accentFg: accentFg ?? this.accentFg,
    accentFill: accentFill ?? this.accentFill,
    accentFillHover: accentFillHover ?? this.accentFillHover,
    accentFillPressed: accentFillPressed ?? this.accentFillPressed,
    accentFillFg: accentFillFg ?? this.accentFillFg,
    statusSuccess: statusSuccess ?? this.statusSuccess,
    statusSuccessBg: statusSuccessBg ?? this.statusSuccessBg,
    statusWarning: statusWarning ?? this.statusWarning,
    statusWarningBg: statusWarningBg ?? this.statusWarningBg,
    statusError: statusError ?? this.statusError,
    statusErrorBg: statusErrorBg ?? this.statusErrorBg,
    statusInfo: statusInfo ?? this.statusInfo,
    statusInfoBg: statusInfoBg ?? this.statusInfoBg,
    shadowColor: shadowColor ?? this.shadowColor,
    dataPalette: dataPalette ?? this.dataPalette,
    code: code ?? this.code,
  );

  @override
  AppDesignTokens lerp(covariant AppDesignTokens? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

/// 便捷访问当前主题的语义化设计令牌。
extension AppDesignTokensContext on BuildContext {
  AppDesignTokens get tokens =>
      Theme.of(this).extension<AppDesignTokens>() ??
      AppDesignTokens.fallbackLight;
}

/// 间距刻度常量（统一归入设计令牌模块）。
abstract final class TraeWorkSpacers {
  static const double s2 = 2;
  static const double s4 = 4;
  static const double s6 = 6;
  static const double s8 = 8;
  static const double s10 = 10;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;
}

/// 圆角刻度常量（统一归入设计令牌模块）。
abstract final class TraeWorkRadius {
  static const double r2 = 2;
  static const double r4 = 4;
  static const double r6 = 6;
  static const double r8 = 8;
  static const double r12 = 12;
  static const double r16 = 16;
  static const double r24 = 24;
  static const double r32 = 32;
  static const double full = 999;
}

/// 字号设计令牌（px 值）。
abstract final class TraeWorkFontSizes {
  static const double dataAnnotation = 9;
  static const double badgeCompact = 9.5;
  static const double bodyXs = 10;
  static const double sectionLabel = 10.5;
  static const double bodySm = 11;
  static const double monoCompact = 11.5;
  static const double bodyMd = 12;
  static const double helpBody = 12.5;
  static const double bodyCompact = 13;
  static const double bodyBase = 14;
  static const double bodyLg = 18;
  static const double heading3xs = 11;
  static const double heading2xs = 12;
  static const double headingXs = 13;
  static const double headingCompact = 15;
  static const double headingSm = 16;
  static const double headingMd = 20;
  static const double headingLg = 22;
  static const double headingXl = 24;
}

const _kDefaultFontFamily = 'MiSans';
const _kMonoFontFamily = 'Consolas';
const _kFontFallback = ['Microsoft YaHei', 'Segoe UI'];

/// 等宽字体 TextStyle（坐标、十六进制等）。
TextStyle traeworkMono({
  double size = TraeWorkFontSizes.bodyMd,
  Color? color,
  FontWeight weight = FontWeight.w400,
}) => TextStyle(
  fontFamily: _kMonoFontFamily,
  fontSize: size,
  color: color,
  fontWeight: weight,
  fontFamilyFallback: const [
    'Menlo',
    'Consolas',
    'Courier New',
    'Microsoft YaHei',
  ],
);

/// 常规界面文字 TextStyle。
TextStyle traeworkText({
  double size = TraeWorkFontSizes.bodyMd,
  Color? color,
  FontWeight weight = FontWeight.w400,
  double letterSpacing = 0,
}) => TextStyle(
  fontFamily: _kDefaultFontFamily,
  fontSize: size,
  color: color,
  fontWeight: weight,
  letterSpacing: letterSpacing,
  fontFamilyFallback: _kFontFallback,
);
