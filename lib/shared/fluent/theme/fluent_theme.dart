/// 纯 `flutter/widgets.dart` 的 Fluent 2 主题容器与上下文扩展。
///
/// 零动画切换（满足 ADR-0012 Impeller 零开销切换要求），
/// 按 `wincTheme.cacheKey + micaActive` 缓存，避免重建期间重复计算令牌。
library;

import 'package:flutter/widgets.dart';

import '../../l10n/l10n.dart';
import 'fluent_tokens.dart';
import 'terminal_color_schemes.dart';
import 'winc_themes.dart';

/// 主题明暗模式枚举（取代 Material `ThemeMode`）。
enum FluentThemeMode { system, light, dark }

String fluentThemeModeLabel(FluentThemeMode mode) {
  final isZh = AppL10n.isZh;
  return switch (mode) {
    FluentThemeMode.system => isZh ? '系统' : 'System',
    FluentThemeMode.light => isZh ? '浅色' : 'Light',
    FluentThemeMode.dark => isZh ? '深色' : 'Dark',
  };
}

/// 完整 Fluent 2 主题数据快照。
@immutable
class FluentThemeData {
  const FluentThemeData({
    required this.wincTheme,
    required this.tokens,
    required this.typography,
    required this.terminalScheme,
    required this.selectionColor,
    required this.micaActive,
    this.softwareRendering = false,
  });

  final WincThemeDefinition wincTheme;
  final FluentDesignTokens tokens;
  final FluentTypography typography;
  final TerminalColorScheme terminalScheme;
  final Color selectionColor;
  final bool micaActive;
  final bool softwareRendering;

  bool get isDark => tokens.isDark;
  Brightness get brightness => isDark ? Brightness.dark : Brightness.light;

  static final Map<String, FluentThemeData> _cache = {};

  /// 按 Winc 主题、Mica 与软件渲染状态构造并缓存 [FluentThemeData]。
  factory FluentThemeData.fromWinc(
    WincThemeDefinition theme, {
    bool micaActive = false,
    bool softwareRendering = false,
  }) {
    final key = '${theme.cacheKey}:mica=$micaActive:sw=$softwareRendering';
    return _cache[key] ??= _build(
      theme,
      micaActive: micaActive,
      softwareRendering: softwareRendering,
    );
  }

  static FluentThemeData _build(
    WincThemeDefinition theme, {
    required bool micaActive,
    required bool softwareRendering,
  }) {
    final tokens = FluentDesignTokens.fromWinc(
      theme,
      softwareRendering: softwareRendering,
    );
    return FluentThemeData(
      wincTheme: theme,
      tokens: tokens,
      typography: FluentTypography.fromTokens(tokens),
      terminalScheme: theme.toTerminalColorScheme(),
      selectionColor: theme.tokens.selection,
      micaActive: micaActive,
      softwareRendering: softwareRendering,
    );
  }

  static final FluentThemeData fallbackLight = FluentThemeData.fromWinc(
    defaultWincTheme(dark: false),
  );

  static final FluentThemeData fallbackDark = FluentThemeData.fromWinc(
    defaultWincTheme(dark: true),
  );
}

/// 将 [FluentThemeData] 挂载至 Widget 子树的 `InheritedWidget`。
class FluentTheme extends InheritedWidget {
  const FluentTheme({
    super.key,
    required this.data,
    required super.child,
  });

  final FluentThemeData data;

  static FluentThemeData? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FluentTheme>()?.data;

  static FluentThemeData of(BuildContext context) =>
      maybeOf(context) ?? FluentThemeData.fallbackLight;

  @override
  bool updateShouldNotify(FluentTheme oldWidget) =>
      !identical(oldWidget.data, data) &&
      (oldWidget.data.wincTheme.cacheKey != data.wincTheme.cacheKey ||
          oldWidget.data.micaActive != data.micaActive ||
          oldWidget.data.softwareRendering != data.softwareRendering);
}

/// 便捷访问当前 Fluent 2 主题令牌、排版与终端配色。
extension FluentThemeContext on BuildContext {
  FluentThemeData get fluent => FluentTheme.of(this);
  FluentDesignTokens get fluentTokens => FluentTheme.of(this).tokens;
  FluentDesignTokens get tokens => FluentTheme.of(this).tokens;
  FluentTypography get typography => FluentTheme.of(this).typography;
  TerminalColorScheme get terminalScheme => FluentTheme.of(this).terminalScheme;
  bool get softwareRendering => FluentTheme.of(this).softwareRendering;
}
