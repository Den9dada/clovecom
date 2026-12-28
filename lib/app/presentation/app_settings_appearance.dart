part of 'app_settings_dialog.dart';

class _Appearance extends StatelessWidget {
  const _Appearance(this.theme);
  final FluentThemeController theme;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 20,
    children: [
      _Group('主题', [
        _SettingRow(
          '明暗模式',
          FluentSegmentedControl<FluentThemeMode>(
            items: [
              for (final mode in FluentThemeMode.values)
                (value: mode, label: fluentThemeModeLabel(mode), icon: null),
            ],
            selected: theme.mode,
            onChanged: theme.setMode,
          ),
          detail: '选择系统模式时跟随系统外观',
        ),
        const _SettingRow(
          '主题方案',
          AppThemeMenuButton(),
          detail: '设置浅色、深色方案或管理自定义主题',
        ),
      ]),
    ],
  );
}

class AppThemeMenuButton extends StatefulWidget {
  const AppThemeMenuButton({super.key});

  @override
  State<AppThemeMenuButton> createState() => _AppThemeMenuButtonState();
}

class _AppThemeMenuButtonState extends State<AppThemeMenuButton> {
  static const _themeJsonTypeGroup = XTypeGroup(
    label: 'Winc 主题配置 (JSON)',
    extensions: ['json'],
  );

  Future<void> _importCustomTheme(FluentThemeController appTheme) async {
    try {
      final picked = await openFile(
        acceptedTypeGroups: const [_themeJsonTypeGroup],
      );
      if (picked == null) return;
      final result = await appTheme.importCustomThemeFile(File(picked.path));
      if (!mounted) return;
      if (result.warnings.isNotEmpty) {
        showFluentToast(
          '已导入主题「${result.theme.name}」（${result.warnings.length} 项字段告警）',
          kind: FluentToastKind.warning,
        );
      } else {
        showFluentToast(
          '已导入并应用主题「${result.theme.name}」',
          kind: FluentToastKind.success,
        );
      }
    } catch (error) {
      if (!mounted) return;
      showFluentToast('导入主题失败：$error', kind: FluentToastKind.error);
    }
  }

  Future<void> _exportThemeTemplate(FluentThemeController appTheme) async {
    try {
      final active = appTheme.activeTheme;
      final location = await getSaveLocation(
        suggestedName: '${active.id}-custom.json',
        acceptedTypeGroups: const [_themeJsonTypeGroup],
      );
      if (location == null) return;
      await appTheme.exportThemeTemplate(File(location.path), theme: active);
      if (!mounted) return;
      showFluentToast('已导出主题模板「${active.name}」', kind: FluentToastKind.success);
    } catch (error) {
      if (!mounted) return;
      showFluentToast('导出主题模板失败：$error', kind: FluentToastKind.error);
    }
  }

  Future<void> _openThemesDirectory(FluentThemeController appTheme) async {
    try {
      final dir = await appTheme.ensureThemesDirectory();
      if (Platform.isWindows) {
        await Process.start('explorer', [dir.path]);
      } else if (Platform.isMacOS) {
        await Process.start('open', [dir.path]);
      } else if (Platform.isLinux) {
        await Process.start('xdg-open', [dir.path]);
      }
    } catch (error) {
      if (!mounted) return;
      showFluentToast('打开主题目录失败：$error', kind: FluentToastKind.error);
    }
  }

  Future<void> _reloadCustomThemes(FluentThemeController appTheme) async {
    final warnings = await appTheme.reloadCustomThemes();
    if (!mounted) return;
    if (warnings.isNotEmpty) {
      showFluentToast(
        '主题已刷新，但有 ${warnings.length} 项告警：${warnings.first}',
        kind: FluentToastKind.warning,
      );
    } else {
      showFluentToast('自定义主题列表已刷新', kind: FluentToastKind.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appTheme = FluentThemeScope.maybeOf(context);
    if (appTheme == null) return const SizedBox.shrink();
    final tokens = context.tokens;
    return FluentMenuButton<String>(
      key: const ValueKey('app-theme-button'),
      alignEnd: true,
      minWidth: 188,
      tooltip: '外观：${appTheme.activeTheme.name}（${appTheme.modeLabel}）',
      entriesBuilder: () => buildFluentThemeMenuEntries(
        mode: appTheme.mode,
        lightThemeId: appTheme.lightTheme.id,
        darkThemeId: appTheme.darkTheme.id,
        lightThemes: appTheme.themesForBrightness(dark: false),
        darkThemes: appTheme.themesForBrightness(dark: true),
        onModeChanged: appTheme.setMode,
        onLightThemeChanged: appTheme.setLightTheme,
        onDarkThemeChanged: appTheme.setDarkTheme,
        onImportTheme: () => _importCustomTheme(appTheme),
        onExportTemplate: () => _exportThemeTemplate(appTheme),
        onOpenThemesDir: () => _openThemesDirectory(appTheme),
        onReloadThemes: () => _reloadCustomThemes(appTheme),
      ),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 210),
        height: FluentControlHeight.md,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: tokens.bgInput,
          border: Border.all(color: tokens.borderDefault),
          borderRadius: FluentRadius.controlBorder,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            FluentThemeColorSwatch(theme: appTheme.activeTheme),
            Flexible(
              child: Text(
                appTheme.activeTheme.name,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              FluentAppIcons.chevronDown,
              size: 14,
              color: tokens.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
