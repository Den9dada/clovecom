import 'dart:async';
import 'dart:io';

import 'package:clovecom/app/application/app_update.dart';
import 'package:clovecom/app/presentation/desktop_title_bar.dart';
import 'package:clovecom/shared/design_system/desktop_theme.dart';
import 'package:clovecom/shared/design_system/theme/app_theme_controller.dart';
import 'package:clovecom/shared/design_system/widgets/ds_toast.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  testWidgets('标题栏更新按键位于左侧，主题配置与窗口按钮之间显示分割线', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    tester.view.physicalSize = const Size(1200, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final themeController = AppThemeController();
    final updateController = AppUpdateController(
      service: AppUpdateService(host: _FakeUpdateHost(), loadFeed: () async => null),
    );
    addTearDown(themeController.dispose);
    addTearDown(updateController.dispose);

    await tester.pumpWidget(
      AppThemeScope(
        controller: themeController,
        child: MaterialApp(
          theme: buildDesktopTheme(wincTheme: themeController.activeTheme),
          home: Scaffold(
            body: DesktopTitleBar(
              navigationExpanded: true,
              onMenu: () {},
              updateController: updateController,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final menuRect = tester.getRect(findMaterialTooltip('收起导航'));
    final updateRect = tester.getRect(
      find.byKey(const ValueKey('app-update-check-button')),
    );
    final themeRect = tester.getRect(
      find.byKey(const ValueKey('app-theme-button')),
    );
    final dividerRect = tester.getRect(
      find.byKey(const ValueKey('title-bar-window-divider')),
    );
    final minRect = tester.getRect(findMaterialTooltip('最小化'));

    // 更新按键在左侧（紧跟导航菜单右侧，远在标题栏左半区）
    expect(updateRect.left, greaterThanOrEqualTo(menuRect.right - 1));
    expect(updateRect.right, lessThan(600));

    // 分割线位于主题配置与窗口行为按钮之间
    expect(dividerRect.left, greaterThanOrEqualTo(themeRect.right));
    expect(dividerRect.right, lessThanOrEqualTo(minRect.left));

    // 打开主题菜单，包含「明暗模式」「浅色主题」「深色主题」与自定义主题操作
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

  testWidgets('更新下拉列表展示不可点击的当前版本、检测间隔子列表与检测更新，并在检测到更新后切换为带圆形进度的更新按键', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    tester.view.physicalSize = const Size(1200, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final downloadCompleter = Completer<AppUpdatePackage>();
    void Function(AppUpdateProgress)? reportProgress;
    AppUpdateInterval? savedInterval;
    var feedAvailable = false;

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
    final themeController = AppThemeController();
    final updateController = AppUpdateController(
      service: AppUpdateService(
        host: host,
        loadFeed: () async => feedAvailable ? _feedXml() : null,
      ),
      checkInterval: AppUpdateInterval.sixHours,
      saveInterval: (value) async {
        savedInterval = value;
      },
    );
    addTearDown(themeController.dispose);
    addTearDown(updateController.dispose);

    await tester.pumpWidget(
      AppThemeScope(
        controller: themeController,
        child: MaterialApp(
          theme: buildDesktopTheme(wincTheme: themeController.activeTheme),
          builder: (context, child) =>
              DsToastHost(key: DsToastHostState.rootKey, child: child!),
          home: Scaffold(
            body: DesktopTitleBar(
              navigationExpanded: true,
              onMenu: () {},
              updateController: updateController,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. 点击下拉列表按键，弹出菜单
    await tester.tap(find.byKey(const ValueKey('app-update-check-button')));
    await tester.pumpAndSettle();

    // 当前版本项存在、展示正确版本号且不可点击
    final versionItemFinder = find.byKey(
      const ValueKey('app-update-version-item'),
    );
    expect(versionItemFinder, findsOneWidget);
    expect(find.text('当前版本：1.0.0.1'), findsOneWidget);
    final versionButton = tester.widget<MenuItemButton>(versionItemFinder);
    expect(versionButton.onPressed, isNull);

    // 存在检测更新间隔子列表和检测更新项
    expect(
      find.byKey(const ValueKey('app-update-interval-submenu')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('app-update-check-now-item')),
      findsOneWidget,
    );

    // 2. 展开检测更新间隔子列表并切换间隔
    await tester.tap(find.byKey(const ValueKey('app-update-interval-submenu')));
    await tester.pumpAndSettle();
    for (final interval in AppUpdateInterval.values) {
      expect(
        find.byKey(ValueKey('app-update-interval-${interval.name}')),
        findsOneWidget,
      );
    }
    await tester.tap(find.byKey(const ValueKey('app-update-interval-day')));
    await tester.pumpAndSettle();
    expect(savedInterval, AppUpdateInterval.day);
    expect(updateController.checkInterval, AppUpdateInterval.day);

    // 3. 定时检测到新版本后，下拉列表按键切换为更新按键
    feedAvailable = true;
    await updateController.check();
    await tester.pumpAndSettle();
    expect(updateController.phase, AppUpdatePhase.available);
    expect(find.byIcon(Icons.download_rounded), findsOneWidget);

    // 4. 点击更新按键开始下载，显示紧凑圆形进度条（中间不显示百分比，悬停提示含百分比）
    await tester.tap(find.byKey(const ValueKey('app-update-check-button')));
    await tester.pump();
    expect(updateController.phase, AppUpdatePhase.downloading);
    final ringFinder = find.byKey(const ValueKey('app-update-progress-ring'));
    expect(ringFinder, findsOneWidget);
    expect(find.byKey(const ValueKey('app-update-progress-text')), findsNothing);
    expect(tester.getSize(ringFinder), const Size(16, 16));

    reportProgress?.call(const AppUpdateProgress(42, 100));
    await tester.pump();
    expect(find.text('42%'), findsNothing);
    final ring = tester.widget<CircularProgressIndicator>(ringFinder);
    expect(ring.value, closeTo(0.42, 0.001));
    final tooltip = tester.widget<Tooltip>(
      find.ancestor(of: ringFinder, matching: find.byType(Tooltip)),
    );
    expect(tooltip.message, contains('42%'));

    // 5. 下载完成后切换为重启按键
    downloadCompleter.complete(
      AppUpdatePackage(
        file: File('fake-setup.exe'),
        expectedSha256: '0' * 64,
        packaged: false,
        version: AppVersion.parse('1.0.1.2'),
      ),
    );
    await tester.pumpAndSettle();
    expect(updateController.phase, AppUpdatePhase.ready);
    expect(find.byIcon(Icons.restart_alt), findsOneWidget);
  });
}
