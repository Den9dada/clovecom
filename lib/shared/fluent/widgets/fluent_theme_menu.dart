/// Winc 主题外观 Fluent 2 菜单构建器（纯 `FluentMenuEntry`，无 Material 依赖）。
library;

import 'package:flutter/widgets.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../theme/fluent_icons.dart';
import '../theme/fluent_theme.dart';
import '../theme/fluent_tokens.dart';
import '../theme/winc_themes.dart';
import 'fluent_controls.dart';
import 'fluent_flyout.dart';

/// 构建 Winc 外观切换菜单项列表。
List<FluentMenuEntry<String>> buildFluentThemeMenuEntries({
  AppLocalizations? l10n,
  required FluentThemeMode mode,
  required String lightThemeId,
  required String darkThemeId,
  required List<WincThemeDefinition> lightThemes,
  required List<WincThemeDefinition> darkThemes,
  required ValueChanged<FluentThemeMode> onModeChanged,
  required ValueChanged<String> onLightThemeChanged,
  required ValueChanged<String> onDarkThemeChanged,
  VoidCallback? onImportTheme,
  VoidCallback? onExportTemplate,
  VoidCallback? onOpenThemesDir,
  VoidCallback? onReloadThemes,
}) {
  List<FluentMenuEntry<String>> buildGroupedEntries({
    required List<WincThemeDefinition> themes,
    required String selectedId,
    required ValueChanged<String> onSelected,
    required String keyPrefix,
  }) {
    final grouped = <WincThemeSeries, List<WincThemeDefinition>>{};
    for (final theme in themes) {
      grouped.putIfAbsent(theme.series, () => []).add(theme);
    }

    final result = <FluentMenuEntry<String>>[];
    const order = [
      WincThemeSeries.winc,
      WincThemeSeries.classic,
      WincThemeSeries.veil,
      WincThemeSeries.custom,
    ];
    for (final series in order) {
      final list = grouped[series];
      if (list == null || list.isEmpty) continue;
      if (result.isNotEmpty) result.add(const FluentMenuDivider());
      result.add(FluentMenuHeader(series.label));
      for (final theme in list) {
        result.add(
          FluentMenuItem<String>(
            key: ValueKey('$keyPrefix-${theme.id}'),
            label: theme.name,
            value: '$keyPrefix:${theme.id}',
            selected: theme.id == selectedId,
            leading: FluentThemeColorSwatch(theme: theme),
            trailing: theme.isCustom
                ? FluentTag(
                    label: l10n?.themeCustomTag ?? '自定义',
                    variant: FluentTagVariant.brand,
                  )
                : null,
            onTap: () => onSelected(theme.id),
          ),
        );
      }
    }
    return result;
  }

  final hasCustomActions =
      onImportTheme != null ||
      onExportTemplate != null ||
      onOpenThemesDir != null ||
      onReloadThemes != null;

  String modeLabel(FluentThemeMode option) {
    if (l10n == null) return fluentThemeModeLabel(option);
    return switch (option) {
      FluentThemeMode.system => l10n.themeModeSystem,
      FluentThemeMode.light => l10n.themeModeLight,
      FluentThemeMode.dark => l10n.themeModeDark,
    };
  }

  return [
    FluentMenuSubmenu<String>(
      key: const ValueKey('theme-mode-submenu'),
      label: l10n?.themeModeTitle ?? '明暗模式',
      icon: FluentAppIcons.themeContrast,
      minWidth: 140,
      children: [
        for (final option in FluentThemeMode.values)
          FluentMenuItem<String>(
            key: ValueKey('theme-mode-${option.name}'),
            label: modeLabel(option),
            value: 'mode:${option.name}',
            selected: option == mode,
            onTap: () => onModeChanged(option),
          ),
      ],
    ),
    FluentMenuSubmenu<String>(
      key: const ValueKey('theme-light-submenu'),
      label: l10n?.themeLightSection ?? '浅色主题',
      icon: FluentAppIcons.lightMode,
      minWidth: 220,
      children: buildGroupedEntries(
        themes: lightThemes,
        selectedId: lightThemeId,
        onSelected: onLightThemeChanged,
        keyPrefix: 'theme-light',
      ),
    ),
    FluentMenuSubmenu<String>(
      key: const ValueKey('theme-dark-submenu'),
      label: l10n?.themeDarkSection ?? '深色主题',
      icon: FluentAppIcons.darkMode,
      minWidth: 220,
      children: buildGroupedEntries(
        themes: darkThemes,
        selectedId: darkThemeId,
        onSelected: onDarkThemeChanged,
        keyPrefix: 'theme-dark',
      ),
    ),
    if (hasCustomActions) const FluentMenuDivider(),
    if (onImportTheme != null)
      FluentMenuItem<String>(
        key: const ValueKey('theme-action-import'),
        label: l10n?.themeImportJson ?? '导入主题 JSON…',
        icon: FluentAppIcons.importFile,
        onTap: onImportTheme,
      ),
    if (onExportTemplate != null)
      FluentMenuItem<String>(
        key: const ValueKey('theme-action-export'),
        label: l10n?.themeExportTemplate ?? '导出当前主题模板…',
        icon: FluentAppIcons.exportFile,
        onTap: onExportTemplate,
      ),
    if (onOpenThemesDir != null)
      FluentMenuItem<String>(
        key: const ValueKey('theme-action-open-dir'),
        label: l10n?.themeOpenDir ?? '打开主题目录',
        icon: FluentAppIcons.folderOpen,
        onTap: onOpenThemesDir,
      ),
    if (onReloadThemes != null)
      FluentMenuItem<String>(
        key: const ValueKey('theme-action-reload'),
        label: l10n?.themeReloadCustom ?? '刷新自定义主题',
        icon: FluentAppIcons.refresh,
        onTap: onReloadThemes,
      ),
  ];
}

/// 主题配色预览色标（卡片底色 + 强调色 / 关键字色 / 字符串色三枚语义圆点）。
class FluentThemeColorSwatch extends StatelessWidget {
  const FluentThemeColorSwatch({super.key, required this.theme});

  final WincThemeDefinition theme;

  @override
  Widget build(BuildContext context) {
    final t = theme.tokens;
    final tokens = context.fluentTokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: FluentRadius.smBorder,
        border: Border.all(color: tokens.borderDefault, width: 0.75),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _dot(t.accent),
          const SizedBox(width: 3),
          _dot(t.syntax[1]),
          const SizedBox(width: 3),
          _dot(t.syntax[3]),
        ],
      ),
    );
  }

  Widget _dot(Color color) => Container(
    width: 6,
    height: 6,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
