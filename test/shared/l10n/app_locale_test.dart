import 'dart:io';

import 'package:clovecom/app/presentation/app_settings_dialog.dart';
import 'package:clovecom/features/ch34x/domain/i2c_register_map.dart';
import 'package:clovecom/features/ch34x/presentation/widgets/i2c_chip_config_card.dart';
import 'package:clovecom/features/ch34x/presentation/widgets/i2c_new_register_tab.dart';
import 'package:clovecom/features/ch34x/presentation/widgets/i2c_operation_bar.dart';
import 'package:clovecom/features/lua/presentation/lua_api_panel.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:clovecom/shared/l10n/l10n.dart';
import 'package:clovecom_core/clovecom_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppLocaleController & Preferences', () {
    test('resolveLocale matches zh and falls back to en', () {
      expect(
        AppLocaleController.resolveLocale(
          const Locale('zh', 'CN'),
          AppLocalizations.supportedLocales,
        ),
        const Locale('zh'),
      );
      expect(
        AppLocaleController.resolveLocale(
          const Locale('zh', 'TW'),
          AppLocalizations.supportedLocales,
        ),
        const Locale('zh'),
      );
      expect(
        AppLocaleController.resolveLocale(
          const Locale('en', 'US'),
          AppLocalizations.supportedLocales,
        ),
        const Locale('en'),
      );
      expect(
        AppLocaleController.resolveLocale(
          const Locale('ja', 'JP'),
          AppLocalizations.supportedLocales,
        ),
        const Locale('en'),
      );
      expect(
        AppLocaleController.resolveLocale(
          null,
          AppLocalizations.supportedLocales,
        ),
        const Locale('en'),
      );
    });

    test('persists and reloads preference from app_locale.json', () async {
      final dir = await Directory.systemTemp.createTemp('clovecom_locale_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/app_locale.json');

      final controller = AppLocaleController(resolveFile: () async => file);
      expect(controller.preference, AppLanguagePreference.system);

      controller.setPreference(AppLanguagePreference.en);
      await controller.flush();
      expect(await file.exists(), isTrue);

      final reloaded = AppLocaleController(resolveFile: () async => file);
      await reloaded.load();
      expect(reloaded.preference, AppLanguagePreference.en);
      expect(reloaded.effectiveLocale, const Locale('en'));

      controller.dispose();
      reloaded.dispose();
    });

    test('falls back to system on corrupted file', () async {
      final dir = await Directory.systemTemp.createTemp('clovecom_locale_bad_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/app_locale.json');
      await file.writeAsString('{not valid json');

      final prefs = AppLocalePreferences(file);
      expect(await prefs.load(), AppLanguagePreference.system);
    });
  });

  group('Core l10n mapping', () {
    test('maps core enums and errors in zh and en', () async {
      final zh = await AppLocalizations.delegate.load(const Locale('zh'));
      final en = await AppLocalizations.delegate.load(const Locale('en'));

      expect(RttBackendKind.jlinkDll.localizedLabel(zh), 'J-Link DLL 直连');
      expect(RttBackendKind.jlinkDll.localizedLabel(en), 'J-Link DLL (Direct)');

      expect(LuaScriptCategory.interaction.localizedLabel(zh), '交互协议');
      expect(
        LuaScriptCategory.interaction.localizedLabel(en),
        'Interactive Protocol',
      );

      const err = CoreLocalizedException(
        CoreMessage(
          CoreMessageCodes.connectionNameEmpty,
          fallback: '连接名称不能为空',
        ),
      );
      expect(localizeCoreErrorWith(zh, err), '连接名称不能为空');
      expect(localizeCoreErrorWith(en, err), 'Connection name cannot be empty');
    });
  });

  group('UI live language switching', () {
    testWidgets('switching language in General settings updates UI live', (
      tester,
    ) async {
      final controller = AppLocaleController(
        initialPreference: AppLanguagePreference.zh,
        resolveFile: () async =>
            File('${Directory.systemTemp.path}/clovecom_test_unused.json'),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        AppLocaleScope(
          controller: controller,
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => FluentApp(
              locale: controller.effectiveLocale,
              localeResolutionCallback: AppLocaleController.resolveLocale,
              home: const Center(child: AppSettingsButton()),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('设置'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('app-settings-button')));
      await tester.pump(const Duration(milliseconds: 200));

      await tester.tap(find.byKey(const ValueKey('settings-nav-general')));
      await tester.pump();
      expect(find.text('界面语言'), findsOneWidget);

      await tester.tap(find.text('English'));
      await tester.pump();
      await tester.pump();

      expect(find.text('Display language'), findsOneWidget);
      expect(find.text('Settings'), findsWidgets);
    });

    testWidgets('LuaApiPanel loads Chinese and English docs by locale', (
      tester,
    ) async {
      final locale = ValueNotifier<Locale>(const Locale('zh'));
      addTearDown(locale.dispose);

      await tester.pumpWidget(
        ValueListenableBuilder<Locale>(
          valueListenable: locale,
          builder: (context, currentLocale, _) => FluentApp(
            locale: currentLocale,
            home: SizedBox(
              width: 800,
              height: 600,
              child: LuaApiPanel(onClose: () {}, onResize: (_) {}),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Lua 文档'), findsOneWidget);
      expect(find.text('API 参考'), findsOneWidget);

      locale.value = const Locale('en');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Lua Docs'), findsOneWidget);
      expect(find.text('API Reference'), findsOneWidget);
    });

    testWidgets('English layout renders CH34x panels without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const FluentApp(locale: Locale('en'), home: I2cNewRegisterTab()),
      );
      await tester.pump();
      expect(find.text('Chip Configuration'), findsOneWidget);
      expect(find.text('Export Excel'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        FluentApp(
          locale: const Locale('en'),
          home: SizedBox(
            width: 260,
            child: Column(
              children: [
                I2cChipConfigCard(
                  config: I2cChipConfig(
                    moduleName: 'Demo',
                    version: 'V1.0',
                    interfaceType: 'I2C',
                    speed: 400,
                    deviceAddress: 0x50,
                    baseAddress: 0x0,
                  ),
                  registerCount: 12,
                ),
                I2cOperationBar(
                  isBusy: false,
                  hasMap: true,
                  onReadAll: () {},
                  onWriteAll: () {},
                  onExport: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Device Addr'), findsOneWidget);
      expect(find.text('Read All'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
