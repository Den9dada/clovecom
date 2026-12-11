import 'package:material_ui/material_ui.dart';

import 'theme/app_design_tokens.dart';
import 'theme/terminal_color_schemes.dart';
import 'theme/winc_themes.dart';

export 'theme/app_design_tokens.dart';
export 'theme/winc_themes.dart';

/// 桌面语义令牌（兼容层，推荐在组件内直接使用 `context.tokens`）。
abstract final class DesktopTokens {
  static const brand = Color(0xFF3B5BDB);
  static const brandHover = Color(0xFF324EC2);
  static const brandPressed = Color(0xFF2B43A8);
  static const selected = Color(0x1F3B5BDB);
  static const background = Color(0xFFFFFFFF);
  static const secondary = Color(0xFFF8F9FA);
  static const text = Color(0xFF1F2328);
  static const muted = Color(0xFF57606A);
  static const disabled = Color(0x611F2328);
  static const border = Color(0xFFE5E7EB);
  static const floatingBorder = Color(0xFFD0D7DE);
  static const controlBorder = Color(0xFFD0D7DE);
  static const success = Color(0xFF1A7F37);
  static const warning = Color(0xFF9A6700);
  static const error = Color(0xFFCF222E);
  static const monoFamily = 'MapleMonoCN';
  static const monoFallback = <String>[
    'Consolas',
    'Microsoft YaHei UI',
    'Segoe UI Symbol',
  ];
}

enum DesktopActionKind { primary, secondary, icon, text, danger }

/// 所有动作共用状态优先级，严格区分 Primary / Secondary / Ghost / Icon / Danger。
ButtonStyle desktopActionStyle(
  DesktopActionKind kind, {
  bool inline = false,
  bool selected = false,
  ColorScheme? colors,
  AppDesignTokens? tokens,
}) {
  final t = tokens ?? AppDesignTokens.fallbackLight;
  final primary = kind == DesktopActionKind.primary;
  final danger = kind == DesktopActionKind.danger;
  final ghost =
      kind == DesktopActionKind.icon || kind == DesktopActionKind.text;
  final height = inline ? AppControlHeight.sm : AppControlHeight.md;
  final brand = tokens?.accentPrimary ?? colors?.primary ?? t.accentPrimary;
  final fillBrand = tokens?.accentFill ?? colors?.primary ?? t.accentFill;
  final onBrand = tokens?.accentFillFg ?? colors?.onPrimary ?? t.accentFillFg;
  final brandHover = tokens?.accentFillHover ?? t.accentFillHover;
  final brandPressed = tokens?.accentFillPressed ?? t.accentFillPressed;
  final error = tokens?.statusError ?? colors?.error ?? t.statusError;
  final errorBg = tokens?.statusErrorBg ?? t.statusErrorBg;
  final disabledFg = tokens?.textDisabled ?? t.textDisabled;
  final disabledBg = tokens?.bgCanvas ?? t.bgCanvas;
  final neutralFg = tokens?.textPrimary ?? colors?.onSurface ?? t.textPrimary;
  final secondaryBg = tokens?.bgControl ?? t.bgControl;
  final selectedBg = tokens?.accentSubtle ?? t.accentSubtle;
  final selectedFg = brand;
  final controlBorder = tokens?.borderDefault ?? t.borderDefault;
  final strongBorder = tokens?.borderStrong ?? t.borderStrong;
  final subtleBorder = tokens?.borderSubtle ?? t.borderSubtle;
  final hoverBg = tokens?.bgHover ?? t.bgHover;
  final activeBg = tokens?.bgActive ?? t.bgActive;

  return ButtonStyle(
    visualDensity: VisualDensity.standard,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    minimumSize: WidgetStatePropertyAll(Size(0, height)),
    maximumSize: WidgetStatePropertyAll(Size(double.infinity, height)),
    padding: WidgetStatePropertyAll(
      EdgeInsets.symmetric(
        horizontal: inline ? AppSpacing.s8 : AppSpacing.s12,
      ),
    ),
    textStyle: WidgetStatePropertyAll(
      TextStyle(
        fontFamily: 'MiSans',
        fontSize: inline ? TraeWorkFontSizes.bodySm : TraeWorkFontSizes.bodyMd,
        fontWeight: FontWeight.w500,
      ),
    ),
    iconSize: const WidgetStatePropertyAll(14),
    elevation: const WidgetStatePropertyAll(0),
    surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
    animationDuration: Duration.zero,
    shape: const WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
    ),
    foregroundColor: WidgetStateProperty.resolveWith((states) {
      states = {...states, if (selected) WidgetState.selected};
      if (states.contains(WidgetState.disabled)) return disabledFg;
      if (primary) return onBrand;
      if (danger) return error;
      if (states.contains(WidgetState.selected)) return selectedFg;
      if (kind == DesktopActionKind.text) return brand;
      return neutralFg;
    }),
    backgroundColor: WidgetStateProperty.resolveWith((states) {
      states = {...states, if (selected) WidgetState.selected};
      if (states.contains(WidgetState.disabled)) {
        return ghost ? Colors.transparent : disabledBg;
      }
      if (primary) {
        if (states.contains(WidgetState.pressed) ||
            states.contains(WidgetState.selected)) {
          return brandPressed;
        }
        if (states.contains(WidgetState.hovered)) {
          return brandHover;
        }
        return fillBrand;
      }
      if (danger) {
        if (states.contains(WidgetState.pressed)) {
          return error.withValues(alpha: 0.20);
        }
        if (states.contains(WidgetState.hovered)) {
          return error.withValues(alpha: 0.14);
        }
        return errorBg;
      }
      if (states.contains(WidgetState.selected)) {
        return selectedBg;
      }
      if (ghost) {
        if (states.contains(WidgetState.pressed)) return activeBg;
        if (states.contains(WidgetState.hovered)) return hoverBg;
        return Colors.transparent;
      }
      if (states.contains(WidgetState.pressed)) return activeBg;
      if (states.contains(WidgetState.hovered)) return hoverBg;
      return secondaryBg;
    }),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    side: WidgetStateProperty.resolveWith((states) {
      states = {...states, if (selected) WidgetState.selected};
      if (states.contains(WidgetState.disabled)) {
        return BorderSide(color: ghost ? Colors.transparent : subtleBorder);
      }
      if (states.contains(WidgetState.focused)) {
        return BorderSide(color: brand, width: 1.5);
      }
      if (danger) return BorderSide(color: error.withValues(alpha: 0.45));
      if (states.contains(WidgetState.selected)) {
        return BorderSide(color: t.accentBorder);
      }
      if (primary || ghost) return const BorderSide(color: Colors.transparent);
      return BorderSide(
        color:
            states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.pressed)
            ? strongBorder
            : controlBorder,
      );
    }),
  );
}

/// 将当前 `TerminalColorScheme` 挂载到 `ThemeData.extensions`，确保全应用与会话终端同帧切换。
class TerminalThemeExtension extends ThemeExtension<TerminalThemeExtension> {
  const TerminalThemeExtension(this.scheme);

  final TerminalColorScheme scheme;

  @override
  TerminalThemeExtension copyWith({TerminalColorScheme? scheme}) =>
      TerminalThemeExtension(scheme ?? this.scheme);

  @override
  TerminalThemeExtension lerp(
    covariant TerminalThemeExtension? other,
    double t,
  ) => t < 0.5 || other == null ? this : other;
}

/// 为每套配色方案映射克制且高可读性的 UI 主强调色，与终端 ANSI 配色及语义状态色解耦。
Color _resolveUiAccentForScheme(TerminalColorScheme scheme) {
  switch (scheme.id) {
    case 'one-half-light':
      return const Color(0xFF3B5BDB); // Calm Engineering Indigo
    case 'github-light':
      return const Color(0xFF0969DA);
    case 'catppuccin-latte':
      return const Color(0xFF4C6EF5);
    case 'solarized-light':
      return const Color(0xFF268BD2);
    case 'gruvbox-light':
      return const Color(0xFF076678);
    case 'rose-pine-dawn':
      return const Color(0xFF7C5CBF);
    case 'dracula':
      return const Color(0xFF9B7EF7);
    case 'one-half-dark':
      return const Color(0xFF61AFEF);
    case 'solarized-dark':
      return const Color(0xFF268BD2);
    case 'nord':
      return const Color(0xFF81A1C1);
    case 'gruvbox-dark':
      return const Color(0xFF83A598);
    case 'tokyo-night':
      return const Color(0xFF7AA2F7);
    case 'catppuccin-mocha':
      return const Color(0xFF89B4FA);
    case 'monokai-soda':
      return const Color(0xFF9D65FF);
    case 'github-dark':
      return const Color(0xFF58A6FF);
    case 'ayu-dark':
      return const Color(0xFF59C2FF);
    case 'cobalt2':
      return const Color(0xFF389BFF);
    case 'tomorrow-night':
      return const Color(0xFF81A2BE);
    case 'everforest-dark':
      return const Color(0xFF7FBBB3);
    case 'rose-pine':
      return const Color(0xFFC4A7E7);
    case 'snazzy':
      return const Color(0xFF57C7FF);
    default:
      // 未知自定义方案回退取 ANSI 蓝（索引 4/12），避免落到红/绿状态色。
      return scheme.isDark ? scheme.ansi[12] : scheme.ansi[4];
  }
}

final Map<String, ThemeData> _desktopThemeCache = {};

/// 根据 Winc 主题定义（优先）或兼容 `TerminalColorScheme` 构建并缓存 `ThemeData`。
ThemeData buildDesktopTheme({
  WincThemeDefinition? wincTheme,
  TerminalColorScheme? scheme,
}) {
  if (wincTheme != null) {
    return _desktopThemeCache[wincTheme.cacheKey] ??=
        _createDesktopThemeFromWinc(wincTheme);
  }
  if (scheme != null) {
    final builtIn = findBuiltInWincTheme(scheme.id);
    if (builtIn != null) {
      return _desktopThemeCache[builtIn.cacheKey] ??=
          _createDesktopThemeFromWinc(builtIn);
    }
    return _desktopThemeCache['scheme:${scheme.id}'] ??=
        _createDesktopThemeFromScheme(scheme);
  }
  final fallback = defaultWincTheme(dark: false);
  return _desktopThemeCache[fallback.cacheKey] ??=
      _createDesktopThemeFromWinc(fallback);
}

ThemeData _createDesktopThemeFromWinc(WincThemeDefinition theme) {
  final tokens = AppDesignTokens.fromWinc(theme);
  final terminalScheme = theme.toTerminalColorScheme();
  return _assembleDesktopTheme(
    tokens: tokens,
    terminalScheme: terminalScheme,
    selectionColor: theme.tokens.selection,
  );
}

ThemeData _createDesktopThemeFromScheme(TerminalColorScheme active) {
  final isDark = active.isDark;
  final bg = active.background ?? DesktopTokens.background;
  final fg = active.foreground ?? DesktopTokens.text;
  final tokens = AppDesignTokens.derive(
    isDark: isDark,
    baseBackground: bg,
    baseForeground: fg,
    accent: _resolveUiAccentForScheme(active),
    sidebarBackground: active.toolbarBackground,
  );
  return _assembleDesktopTheme(
    tokens: tokens,
    terminalScheme: active,
    selectionColor: active.selection ?? tokens.accentSubtle,
  );
}

ThemeData _assembleDesktopTheme({
  required AppDesignTokens tokens,
  required TerminalColorScheme terminalScheme,
  required Color selectionColor,
}) {
  final isDark = tokens.isDark;
  final brightness = isDark ? Brightness.dark : Brightness.light;
  final tooltipBg = isDark ? tokens.bgElevated : tokens.textPrimary;
  final tooltipFg = isDark ? tokens.textPrimary : tokens.bgPanel;

  final colorScheme =
      ColorScheme.fromSeed(
        seedColor: tokens.accentPrimary,
        brightness: brightness,
      ).copyWith(
        primary: tokens.accentPrimary,
        onPrimary: tokens.accentFg,
        secondary: tokens.accentPrimary,
        onSecondary: tokens.accentFg,
        tertiary: tokens.statusSuccess,
        error: tokens.statusError,
        primaryContainer: tokens.accentSubtle,
        onPrimaryContainer: tokens.accentPrimary,
        secondaryContainer: tokens.accentSubtle,
        onSecondaryContainer: tokens.accentPrimary,
        surface: tokens.bgPanel,
        surfaceContainerLowest: tokens.bgElevated,
        surfaceContainerLow: tokens.bgSidebar,
        surfaceContainer: tokens.bgCanvas,
        surfaceContainerHigh: Color.alphaBlend(tokens.bgHover, tokens.bgPanel),
        surfaceContainerHighest: Color.alphaBlend(
          tokens.bgActive,
          tokens.bgPanel,
        ),
        onSurface: tokens.textPrimary,
        onSurfaceVariant: tokens.textSecondary,
        outline: tokens.borderDefault,
        outlineVariant: tokens.borderSubtle,
      );

  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: AppRadius.mdBorder,
        borderSide: BorderSide(color: color, width: width),
      );

  final input = InputDecorationTheme(
    filled: true,
    fillColor: WidgetStateColor.resolveWith(
      (states) => states.contains(WidgetState.disabled)
          ? tokens.bgCanvas
          : tokens.bgInput,
    ),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.s8,
      vertical: 6,
    ),
    border: border(tokens.borderDefault),
    enabledBorder: border(tokens.borderDefault),
    focusedBorder: border(tokens.accentPrimary, 1.5),
    disabledBorder: border(tokens.borderSubtle),
    errorBorder: border(tokens.statusError),
    focusedErrorBorder: border(tokens.statusError, 1.5),
    hintStyle: TextStyle(
      fontSize: TraeWorkFontSizes.bodyMd,
      color: tokens.textMuted,
    ),
    labelStyle: TextStyle(
      fontSize: TraeWorkFontSizes.bodyMd,
      color: tokens.textSecondary,
    ),
    errorStyle: TextStyle(
      fontSize: TraeWorkFontSizes.bodySm,
      color: tokens.statusError,
    ),
    errorMaxLines: 3,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    extensions: [TerminalThemeExtension(terminalScheme), tokens],
    fontFamily: 'MiSans',
    fontFamilyFallback: const ['Microsoft YaHei', 'Segoe UI'],
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    scaffoldBackgroundColor: tokens.bgPanel,
    splashFactory: NoSplash.splashFactory,
    textTheme: TextTheme(
      bodyLarge: TextStyle(
        fontSize: TraeWorkFontSizes.bodyBase,
        color: tokens.textPrimary,
      ),
      bodyMedium: TextStyle(
        fontSize: TraeWorkFontSizes.bodyMd,
        color: tokens.textPrimary,
      ),
      bodySmall: TextStyle(
        fontSize: TraeWorkFontSizes.bodySm,
        color: tokens.textSecondary,
      ),
      titleLarge: TextStyle(
        fontSize: TraeWorkFontSizes.headingSm,
        fontWeight: FontWeight.w600,
        color: tokens.textPrimary,
      ),
      titleMedium: TextStyle(
        fontSize: TraeWorkFontSizes.headingXs,
        fontWeight: FontWeight.w600,
        color: tokens.textPrimary,
      ),
      titleSmall: TextStyle(
        fontSize: TraeWorkFontSizes.heading2xs,
        fontWeight: FontWeight.w600,
        color: tokens.textPrimary,
      ),
      labelLarge: TextStyle(
        fontSize: TraeWorkFontSizes.bodyMd,
        fontWeight: FontWeight.w500,
        color: tokens.textPrimary,
      ),
      labelMedium: TextStyle(
        fontSize: TraeWorkFontSizes.bodySm,
        fontWeight: FontWeight.w500,
        color: tokens.textSecondary,
      ),
      labelSmall: TextStyle(
        fontSize: TraeWorkFontSizes.bodyXs,
        color: tokens.textSecondary,
      ),
      headlineSmall: TextStyle(
        fontSize: TraeWorkFontSizes.headingMd,
        fontWeight: FontWeight.w600,
        color: tokens.textPrimary,
      ),
    ),
    iconTheme: IconThemeData(size: 16, color: tokens.textSecondary),
    inputDecorationTheme: input,
    dropdownMenuTheme: DropdownMenuThemeData(inputDecorationTheme: input),
    filledButtonTheme: FilledButtonThemeData(
      style: desktopActionStyle(
        DesktopActionKind.primary,
        colors: colorScheme,
        tokens: tokens,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: desktopActionStyle(
        DesktopActionKind.primary,
        colors: colorScheme,
        tokens: tokens,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: desktopActionStyle(
        DesktopActionKind.secondary,
        colors: colorScheme,
        tokens: tokens,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style:
          desktopActionStyle(
            DesktopActionKind.text,
            colors: colorScheme,
            tokens: tokens,
          ).copyWith(
            // 避免桌面文本选择右键菜单（DesktopTextSelectionToolbarButton 最小高度 36）
            // 与全局最大高度 28 合并后触发非规范化 BoxConstraints 异常。
            maximumSize: const WidgetStatePropertyAll(Size.infinite),
          ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style:
          desktopActionStyle(
            DesktopActionKind.icon,
            colors: colorScheme,
            tokens: tokens,
          ).copyWith(
            minimumSize: const WidgetStatePropertyAll(
              Size(AppControlHeight.md, AppControlHeight.md),
            ),
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: desktopActionStyle(
        DesktopActionKind.secondary,
        colors: colorScheme,
        tokens: tokens,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: tokens.bgControl,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgBorder,
        side: BorderSide(color: tokens.borderSubtle),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.bgElevated,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgBorder,
        side: BorderSide(color: tokens.borderDefault),
      ),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
        backgroundColor: WidgetStatePropertyAll(tokens.bgElevated),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: WidgetStatePropertyAll(BorderSide(color: tokens.borderDefault)),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
        ),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
        ),
        side: const WidgetStatePropertyAll(BorderSide.none),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? tokens.textDisabled
              : tokens.textPrimary,
        ),
        iconColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? tokens.textDisabled
              : tokens.textSecondary,
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) return tokens.bgActive;
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.focused)) {
            return tokens.bgHover;
          }
          return Colors.transparent;
        }),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return tokens.bgCanvas;
        if (states.contains(WidgetState.selected)) return tokens.accentFill;
        return tokens.bgInput;
      }),
      checkColor: WidgetStatePropertyAll(tokens.accentFillFg),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return BorderSide(color: tokens.borderSubtle, width: 1.2);
        }
        if (states.contains(WidgetState.selected)) {
          return BorderSide(color: tokens.accentFill, width: 1.2);
        }
        return BorderSide(color: tokens.borderStrong, width: 1.2);
      }),
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.smBorder),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) return tokens.textDisabled;
        if (states.contains(WidgetState.selected)) return tokens.accentFill;
        return tokens.borderStrong;
      }),
    ),
    listTileTheme: ListTileThemeData(
      textColor: tokens.textPrimary,
      iconColor: tokens.textSecondary,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: tokens.bgElevated,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      menuPadding: const EdgeInsets.all(4),
      textStyle: TextStyle(
        fontFamily: 'MiSans',
        fontSize: TraeWorkFontSizes.bodyMd,
        color: tokens.textPrimary,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgBorder,
        side: BorderSide(color: tokens.borderDefault),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: tokens.borderSubtle,
      thickness: 1,
      space: 1,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? Color.alphaBlend(tokens.bgActive, tokens.bgPanel)
            : states.contains(WidgetState.selected)
            ? tokens.accentFill
            : tokens.borderDefault,
      ),
      thumbColor: WidgetStatePropertyAll(tokens.accentFillFg),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: tokens.accentPrimary,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: tokens.accentPrimary,
      selectionColor: selectionColor,
    ),
    dataTableTheme: const DataTableThemeData(
      headingRowHeight: 36,
      dataRowMinHeight: 36,
      dataRowMaxHeight: 36,
      dividerThickness: 1,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: tokens.bgPanel,
      foregroundColor: tokens.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    tooltipTheme: TooltipThemeData(
      excludeFromSemantics: true,
      waitDuration: const Duration(milliseconds: 500),
      decoration: BoxDecoration(
        color: tooltipBg,
        borderRadius: AppRadius.smBorder,
        border: isDark ? Border.all(color: tokens.borderDefault) : null,
      ),
      textStyle: TextStyle(
        fontFamily: 'MiSans',
        fontSize: TraeWorkFontSizes.bodySm,
        color: tooltipFg,
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
      crossAxisMargin: 2,
      mainAxisMargin: 2,
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.dragged)) {
          return tokens.textPrimary.withValues(alpha: isDark ? 0.55 : 0.45);
        }
        if (states.contains(WidgetState.hovered)) {
          return tokens.textPrimary.withValues(alpha: isDark ? 0.40 : 0.32);
        }
        return tokens.textPrimary.withValues(alpha: isDark ? 0.24 : 0.20);
      }),
    ),
  );
}

/// 图标动作必须提供名称；忙碌时替代图标并阻止重复提交。
class DesktopAction extends StatelessWidget {
  const DesktopAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.kind = DesktopActionKind.secondary,
    this.inline = false,
    this.busy = false,
    this.selected = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final DesktopActionKind kind;
  final bool inline, busy, selected;
  @override
  Widget build(BuildContext context) {
    final height = inline ? AppControlHeight.sm : AppControlHeight.md;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (busy)
          const SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          )
        else if (icon != null)
          Icon(icon, size: 14),
        if (kind != DesktopActionKind.icon) ...[
          if (icon != null || busy) const SizedBox(width: 6),
          Text(label),
        ],
      ],
    );
    return Semantics(
      container: true,
      label: label,
      button: true,
      selected: selected,
      enabled: !busy && onPressed != null,
      child: Tooltip(
        message: busy ? '$label：正在处理' : label,
        excludeFromSemantics: true,
        child: SizedBox(
          height: height,
          width: kind == DesktopActionKind.icon ? height : null,
          child: TextButton(
            onPressed: busy ? null : onPressed,
            statesController: null,
            style: desktopActionStyle(
              kind,
              inline: inline,
              selected: selected,
              colors: Theme.of(context).colorScheme,
              tokens: context.tokens,
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}
