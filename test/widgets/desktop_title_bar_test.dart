import 'package:clovecom/app/application/app_update.dart';
import 'package:clovecom/app/presentation/desktop_title_bar.dart';
import 'package:clovecom/shared/design_system/desktop_theme.dart';
import 'package:clovecom/shared/design_system/theme/app_theme_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/material_ui_finders.dart';

class _FakeUpdateHost implements AppUpdateHost {
  @override
  Future<InstalledApp> installedApp() => throw UnimplementedError();

  @override
  Future<void> openInstaller(String xml) async {}

  @override
  Future<AppUpdatePackage> download(
    AppUpdateFeed feed, {
    required bool packaged,
    void Function(AppUpdateProgress)? onProgress,
  }) => throw UnimplementedError();

  @override
  Future<void> launchInstaller(AppUpdatePackage package) async {}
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
}
