import 'dart:async';
import 'dart:io';

import 'package:clovecom/app/application/app_update.dart';
import 'package:clovecom/app/presentation/desktop_title_bar.dart';
import 'package:clovecom/app/presentation/home_view.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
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
  testWidgets('方案A壳层布局：侧栏整合左侧按键、折叠仅留折叠键、右上角为窗口三键、主题按键在右下角', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    tester.view.physicalSize = const Size(1200, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final themeController = FluentThemeController();
    final updateController = AppUpdateController(
      service: AppUpdateService(host: _FakeUpdateHost(), loadFeed: () async => null),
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

    final navRect = tester.getRect(find.byKey(const ValueKey('home-navigation')));
    final contentRect = tester.getRect(find.byKey(const ValueKey('home-content')));
    final menuRect = tester.getRect(findMaterialTooltip('收起导航'));
    final updateRect = tester.getRect(
      find.byKey(const ValueKey('app-update-check-button')),
    );
    final themeRect = tester.getRect(
      find.byKey(const ValueKey('app-theme-button')),
    );
    final minRect = tester.getRect(findMaterialTooltip('最小化'));
    final closeRect = tester.getRect(findMaterialTooltip('关闭'));

    // 左右卡片顶边齐平（右侧内容区已向上扩展至标题栏高度）
    expect(contentRect.top, closeTo(navRect.top, 0.5));

    // 收起导航与更新按键整合在左侧边栏顶部
    expect(menuRect.left, greaterThanOrEqualTo(navRect.left));
    expect(updateRect.left, greaterThanOrEqualTo(menuRect.right - 1));
    expect(updateRect.right, lessThanOrEqualTo(navRect.right));

    // 窗口三键位于右侧主内容区右上角
    expect(minRect.top, greaterThanOrEqualTo(contentRect.top));
    expect(closeRect.right, lessThanOrEqualTo(contentRect.right));

    // 主题切换按键位于右下角状态栏
    expect(themeRect.top, greaterThanOrEqualTo(contentRect.bottom - 1));
    expect(themeRect.left, greaterThan(600));

    // 折叠侧边栏后，只显示单个展开导航按键，更新按键随侧边栏收起
    await tester.tap(find.byKey(const ValueKey('sidebar-collapse-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-navigation')), findsNothing);
    expect(find.byKey(const ValueKey('sidebar-expand-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('app-update-check-button')), findsNothing);

    // 再次展开侧边栏
    await tester.tap(find.byKey(const ValueKey('sidebar-expand-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('home-navigation')), findsOneWidget);
    expect(find.byKey(const ValueKey('app-update-check-button')), findsOneWidget);

    // 打开右下角主题菜单，包含「明暗模式」「浅色主题」「深色主题」与自定义主题操作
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
    final themeController = FluentThemeController();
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
      FluentThemeScope(
        controller: themeController,
        child: FluentApp(
          theme: themeController.buildThemeData(),
          home: DesktopSidebarHeader(
            onCollapse: () {},
            updateController: updateController,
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
    final versionGesture = tester.widget<GestureDetector>(versionItemFinder);
    expect(versionGesture.onTap, isNull);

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
    expect(find.byIcon(FluentAppIcons.download), findsOneWidget);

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
    final ring = tester.widget<FluentProgressRing>(ringFinder);
    expect(ring.value, closeTo(0.42, 0.001));
    final tooltip = tester.widget<FluentTooltip>(
      find.ancestor(of: ringFinder, matching: find.byType(FluentTooltip)),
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
    expect(find.byIcon(FluentAppIcons.refresh), findsOneWidget);
  });
}
