/// CloveCOM 语义化设计令牌（Design Tokens）体系。
///
/// 严格遵循 `DESIGN.md` 规范：
/// 1. 零硬编码色值：所有页面与组件均通过 `context.tokens` 引用语义令牌。
/// 2. 表面 / 边框 / 文字 / 动态主题强调色 / 独立语义状态色 / 独立代码语法色分层解耦。
/// 3. 统一 4px 栅格尺度、圆角（4 / 6 / 8）与控件高度（24 / 28 / 32）。
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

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

/// 独立于主 UI 强调色的代码语法高亮令牌（用于 Lua 协议编辑区等）。
@immutable
class CodeSyntaxTokens {
  const CodeSyntaxTokens({
    required this.background,
    required this.gutterBackground,
    required this.lineNumber,
    required this.plain,
    required this.keyword,
    required this.string,
    required this.number,
    required this.comment,
    required this.function,
    required this.operator,
    required this.type,
    required this.highlightLine,
  });

  final Color background;
  final Color gutterBackground;
  final Color lineNumber;
  final Color plain;
  final Color keyword;
  final Color string;
  final Color number;
  final Color comment;
  final Color function;
  final Color operator;
  final Color type;
  final Color highlightLine;

  static const CodeSyntaxTokens light = CodeSyntaxTokens(
    background: Color(0xFFFFFFFF),
    gutterBackground: Color(0xFFF8F9FA),
    lineNumber: Color(0xFF8B949E),
    plain: Color(0xFF1F2328),
    keyword: Color(0xFFCF222E),
    string: Color(0xFF0A3069),
    number: Color(0xFF0550AE),
    comment: Color(0xFF6E7781),
    function: Color(0xFF8250DF),
    operator: Color(0xFF57606A),
    type: Color(0xFF953800),
    highlightLine: Color(0x0D0969DA),
  );

  static const CodeSyntaxTokens dark = CodeSyntaxTokens(
    background: Color(0xFF1B1F26),
    gutterBackground: Color(0xFF16191F),
    lineNumber: Color(0xFF6E7681),
    plain: Color(0xFFE6EDF3),
    keyword: Color(0xFFFF7B72),
    string: Color(0xFFA5D6FF),
    number: Color(0xFF79C0FF),
    comment: Color(0xFF8B949E),
    function: Color(0xFFD2A8FF),
    operator: Color(0xFF9DA7B3),
    type: Color(0xFFFFA657),
    highlightLine: Color(0x1458A6FF),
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
  });

  final bool isDark;

  // --- 表面层级 ---
  final Color bgCanvas;
  final Color bgSidebar;
  final Color bgPanel;
  final Color bgElevated;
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

  /// 默认浅色回退令牌（对齐 `DESIGN.md` 基准色板）。
  static final AppDesignTokens fallbackLight = AppDesignTokens.derive(
    isDark: false,
    baseBackground: const Color(0xFFFFFFFF),
    baseForeground: const Color(0xFF1F2328),
    accent: const Color(0xFF3B5BDB),
    sidebarBackground: const Color(0xFFF8F9FA),
  );

  /// 默认深色回退令牌（对齐 `DESIGN.md` 深色基准色板）。
  static final AppDesignTokens fallbackDark = AppDesignTokens.derive(
    isDark: true,
    baseBackground: const Color(0xFF1E2228),
    baseForeground: const Color(0xFFE6EDF3),
    accent: const Color(0xFF748FFC),
    sidebarBackground: const Color(0xFF181B20),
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

  @override
  AppDesignTokens copyWith({
    bool? isDark,
    Color? bgCanvas,
    Color? bgSidebar,
    Color? bgPanel,
    Color? bgElevated,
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
