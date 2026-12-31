part of 'app_settings_dialog.dart';

class _General extends StatelessWidget {
  const _General(this.localeController);
  final AppLocaleController localeController;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: localeController,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          _Group(l10n.settingsGeneralGroupLanguage, [
            _SettingRow(
              l10n.settingsGeneralLanguageTitle,
              FluentSegmentedControl<AppLanguagePreference>(
                key: const ValueKey('settings-language-selector'),
                items: [
                  (
                    value: AppLanguagePreference.system,
                    label: l10n.settingsLanguageSystem,
                    icon: null,
                  ),
                  (
                    value: AppLanguagePreference.zh,
                    label: l10n.settingsLanguageZh,
                    icon: null,
                  ),
                  (
                    value: AppLanguagePreference.en,
                    label: l10n.settingsLanguageEn,
                    icon: null,
                  ),
                ],
                selected: localeController.preference,
                onChanged: localeController.setPreference,
              ),
              detail: l10n.settingsGeneralLanguageDetail,
            ),
          ]),
        ],
      ),
    );
  }
}
