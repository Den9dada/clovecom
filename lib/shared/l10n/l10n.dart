import 'package:flutter/widgets.dart';

import '../../l10n/generated/app_localizations.dart';
import '../../l10n/generated/app_localizations_zh.dart';

export '../../l10n/generated/app_localizations.dart';
export 'app_locale_controller.dart';
export 'core_l10n.dart';

/// 供无 [BuildContext] 的应用层 ViewModel / Controller / Service 访问当前语言文案。
///
/// 由 [FluentApp] 在构建时自动同步；独立单测默认回退至简体中文。
abstract final class AppL10n {
  static AppLocalizations _current = AppLocalizationsZh();

  static AppLocalizations get current => _current;
  static bool get isZh => _current.localeName == 'zh';

  static void update(AppLocalizations l10n) {
    _current = l10n;
  }
}

extension AppL10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
