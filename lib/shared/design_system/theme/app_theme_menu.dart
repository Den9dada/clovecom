import 'package:material_ui/material_ui.dart';

import 'app_design_tokens.dart';
import 'app_theme_controller.dart';
import 'terminal_color_schemes.dart';
import 'winc_themes.dart';

/// 构建 Winc 风格外观菜单：
/// - 顶部：明暗模式（系统 / 浅色 / 深色）
/// - 中部：浅色主题与深色主题独立子菜单（按系列分组并附三色块预览）
/// - 底部：自定义主题导入、模板导出、打开目录与刷新入口
List<Widget> buildThemeMenuChildren({
  required ThemeMode mode,
  required String lightThemeId,
  required String darkThemeId,
  required List<WincThemeDefinition> lightThemes,
  required List<WincThemeDefinition> darkThemes,
  required ValueChanged<ThemeMode> onModeChanged,
  required ValueChanged<String> onLightThemeChanged,
  required ValueChanged<String> onDarkThemeChanged,
  VoidCallback? onImportTheme,
  VoidCallback? onExportTemplate,
  VoidCallback? onOpenThemesDir,
  VoidCallback? onReloadThemes,
}) {
  final compactItemStyle = ButtonStyle(
    padding: const WidgetStatePropertyAll(
      EdgeInsetsDirectional.fromSTEB(10, 0, 10, 0),
    ),
    minimumSize: const WidgetStatePropertyAll(Size(0, 30)),
    maximumSize: const WidgetStatePropertyAll(Size(double.infinity, 30)),
    visualDensity: VisualDensity.compact,
    shape: const WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
    ),
    side: const WidgetStatePropertyAll(BorderSide.none),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
  );
  const compactMenuStyle = MenuStyle(
    padding: WidgetStatePropertyAll(EdgeInsets.all(4)),
  );

  Widget modeItem(ThemeMode option) {
    final selected = option == mode;
    return _SelectableThemeMenuItem(
      itemKey: ValueKey('theme-mode-${option.name}'),
      selected: selected,
      onPressed: () => onModeChanged(option),
      child: Text(themeModeLabel(option)),
    );
  }

  List<Widget> buildGroupedThemeItems({
    required List<WincThemeDefinition> themes,
    required String selectedId,
    required ValueChanged<String> onSelected,
    required String keyPrefix,
  }) {
    final grouped = <WincThemeSeries, List<WincThemeDefinition>>{};
    for (final theme in themes) {
      grouped.putIfAbsent(theme.series, () => []).add(theme);
    }

    final items = <Widget>[];
    const order = [
      WincThemeSeries.winc,
      WincThemeSeries.classic,
      WincThemeSeries.veil,
      WincThemeSeries.custom,
    ];
    for (final series in order) {
      final list = grouped[series];
      if (list == null || list.isEmpty) continue;
      if (items.isNotEmpty) {
        items.add(const ExcludeSemantics(child: Divider(height: 6)));
      }
      items.add(_ThemeMenuSectionHeader(label: series.label));
      for (final theme in list) {
        final selected = theme.id == selectedId;
        items.add(
          _SelectableThemeMenuItem(
            itemKey: ValueKey('$keyPrefix-${theme.id}'),
            selected: selected,
            leadingIcon: ThemeColorSwatch(theme: theme),
            onPressed: () => onSelected(theme.id),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(theme.name),
                if (theme.isCustom) ...[
                  const SizedBox(width: 6),
                  const _CustomThemeBadge(),
                ],
              ],
            ),
          ),
        );
      }
    }
    return items;
  }

  final hasCustomActions =
      onImportTheme != null ||
      onExportTemplate != null ||
      onOpenThemesDir != null ||
      onReloadThemes != null;

  return [
    ExcludeSemantics(
      child: SubmenuButton(
        key: const ValueKey('theme-mode-submenu'),
        style: compactItemStyle,
        menuStyle: compactMenuStyle,
        leadingIcon: const Icon(Icons.contrast, size: 16),
        menuChildren: [
          modeItem(ThemeMode.system),
          modeItem(ThemeMode.light),
          modeItem(ThemeMode.dark),
        ],
        child: const Text('明暗模式'),
      ),
    ),
    ExcludeSemantics(
      child: SubmenuButton(
        key: const ValueKey('theme-light-submenu'),
        style: compactItemStyle,
        menuStyle: compactMenuStyle,
        leadingIcon: const Icon(Icons.light_mode_outlined, size: 16),
        menuChildren: buildGroupedThemeItems(
          themes: lightThemes,
          selectedId: lightThemeId,
          onSelected: onLightThemeChanged,
          keyPrefix: 'theme-light',
        ),
        child: const Text('浅色主题'),
      ),
    ),
    ExcludeSemantics(
      child: SubmenuButton(
        key: const ValueKey('theme-dark-submenu'),
        style: compactItemStyle,
        menuStyle: compactMenuStyle,
        leadingIcon: const Icon(Icons.dark_mode_outlined, size: 16),
        menuChildren: buildGroupedThemeItems(
          themes: darkThemes,
          selectedId: darkThemeId,
          onSelected: onDarkThemeChanged,
          keyPrefix: 'theme-dark',
        ),
        child: const Text('深色主题'),
      ),
    ),
    if (hasCustomActions) const ExcludeSemantics(child: Divider(height: 6)),
    if (onImportTheme != null)
      ExcludeSemantics(
        child: MenuItemButton(
          key: const ValueKey('theme-action-import'),
          requestFocusOnHover: false,
          style: compactItemStyle,
          leadingIcon: const Icon(Icons.file_upload_outlined, size: 16),
          onPressed: onImportTheme,
          child: const Text('导入主题 JSON…'),
        ),
      ),
    if (onExportTemplate != null)
      ExcludeSemantics(
        child: MenuItemButton(
          key: const ValueKey('theme-action-export'),
          requestFocusOnHover: false,
          style: compactItemStyle,
          leadingIcon: const Icon(Icons.file_download_outlined, size: 16),
          onPressed: onExportTemplate,
          child: const Text('导出当前主题模板…'),
        ),
      ),
    if (onOpenThemesDir != null)
      ExcludeSemantics(
        child: MenuItemButton(
          key: const ValueKey('theme-action-open-dir'),
          requestFocusOnHover: false,
          style: compactItemStyle,
          leadingIcon: const Icon(Icons.folder_open_outlined, size: 16),
          onPressed: onOpenThemesDir,
          child: const Text('打开主题目录'),
        ),
      ),
    if (onReloadThemes != null)
      ExcludeSemantics(
        child: MenuItemButton(
          key: const ValueKey('theme-action-reload'),
          requestFocusOnHover: false,
          style: compactItemStyle,
          leadingIcon: const Icon(Icons.refresh, size: 16),
          onPressed: onReloadThemes,
          child: const Text('刷新自定义主题'),
        ),
      ),
  ];
}

class _SelectableThemeMenuItem extends StatelessWidget {
  const _SelectableThemeMenuItem({
    required this.itemKey,
    required this.selected,
    required this.onPressed,
    required this.child,
    this.leadingIcon,
  });

  final Key itemKey;
  final bool selected;
  final VoidCallback onPressed;
  final Widget child;
  final Widget? leadingIcon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ExcludeSemantics(
      child: MenuItemButton(
        key: itemKey,
        requestFocusOnHover: false,
        onPressed: onPressed,
        leadingIcon: leadingIcon,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(
            EdgeInsetsDirectional.fromSTEB(10, 0, 12, 0),
          ),
          minimumSize: const WidgetStatePropertyAll(Size(0, 30)),
          maximumSize: const WidgetStatePropertyAll(Size(double.infinity, 30)),
          visualDensity: VisualDensity.compact,
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
          ),
          side: const WidgetStatePropertyAll(BorderSide.none),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          foregroundColor: WidgetStatePropertyAll(
            selected ? tokens.accentPrimary : tokens.textPrimary,
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (selected) {
              if (states.contains(WidgetState.pressed) ||
                  states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused)) {
                return tokens.accentPrimary.withValues(
                  alpha: tokens.isDark ? 0.22 : 0.18,
                );
              }
              return tokens.accentSubtle;
            }
            if (states.contains(WidgetState.pressed)) return tokens.bgActive;
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)) {
              return tokens.bgHover;
            }
            return Colors.transparent;
          }),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(
            color: selected ? tokens.accentPrimary : tokens.textPrimary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _ThemeMenuSectionHeader extends StatelessWidget {
  const _ThemeMenuSectionHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
        child: Text(
          label,
          style: TextStyle(
            fontSize: TraeWorkFontSizes.bodySm,
            fontWeight: FontWeight.w600,
            color: tokens.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _CustomThemeBadge extends StatelessWidget {
  const _CustomThemeBadge();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: tokens.accentSubtle,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: tokens.accentBorder, width: 0.75),
      ),
      child: Text(
        '自定义',
        style: TextStyle(
          fontSize: TraeWorkFontSizes.bodyXs,
          color: tokens.accentPrimary,
          height: 1.2,
        ),
      ),
    );
  }
}

/// 主题配色预览色块（展示卡片底色、强调色、关键字色与字符串色）。
class ThemeColorSwatch extends StatelessWidget {
  const ThemeColorSwatch({super.key, this.theme, this.scheme})
    : assert(theme != null || scheme != null, '必须提供 theme 或 scheme');

  final WincThemeDefinition? theme;
  final TerminalColorScheme? scheme;

  @override
  Widget build(BuildContext context) {
    final bg =
        theme?.tokens.card ??
        scheme?.background ??
        Theme.of(context).colorScheme.surface;
    final dot1 = theme?.tokens.accent ?? scheme!.rx;
    final dot2 = theme?.tokens.syntax[1] ?? scheme!.tx;
    final dot3 = theme?.tokens.syntax[3];
    final border = Theme.of(context).colorScheme.outlineVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _dot(dot1),
          const SizedBox(width: 3),
          _dot(dot2),
          if (dot3 != null) ...[
            const SizedBox(width: 3),
            _dot(dot3),
          ],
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
