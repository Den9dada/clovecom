/// CloveCOM Fluent 2 语义化设计令牌（Design Tokens）体系。
///
/// 零 `material_ui` 依赖，纯 `flutter/widgets.dart` 实现：
/// - 完整继承 Winc 16 套明暗主题与自定义 JSON 主题同源派生（ADR-0012）；
/// - 补齐 Fluent 2 专属表面/控件填充/斜角描边/浮层阴影/烟幕遮罩令牌；
/// - 统一圆角（4 / 6 / 8）、4px 栅格间距、控件高度（24 / 28 / 32 / 36）与排版体系。
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'winc_themes.dart';

const Color _kTransparent = Color(0x00000000);
const Color _kWhite = Color(0xFFFFFFFF);
const Color _kBlack = Color(0xFF000000);

/// 统一圆角尺度体系（遵循 macOS HIG 柔和圆角梯度）。
abstract final class FluentRadius {
  /// 徽章、小标签。
  static const double sm = 4;

  /// 标准控件圆角（按钮、输入框、下拉框、复选框）。
  static const double control = 6;

  /// 选中列表项、胶囊开关、分段轨道。
  static const double md = 7;

  /// 浮层、菜单、卡片、独立分组容器。
  static const double overlay = 10;

  /// 主壳层与系统设置/模态对话框容器。
  static const double shell = 12;

  /// 模态对话框圆角别名。
  static const double dialog = 12;

  /// 全圆角胶囊/圆点。
  static const double full = 999;

  static const BorderRadius smBorder = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius controlBorder = BorderRadius.all(
    Radius.circular(control),
  );
  static const BorderRadius mdBorder = BorderRadius.all(Radius.circular(md));
  static const BorderRadius overlayBorder = BorderRadius.all(
    Radius.circular(overlay),
  );
  static const BorderRadius shellBorder = BorderRadius.all(
    Radius.circular(shell),
  );
  static const BorderRadius dialogBorder = BorderRadius.all(
    Radius.circular(dialog),
  );
  static const BorderRadius fullBorder = BorderRadius.all(
    Radius.circular(full),
  );
}

/// 以 4px 为基准的统一间距栅格。
abstract final class FluentSpacing {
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

/// 统一交互控件高度体系。
abstract final class FluentControlHeight {
  /// 紧凑行内控件。
  static const double sm = 24;

  /// 标准控件（按钮、输入框、下拉框、工具条操作）。
  static const double md = 28;

  /// 表单宽松控件 / 顶部二级导航栏内高。
  static const double lg = 32;

  /// 顶部二级导航条与分屏标题栏标准高度。
  static const double bar = 36;
}

/// 字号设计令牌（px 值）。
abstract final class FluentFontSizes {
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

/// 全应用唯一排版与字体资产深模块。
///
/// 收敛 UI 字体族、等宽字体族、回退链与终端渲染约束，避免字面量字体名散落在业务界面中。
/// UI 采用 Windows 原生系统字体（零静态包体开销），等宽/终端统一使用打包的单一
/// `MapleMono-CN-Regular`（2:1 中英严格等宽），ANSI Bold 通过色阶高亮表达而不依赖
/// 独立粗体字重文件。
abstract final class AppTypography {
  /// Windows 原生 UI 主字体族。
  static const String uiFontFamily = 'Segoe UI Variable';

  /// UI 字体回退链（覆盖 Win10 与中文字符）。
  static const List<String> uiFontFallback = [
    'Microsoft YaHei UI',
    'Segoe UI',
    'Microsoft YaHei',
  ];

  /// 打包等宽字体族（唯一静态字体资产 `MapleMono-CN-Regular.ttf`）。
  static const String monoFontFamily = 'MapleMonoCN';

  /// 通用等宽文本回退链（用于代码编辑器、十六进制与行号槽）。
  static const List<String> monoFontFallback = [
    'Consolas',
    'Menlo',
    'Courier New',
    'Microsoft YaHei UI',
  ];

  /// 终端画布专用字体族（强制 2:1 中英等宽栅格，不启用系统字体回退）。
  static const String terminalFontFamily = monoFontFamily;
  static const List<String> terminalFontFallback = [];

  /// 常规界面文字样式。
  static TextStyle uiText({
    double size = FluentFontSizes.bodyMd,
    Color? color,
    FontWeight weight = FontWeight.w400,
    double letterSpacing = 0,
    double? height,
    TextDecoration decoration = TextDecoration.none,
  }) => TextStyle(
    fontFamily: uiFontFamily,
    fontSize: size,
    color: color,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    height: height,
    decoration: decoration,
    fontFamilyFallback: uiFontFallback,
  );

  /// 等宽文本样式（坐标、十六进制、代码、日志）。
  static TextStyle monoText({
    double size = FluentFontSizes.bodyMd,
    Color? color,
    FontWeight weight = FontWeight.w400,
    double? height,
    TextDecoration decoration = TextDecoration.none,
  }) => TextStyle(
    fontFamily: monoFontFamily,
    fontSize: size,
    color: color,
    fontWeight: weight,
    height: height,
    decoration: decoration,
    fontFamilyFallback: monoFontFallback,
  );
}

/// 等宽字体 TextStyle（坐标、十六进制、代码、日志）。
TextStyle fluentMono({
  double size = FluentFontSizes.bodyMd,
  Color? color,
  FontWeight weight = FontWeight.w400,
  double? height,
  TextDecoration decoration = TextDecoration.none,
}) => AppTypography.monoText(
  size: size,
  color: color,
  weight: weight,
  height: height,
  decoration: decoration,
);

/// 常规界面文字 TextStyle。
TextStyle fluentText({
  double size = FluentFontSizes.bodyMd,
  Color? color,
  FontWeight weight = FontWeight.w400,
  double letterSpacing = 0,
  double? height,
  TextDecoration decoration = TextDecoration.none,
}) => AppTypography.uiText(
  size: size,
  color: color,
  weight: weight,
  letterSpacing: letterSpacing,
  height: height,
  decoration: decoration,
);

/// Fluent 2 语义化排版集合，替代 `Theme.of(context).textTheme`。
@immutable
class FluentTypography {
  const FluentTypography({
    required this.caption,
    required this.body,
    required this.bodyStrong,
    required this.subtitle,
    required this.title,
    required this.mono,
    required this.badge,
  });

  final TextStyle caption;
  final TextStyle body;
  final TextStyle bodyStrong;
  final TextStyle subtitle;
  final TextStyle title;
  final TextStyle mono;
  final TextStyle badge;

  factory FluentTypography.fromTokens(FluentDesignTokens tokens) =>
      FluentTypography(
        caption: fluentText(
          size: FluentFontSizes.bodySm,
          color: tokens.textSecondary,
        ),
        body: fluentText(
          size: FluentFontSizes.bodyMd,
          color: tokens.textPrimary,
        ),
        bodyStrong: fluentText(
          size: FluentFontSizes.bodyMd,
          weight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        subtitle: fluentText(
          size: FluentFontSizes.headingXs,
          weight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        title: fluentText(
          size: FluentFontSizes.headingSm,
          weight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
        mono: fluentMono(
          size: FluentFontSizes.bodyMd,
          color: tokens.textPrimary,
        ),
        badge: fluentText(
          size: FluentFontSizes.bodyXs,
          weight: FontWeight.w600,
          color: tokens.textSecondary,
        ),
      );
}

/// 代码语法高亮令牌（直接映射 Winc `syntax[10]` 与编辑区令牌）。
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

  static final CodeSyntaxTokens light = (() {
    final theme = defaultWincTheme(dark: false);
    return CodeSyntaxTokens.fromWinc(theme.tokens, theme.buildPalette());
  })();

  static final CodeSyntaxTokens dark = (() {
    final theme = defaultWincTheme(dark: true);
    return CodeSyntaxTokens.fromWinc(theme.tokens, theme.buildPalette());
  })();
}

/// 纯 Dart/Widgets 的 Fluent 2 语义化颜色令牌集合（不再继承 Material `ThemeExtension`）。
@immutable
class FluentDesignTokens {
  const FluentDesignTokens({
    required this.isDark,
    required this.isDefaultNeutralChrome,
    required this.bgCanvas,
    required this.bgSidebar,
    required this.bgPanel,
    required this.bgElevated,
    required this.bgControl,
    required this.controlOnElevated,
    required this.bgInput,
    required this.bgHover,
    required this.bgActive,
    required this.surfaceZebraAlt,
    required this.dialogFooterBg,
    required this.tabFill,
    required this.tabEdge,
    required this.scrollbar,
    required this.scrollbarActive,
    required this.controlFillDefault,
    required this.controlFillSecondary,
    required this.controlFillTertiary,
    required this.controlFillDisabled,
    required this.controlStrokeDefault,
    required this.controlStrokeSecondary,
    required this.controlStrokeAccentBottom,
    required this.focusRing,
    required this.controlShadow,
    required this.controlTopHighlight,
    required this.surfaceStrokeFlyout,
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
    required this.accentSelectedHover,
    required this.accentSelectedPressed,
    required this.accentBorder,
    required this.accentFg,
    required this.accentFill,
    required this.accentFillHover,
    required this.accentFillPressed,
    required this.accentFillFg,
    required this.statusSuccess,
    required this.statusSuccessBg,
    required this.statusWarning,
    required this.statusWarningBg,
    required this.statusError,
    required this.statusErrorBg,
    required this.statusErrorFg,
    required this.statusInfo,
    required this.statusInfoBg,
    required this.shadowColor,
    required this.dataPalette,
    required this.code,
    this.softwareRendering = false,
  });

  final bool isDark;

  /// 是否处于 CPU 软件渲染模式（用于关闭模糊阴影与冗余过渡动画）。
  final bool softwareRendering;

  /// 是否为默认中性主题（`winc-day` / `winc-night`），用于决定 Mica 透出浓度。
  final bool isDefaultNeutralChrome;

  // --- 表面层级 ---
  final Color bgCanvas;
  final Color bgSidebar;
  final Color bgPanel;
  final Color bgElevated;
  final Color bgControl;
  final Color controlOnElevated;
  final Color bgInput;
  final Color bgHover;
  final Color bgActive;
  final Color surfaceZebraAlt;
  final Color dialogFooterBg;
  final Color tabFill;
  final Color tabEdge;
  final Color scrollbar;
  final Color scrollbarActive;

  // --- 控件填充、阴影与焦点环 ---
  final Color controlFillDefault;
  final Color controlFillSecondary;
  final Color controlFillTertiary;
  final Color controlFillDisabled;
  final Color controlStrokeDefault;
  final Color controlStrokeSecondary;
  final Color controlStrokeAccentBottom;
  final Color focusRing;
  final Color controlShadow;
  final Color controlTopHighlight;
  final Color surfaceStrokeFlyout;

  // --- 线条层级 ---
  final Color borderSubtle;
  final Color borderDefault;
  final Color borderStrong;

  // --- 文字层级 ---
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textDisabled;

  // --- 强调色（细线/文字/图标/选中态） ---
  final Color accentPrimary;
  final Color accentHover;
  final Color accentPressed;
  final Color accentSubtle;
  final Color accentSelectedHover;
  final Color accentSelectedPressed;
  final Color accentBorder;
  final Color accentFg;

  // --- Winc 实心主按钮 / 开关填充色 ---
  final Color accentFill;
  final Color accentFillHover;
  final Color accentFillPressed;
  final Color accentFillFg;

  // --- 语义状态色 ---
  final Color statusSuccess;
  final Color statusSuccessBg;
  final Color statusWarning;
  final Color statusWarningBg;
  final Color statusError;
  final Color statusErrorBg;
  final Color statusErrorFg;
  final Color statusInfo;
  final Color statusInfoBg;

  // --- 浮层阴影与可视化色板 ---
  final Color shadowColor;
  final List<Color> dataPalette;

  // --- 代码语法高亮 ---
  final CodeSyntaxTokens code;

  /// 计算窗口壳层（标题栏/侧栏/底栏）底色：
  /// - 启用 Win11 系统 Mica 时：默认中性主题完全透明直透原生 Mica；
  ///   极深高对比主题（如 veil-night/veil-umber）保留较高不透明度防止发灰；
  ///   其余彩色主题叠加轻柔半透明色调兼顾主题辨识度与 Mica 质感；
  /// - 非 Mica 环境（Win10 / Win11 21H2 / 测试）：回退不透明 `bgSidebar`。
  Color micaChromeSurface(bool micaActive) {
    if (!micaActive) return bgSidebar;
    if (isDefaultNeutralChrome) return _kTransparent;
    if (isDark && bgPanel.computeLuminance() < 0.012) {
      return bgSidebar.withValues(alpha: 0.86);
    }
    return bgSidebar.withValues(alpha: isDark ? 0.62 : 0.52);
  }

  /// 软件渲染模式下跳过高斯模糊阴影以降低 CPU 光栅化开销。
  List<BoxShadow>? shadowsOrNull(List<BoxShadow> shadows) =>
      softwareRendering ? null : shadows;

  /// 软件渲染模式下关闭隐式过渡动画，减少全窗口提交次数。
  Duration motionDuration(Duration normal) =>
      softwareRendering ? Duration.zero : normal;

  /// 按索引稳定获取语义数据可视化色板颜色。
  Color dataColorAt(int index) => dataPalette[index.abs() % dataPalette.length];

  /// 由 Winc 主题定义经单一感知均匀表面阶梯派生完整语义令牌（ADR-0012）。
  factory FluentDesignTokens.fromWinc(
    WincThemeDefinition theme, {
    bool softwareRendering = false,
  }) {
    final t = theme.tokens;
    final palette = theme.buildPalette();
    final isDark = t.dark;
    final isDefaultNeutral =
        theme.id == defaultWincLightThemeId ||
        theme.id == defaultWincDarkThemeId;

    final bgCanvas = t.frame;
    final bgPanel = t.card;
    final bgSidebar = Color.lerp(t.frame, t.card, 0.45)!;
    final bgElevated = t.popup;

    // 表面阶梯归一化：
    // - 浅色：bgControl 朝 popup（更亮）浮起，避免凹陷发灰；
    // - 深色：严格满足 bgPanel < bgControl < bgElevated，消除 winc-slate/dusk 弹窗按钮融合。
    final bgControl = isDark
        ? _deriveDarkControlSurface(t.card, t.popup, t.text)
        : Color.lerp(t.card, t.popup, 0.72)!;
    final controlOnElevated = isDark
        ? Color.lerp(t.popup, t.text, 0.065)!
        : Color.lerp(t.popup, t.frame, 0.18)!;

    final frameIsDarker =
        t.frame.computeLuminance() < t.card.computeLuminance();
    final bgInput = isDark
        ? (frameIsDarker
              ? Color.lerp(t.card, t.frame, 0.52)!
              : Color.lerp(t.card, _kBlack, 0.18)!)
        : Color.lerp(t.card, t.frame, 0.42)!;

    final bgHover = t.text.withValues(alpha: isDark ? 0.075 : 0.055);
    final bgActive = t.text.withValues(alpha: isDark ? 0.13 : 0.095);
    final surfaceZebraAlt = t.text.withValues(alpha: isDark ? 0.032 : 0.026);
    final dialogFooterBg = Color.lerp(t.popup, t.card, 0.45)!;

    // 保色相低扰动边框：以 t.text 为混色目标保留暖/冷基调，避免深色混纯白漂白成冷灰。
    final borderSubtle = Color.lerp(t.card, t.text, isDark ? 0.09 : 0.09)!;
    final borderDefault = Color.lerp(t.card, t.text, isDark ? 0.15 : 0.16)!;
    final borderStrong = Color.lerp(t.card, t.text, isDark ? 0.28 : 0.30)!;

    // 控件交互填充与描边
    final controlFillDefault = bgControl;
    final controlFillSecondary = Color.alphaBlend(
      t.text.withValues(alpha: isDark ? 0.065 : 0.045),
      bgControl,
    );
    final controlFillTertiary = Color.alphaBlend(
      t.text.withValues(alpha: isDark ? 0.11 : 0.085),
      bgControl,
    );
    final controlFillDisabled = Color.lerp(t.card, t.frame, 0.50)!;
    final controlStrokeDefault = borderDefault;
    final controlStrokeSecondary = isDark
        ? t.text.withValues(alpha: 0.10)
        : _kBlack.withValues(alpha: 0.14);
    final surfaceStrokeFlyout = palette.popupBorder;

    final textPrimary = t.text;
    final textSecondary = t.textMuted;
    final textMuted = _ensureReadableMuted(
      t.textDim,
      fallback: t.textMuted,
      background: bgInput,
    );
    final textDisabled = t.text.withValues(alpha: isDark ? 0.44 : 0.40);

    final accentPrimary = t.accent;
    final accentHover = isDark
        ? Color.lerp(accentPrimary, _kWhite, 0.12)!
        : Color.lerp(accentPrimary, _kBlack, 0.10)!;
    final accentPressed = isDark
        ? Color.lerp(accentPrimary, _kBlack, 0.14)!
        : Color.lerp(accentPrimary, _kBlack, 0.20)!;
    final accentSubtle = accentPrimary.withValues(alpha: isDark ? 0.15 : 0.11);
    final accentSelectedHover = accentPrimary.withValues(
      alpha: isDark ? 0.21 : 0.16,
    );
    final accentSelectedPressed = accentPrimary.withValues(
      alpha: isDark ? 0.27 : 0.22,
    );
    final accentBorder = accentPrimary.withValues(alpha: isDark ? 0.42 : 0.35);
    final accentFg = _bestContrastForeground(accentPrimary);

    final accentFill = t.accentFill;
    final accentFillHover = isDark
        ? Color.lerp(accentFill, _kWhite, 0.12)!
        : Color.lerp(accentFill, _kBlack, 0.10)!;
    final accentFillPressed = isDark
        ? Color.lerp(accentFill, _kBlack, 0.16)!
        : Color.lerp(accentFill, _kBlack, 0.20)!;
    final accentFillFg = _bestContrastForeground(accentFill);
    final controlStrokeAccentBottom = Color.lerp(
      accentFill,
      _kBlack,
      isDark ? 0.22 : 0.28,
    )!;
    final focusRing = accentPrimary.withValues(alpha: isDark ? 0.35 : 0.25);
    final controlShadow = _kBlack.withValues(alpha: isDark ? 0.32 : 0.07);
    final controlTopHighlight = _kWhite.withValues(alpha: isDark ? 0.08 : 0.72);

    final statusBgAlpha = isDark ? 0.16 : 0.12;
    final statusSuccess = t.gitAdded;
    final statusSuccessBg = statusSuccess.withValues(alpha: statusBgAlpha);
    final statusWarning = t.warning;
    final statusWarningBg = statusWarning.withValues(alpha: statusBgAlpha);
    final statusError = t.error;
    final statusErrorBg = statusError.withValues(alpha: statusBgAlpha);
    final statusErrorFg = _bestContrastForeground(statusError);
    final statusInfo = t.accent;
    final statusInfoBg = statusInfo.withValues(alpha: statusBgAlpha);

    final dataPalette = List<Color>.unmodifiable([
      t.accent,
      t.gitAdded,
      t.warning,
      t.syntax[4],
      t.syntax[2],
      t.syntax[8],
      t.syntax[6],
      t.error,
    ]);

    return FluentDesignTokens(
      isDark: isDark,
      isDefaultNeutralChrome: isDefaultNeutral,
      bgCanvas: bgCanvas,
      bgSidebar: bgSidebar,
      bgPanel: bgPanel,
      bgElevated: bgElevated,
      bgControl: bgControl,
      controlOnElevated: controlOnElevated,
      bgInput: bgInput,
      bgHover: bgHover,
      bgActive: bgActive,
      surfaceZebraAlt: surfaceZebraAlt,
      dialogFooterBg: dialogFooterBg,
      tabFill: palette.tabFill,
      tabEdge: palette.tabEdge,
      scrollbar: palette.scrollbar,
      scrollbarActive: palette.scrollbarActive,
      controlFillDefault: controlFillDefault,
      controlFillSecondary: controlFillSecondary,
      controlFillTertiary: controlFillTertiary,
      controlFillDisabled: controlFillDisabled,
      controlStrokeDefault: controlStrokeDefault,
      controlStrokeSecondary: controlStrokeSecondary,
      controlStrokeAccentBottom: controlStrokeAccentBottom,
      focusRing: focusRing,
      controlShadow: controlShadow,
      controlTopHighlight: controlTopHighlight,
      surfaceStrokeFlyout: surfaceStrokeFlyout,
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
      accentSelectedHover: accentSelectedHover,
      accentSelectedPressed: accentSelectedPressed,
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
      statusErrorFg: statusErrorFg,
      statusInfo: statusInfo,
      statusInfoBg: statusInfoBg,
      shadowColor: palette.shadow,
      dataPalette: dataPalette,
      code: CodeSyntaxTokens.fromWinc(t, palette),
      softwareRendering: softwareRendering,
    );
  }

  /// 默认浅色回退令牌（`winc-day`）。
  static final FluentDesignTokens fallbackLight = FluentDesignTokens.fromWinc(
    defaultWincTheme(dark: false),
  );

  /// 默认深色回退令牌（`winc-night`）。
  static final FluentDesignTokens fallbackDark = FluentDesignTokens.fromWinc(
    defaultWincTheme(dark: true),
  );

  /// 深色主题控件底色单调派生：严格落在 `card` 与 `popup` 之间，避免浮层按钮融色。
  static Color _deriveDarkControlSurface(Color card, Color popup, Color text) {
    final cardLum = card.computeLuminance();
    final popupLum = popup.computeLuminance();
    if (popupLum > cardLum + 0.002) {
      return Color.lerp(card, popup, 0.55)!;
    }
    return Color.lerp(card, text, 0.045)!;
  }

  /// 计算实心强调/状态背景上的高可读性前景色：
  /// 优先采用纯白（当白字对比度 >= 4.0 时，避免中等饱和蓝/红配黑字显得沉闷）。
  static Color _bestContrastForeground(Color background) {
    const dark = Color(0xFF111827);
    final whiteRatio = _contrastRatio(_kWhite, background);
    if (whiteRatio >= 4.0) return _kWhite;
    final darkRatio = _contrastRatio(dark, background);
    return whiteRatio >= darkRatio ? _kWhite : dark;
  }

  static double _contrastRatio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final lighter = math.max(la, lb);
    final darker = math.min(la, lb);
    return (lighter + 0.05) / (darker + 0.05);
  }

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
}
