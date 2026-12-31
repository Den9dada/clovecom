part of 'app_settings_dialog.dart';

String _localizedThemeModeLabel(AppLocalizations l10n, FluentThemeMode mode) =>
    switch (mode) {
      FluentThemeMode.system => l10n.themeModeSystem,
      FluentThemeMode.light => l10n.themeModeLight,
      FluentThemeMode.dark => l10n.themeModeDark,
    };

class _Appearance extends StatelessWidget {
  const _Appearance(this.theme);
  final FluentThemeController theme;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        _Group(l10n.themeGroupTitle, [
          _SettingRow(
            l10n.themeModeTitle,
            FluentSegmentedControl<FluentThemeMode>(
              items: [
                for (final mode in FluentThemeMode.values)
                  (
                    value: mode,
                    label: _localizedThemeModeLabel(l10n, mode),
                    icon: null,
                  ),
              ],
              selected: theme.mode,
              onChanged: theme.setMode,
            ),
            detail: l10n.themeModeDetail,
          ),
          _SettingRow(
            l10n.themeSchemeTitle,
            const AppThemeMenuButton(),
            detail: l10n.themeSchemeDetail,
          ),
        ]),
      ],
    );
  }
}

class AppThemeMenuButton extends StatefulWidget {
  const AppThemeMenuButton({super.key});

  @override
  State<AppThemeMenuButton> createState() => _AppThemeMenuButtonState();
}

class _AppThemeMenuButtonState extends State<AppThemeMenuButton> {
  XTypeGroup _themeJsonTypeGroup(AppLocalizations l10n) => XTypeGroup(
    label: l10n.themeFileGroupLabel,
    extensions: const ['json'],
  );

  Future<void> _importCustomTheme(FluentThemeController appTheme) async {
    final l10n = context.l10n;
    try {
      final picked = await openFile(
        acceptedTypeGroups: [_themeJsonTypeGroup(l10n)],
      );
      if (picked == null) return;
      final result = await appTheme.importCustomThemeFile(File(picked.path));
      if (!mounted) return;
      final currentL10n = context.l10n;
      if (result.warnings.isNotEmpty) {
        showFluentToast(
          currentL10n.themeImportedWithWarnings(
            result.theme.name,
            result.warnings.length,
          ),
          kind: FluentToastKind.warning,
        );
      } else {
        showFluentToast(
          currentL10n.themeImportedApplied(result.theme.name),
          kind: FluentToastKind.success,
        );
      }
    } catch (error) {
      if (!mounted) return;
      showFluentToast(
        context.l10n.themeImportFailed(error.toString()),
        kind: FluentToastKind.error,
      );
    }
  }

  Future<void> _exportThemeTemplate(FluentThemeController appTheme) async {
    final l10n = context.l10n;
    try {
      final active = appTheme.activeTheme;
      final location = await getSaveLocation(
        suggestedName: '${active.id}-custom.json',
        acceptedTypeGroups: [_themeJsonTypeGroup(l10n)],
      );
      if (location == null) return;
      await appTheme.exportThemeTemplate(File(location.path), theme: active);
      if (!mounted) return;
      showFluentToast(
        context.l10n.themeExportedTemplate(active.name),
        kind: FluentToastKind.success,
      );
    } catch (error) {
      if (!mounted) return;
      showFluentToast(
        context.l10n.themeExportFailed(error.toString()),
        kind: FluentToastKind.error,
      );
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
      showFluentToast(
        context.l10n.themeOpenDirFailed(error.toString()),
        kind: FluentToastKind.error,
      );
    }
  }

  Future<void> _reloadCustomThemes(FluentThemeController appTheme) async {
    final warnings = await appTheme.reloadCustomThemes();
    if (!mounted) return;
    final l10n = context.l10n;
    if (warnings.isNotEmpty) {
      showFluentToast(
        l10n.themeReloadedWithWarnings(warnings.length, warnings.first),
        kind: FluentToastKind.warning,
      );
    } else {
      showFluentToast(
        l10n.themeReloadedSuccess,
        kind: FluentToastKind.success,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final appTheme = FluentThemeScope.maybeOf(context);
    if (appTheme == null) return const SizedBox.shrink();
    final tokens = context.tokens;
    return FluentMenuButton<String>(
      key: const ValueKey('app-theme-button'),
      alignEnd: true,
      minWidth: 188,
      tooltip: l10n.themeTooltipSummary(
        appTheme.activeTheme.name,
        _localizedThemeModeLabel(l10n, appTheme.mode),
      ),
      entriesBuilder: () => buildFluentThemeMenuEntries(
        l10n: l10n,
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
