import 'dart:async';
import 'dart:io';

import 'package:clovecom/app/application/app_update.dart';
import 'package:clovecom/app/presentation/app_settings_dialog.dart';
import 'package:clovecom/app/presentation/home_view.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/material_ui_finders.dart';

String _feedXml({String version = '1.0.1.2', String tag = 'v1.0.1+2'}) =>
    '''
<?xml version="1.0" encoding="utf-8"?>
<AppInstaller xmlns="http://schemas.microsoft.com/appx/appinstaller/2018"
    Version="$version" Uri="$appUpdateFeedUrl">
  <MainPackage Name="CloveCOM.Desktop" Publisher="CN=CloveCOM" Version="$version"
      ProcessorArchitecture="x64"
      Uri="https://github.com/Den9dada/clovecom/releases/download/$tag/CloveCOM-$version-windows-x64.msix" />
</AppInstaller>
''';

class _FakeUpdateHost implements AppUpdateHost {
  _FakeUpdateHost({this.installed, this.onDownload});

  final InstalledApp? installed;
  final Future<AppUpdatePackage> Function(
    AppUpdateFeed feed,
    bool packaged,
    void Function(AppUpdateProgress)? onProgress,
  )?
  onDownload;
  int launchCount = 0;

  @override
  Future<InstalledApp> installedApp() async {
    if (installed != null) return installed!;
    throw UnimplementedError();
  }

  @override
  Future<void> openInstaller(String xml) async {}

  @override
  Future<AppUpdatePackage> download(
    AppUpdateFeed feed, {
    required bool packaged,
    void Function(AppUpdateProgress)? onProgress,
  }) => onDownload != null
      ? onDownload!(feed, packaged, onProgress)
      : throw UnimplementedError();

  @override
  Future<void> launchInstaller(AppUpdatePackage package) async {
    launchCount++;
  }
}

void main() {
  testWidgets('导航折叠前后右下角均可打开应用设置，主题与更新只在弹窗内显示', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    tester.view.physicalSize = const Size(1200, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final themeController = FluentThemeController(persist: false);
    final updateController = AppUpdateController(
      service: AppUpdateService(
        host: _FakeUpdateHost(),
        loadFeed: () async => null,
      ),
    );
    addTearDown(themeController.dispose);
    addTearDown(updateController.dispose);

    await tester.pumpWidget(
      FluentThemeScope(
        controller: themeController,
        child: FluentApp(
          theme: themeController.buildThemeData(),
          home: HomeView(updateController: updateController),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final navRect = tester.getRect(
      find.byKey(const ValueKey('home-navigation')),
    );
    final contentRect = tester.getRect(
      find.byKey(const ValueKey('home-content')),
    );
    final menuRect = tester.getRect(findMaterialTooltip('收起导航'));
    final settings = find.byKey(const ValueKey('app-settings-button'));
    final settingsRect = tester.getRect(settings);
    expect(find.byKey(const ValueKey('app-theme-button')), findsNothing);
    expect(find.byKey(const ValueKey('app-update-check-button')), findsNothing);
    final minRect = tester.getRect(findMaterialTooltip('最小化'));
    final closeRect = tester.getRect(findMaterialTooltip('关闭'));

    // 左右卡片顶边齐平（右侧内容区已向上扩展至标题栏高度）
    expect(contentRect.top, closeTo(navRect.top, 0.5));

    // 收起导航按钮位于左侧边栏顶部
    expect(menuRect.left, greaterThanOrEqualTo(navRect.left));

    // 窗口三键位于右侧主内容区右上角
    expect(minRect.top, greaterThanOrEqualTo(contentRect.top));
    expect(closeRect.right, lessThanOrEqualTo(contentRect.right));

    // 设置按键位于右下角状态栏
    expect(settingsRect.top, greaterThanOrEqualTo(contentRect.bottom - 1));
    expect(settingsRect.left, greaterThan(1100));

    // 折叠侧边栏后，只显示单个展开导航按键，设置仍可用
    await tester.tap(find.byKey(const ValueKey('sidebar-collapse-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-navigation')), findsNothing);
    expect(find.byKey(const ValueKey('sidebar-expand-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('app-update-check-button')), findsNothing);

    await tester.tap(settings);
    await tester.pumpAndSettle();
    final window = find.byKey(const ValueKey('app-settings-window'));
    expect(window, findsOneWidget);
    expect(find.text('软件更新'), findsOneWidget);
    expect(find.text('更新日志'), findsOneWidget);
    expect(find.text('Den9dada/clovecom'), findsOneWidget);
    final initialSize = tester.getSize(window);
    final expand = find.byKey(const ValueKey('app-settings-expand'));
    await tester.tap(expand);
    await tester.pumpAndSettle();
    expect(tester.getSize(window).width, greaterThan(initialSize.width));
    await tester.tap(expand);
    await tester.pumpAndSettle();
    expect(tester.getSize(window), initialSize);
    await tester.tap(find.byKey(const ValueKey('settings-nav-appearance')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(themeController.mode, FluentThemeMode.dark);
    await tester.tap(find.byKey(const ValueKey('app-settings-close')));
    await tester.pumpAndSettle();
    expect(window, findsNothing);

    // 再次展开侧边栏
    await tester.tap(find.byKey(const ValueKey('sidebar-expand-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-navigation')), findsOneWidget);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('app-update-check-button')),
      findsOneWidget,
    );

    final search = find.descendant(
      of: find.byKey(const ValueKey('settings-search')),
      matching: find.byType(EditableText),
    );
    await tester.enterText(search, '不存在的选项');
    await tester.pumpAndSettle();
    expect(find.text('未找到匹配的设置'), findsOneWidget);
    await tester.enterText(search, '主题');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-nav-about')), findsNothing);
    // 打开设置中的主题菜单，包含「明暗模式」「浅色主题」「深色主题」与自定义主题操作
    await tester.tap(find.byKey(const ValueKey('app-theme-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('theme-mode-submenu')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-light-submenu')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-dark-submenu')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-action-import')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-action-export')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-action-open-dir')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-action-reload')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('theme-mode-submenu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('theme-mode-system')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-mode-light')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-mode-dark')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('theme-light-submenu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('theme-light-winc-day')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('theme-light-winc-paper')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('theme-light-vermilion')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('theme-dark-submenu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('theme-dark-winc-night')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-dark-ember')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-dark-veil-umber')), findsOneWidget);
  });

  testWidgets('窄窗口切换设置分页并清空搜索', (tester) async {
    tester.view.physicalSize = const Size(420, 440);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final theme = FluentThemeController(persist: false);
    addTearDown(theme.dispose);
    await tester.pumpWidget(
      FluentThemeScope(
        controller: theme,
        child: const FluentApp(home: Center(child: AppSettingsButton())),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('app-settings-button')));
    await tester.pumpAndSettle();
    expect(find.text('CloveCOM'), findsOneWidget);
    final search = find.descendant(
      of: find.byKey(const ValueKey('settings-search')),
      matching: find.byType(EditableText),
    );
    await tester.enterText(search, '深色');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('app-theme-button')), findsOneWidget);
    await tester.tap(findMaterialTooltip('清空搜索'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('settings-nav-appearance')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('settings-nav-about')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('设置中可修改检查间隔、检查更新、后台下载并重启安装', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    tester.view.physicalSize = const Size(1200, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final downloadCompleter = Completer<AppUpdatePackage>();
    void Function(AppUpdateProgress)? reportProgress;
    AppUpdateInterval? savedInterval;
    final exited = Completer<void>();

    final host = _FakeUpdateHost(
      installed: InstalledApp(
        version: AppVersion.parse('1.0.0.1'),
        packaged: false,
      ),
      onDownload: (feed, packaged, onProgress) {
        reportProgress = onProgress;
        return downloadCompleter.future;
      },
    );
    final themeController = FluentThemeController(persist: false);
    final updateController = AppUpdateController(
      service: AppUpdateService(host: host, loadFeed: () async => _feedXml()),
      checkInterval: AppUpdateInterval.sixHours,
      saveInterval: (value) async {
        savedInterval = value;
      },
    );
    addTearDown(themeController.dispose);
    addTearDown(updateController.dispose);

    await tester.pumpWidget(
      FluentThemeScope(
        controller: themeController,
        child: FluentApp(
          theme: themeController.buildThemeData(),
          home: Align(
            alignment: Alignment.bottomRight,
            child: AppSettingsButton(
              onExitForUpdate: () async {
                exited.complete();
              },
              updateController: updateController,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final settings = find.byKey(const ValueKey('app-settings-button'));
    final action = find.byKey(const ValueKey('app-update-check-button'));
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.text('版本 1.0.0.1'), findsOneWidget);
    expect(find.text('检查更新'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('app-update-interval')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('每天').last);
    await tester.pumpAndSettle();
    expect(savedInterval, AppUpdateInterval.day);
    expect(updateController.checkInterval, AppUpdateInterval.day);
    final toggle = find.byKey(const ValueKey('app-update-auto'));
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(savedInterval, AppUpdateInterval.disabled);
    expect(find.byKey(const ValueKey('app-update-interval')), findsNothing);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(savedInterval, AppUpdateInterval.day);

    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(updateController.phase, AppUpdatePhase.available);
    expect(find.text('下载更新'), findsOneWidget);
    await tester.tap(action);
    await tester.pump();
    expect(updateController.phase, AppUpdatePhase.downloading);
    reportProgress?.call(const AppUpdateProgress(42, 100));
    await tester.pumpAndSettle();
    expect(find.text('下载 42%'), findsOneWidget);
    expect(
      tester.widget<FluentProgressBar>(find.byType(FluentProgressBar)).value,
      0.42,
    );
    await tester.tap(find.byKey(const ValueKey('app-settings-close')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('app-settings-update-dot')),
      findsOneWidget,
    );

    // 使用临时文件执行真实的安装前校验，安装与退出由测试替身接收。
    final dir = Directory.systemTemp.createTempSync('clovecom-settings-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final bytes = [1, 2, 3];
    final file = File.fromUri(dir.uri.resolve('test-package.bin'))
      ..writeAsBytesSync(bytes);
    downloadCompleter.complete(
      AppUpdatePackage(
        file: file,
        expectedSha256: sha256.convert(bytes).toString(),
        packaged: false,
        version: AppVersion.parse('1.0.1.2'),
      ),
    );
    await tester.pumpAndSettle();
    expect(updateController.phase, AppUpdatePhase.ready);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.text('重启安装'), findsOneWidget);
    await tester.tap(action);
    // 文件 I/O 由系统异步完成，交替推进测试时钟与实际事件循环。
    for (var i = 0; i < 100 && !exited.isCompleted; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
      if (updateController.error != null) break;
    }
    expect(updateController.error, isNull);
    await tester.pumpAndSettle();
    expect(host.launchCount, 1);
    expect(exited.isCompleted, isTrue);
  });
}
