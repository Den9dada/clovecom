import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:clovecom/main.dart';
import 'package:clovecom/shared/fluent/fluent.dart';

import 'support/material_ui_finders.dart';

void main() {
  test('窗口密度可沿宽度和高度分别进入紧凑档', () {
    expect(
      appDensityFor(AppWindowMetrics.minimumSize),
      AppLayoutDensity.compact,
    );
    expect(appDensityFor(const Size(1279, 900)), AppLayoutDensity.compact);
    expect(appDensityFor(const Size(1440, 719)), AppLayoutDensity.compact);
    expect(appDensityFor(const Size(1280, 720)), AppLayoutDensity.regular);
    expect(
      appDensityFor(AppWindowMetrics.preferredSize),
      AppLayoutDensity.regular,
    );
    expect(appDensityFor(const Size(1599, 720)), AppLayoutDensity.regular);
    expect(appDensityFor(const Size(1600, 720)), AppLayoutDensity.expanded);
  });

  testWidgets('窗口缩放只通知依赖尺寸的视图，跨档时通知密度视图', (tester) async {
    final size = ValueNotifier(const Size(1300, 800));
    addTearDown(size.dispose);
    var densityBuilds = 0;
    var sizeBuilds = 0;
    final readers = Column(
      children: [
        Builder(
          builder: (context) {
            densityBuilds++;
            return Text(Responsive.densityOf(context).name);
          },
        ),
        Builder(
          builder: (context) {
            sizeBuilds++;
            return Text('${Responsive.sizeOf(context).width}');
          },
        ),
      ],
    );
    await tester.pumpWidget(
      FluentApp(
        home: ValueListenableBuilder(
          valueListenable: size,
          child: readers,
          builder: (_, current, child) => Responsive(
            canvasSize: current,
            density: appDensityFor(current),
            child: child!,
          ),
        ),
      ),
    );

    size.value = const Size(1301, 800);
    await tester.pump();
    expect(sizeBuilds, 2);
    expect(densityBuilds, 1);
    expect(find.text('1301.0'), findsOneWidget);

    size.value = const Size(1279, 800);
    await tester.pump();
    expect(densityBuilds, 2);
    expect(find.text('compact'), findsOneWidget);
  });

  testWidgets('导航只手动折叠，缩放和快捷键保留当前页模块', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('zh', 'CN')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyApp());
    await tester.pump(const Duration(seconds: 1));

    final content = find.byKey(const ValueKey('home-content'));
    final contentElement = tester.element(content);
    final stack = find
        .descendant(of: content, matching: find.byType(IndexedStack))
        .first;
    int? selectedIndex() => tester.widget<IndexedStack>(stack).index;
    Future<void> pressModule(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    const windowInset = 0.0;
    const paneGap = 5.0;
    const expandedContentLeft = windowInset + AppWindowMetrics.navWidth + paneGap;

    expect(find.text('接口通信'), findsOneWidget);
    final rootTextStyle = DefaultTextStyle.of(contentElement).style;
    expect(rootTextStyle.decoration, TextDecoration.none);
    expect(rootTextStyle.fontSize, FluentFontSizes.bodyMd);
    expect(tester.getTopLeft(content).dx, expandedContentLeft);
    await tester.tap(find.text('工具箱'));
    await tester.pump();
    expect(selectedIndex(), 2);

    tester.view.physicalSize = AppWindowMetrics.preferredSize;
    await tester.pump();
    expect(tester.getTopLeft(content).dx, expandedContentLeft);
    for (final scale in [1.0, 1.25, 1.5]) {
      tester.view.devicePixelRatio = scale;
      tester.view.physicalSize = AppWindowMetrics.minimumSize * scale;
      await tester.pump();
      expect(tester.getTopLeft(content).dx, expandedContentLeft);
      expect(selectedIndex(), 2);
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.text('接口通信'));
    await tester.pump();
    expect(selectedIndex(), 0);
    expect(find.textContaining('个连接已打开'), findsOneWidget);
    await tester.tap(findMaterialTooltip('收起导航'));
    await tester.pump();
    expect(
      tester.getSize(content).width,
      AppWindowMetrics.minimumSize.width - windowInset * 2,
    );
    expect(find.byKey(const ValueKey('navigate-communication')), findsNothing);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1680, 900);
    await tester.pump();
    expect(tester.getTopLeft(content).dx, windowInset);
    expect(find.byKey(const ValueKey('navigate-communication')), findsNothing);
    await pressModule(LogicalKeyboardKey.digit4);
    expect(selectedIndex(), 3);
    expect(find.textContaining('协议库：'), findsOneWidget);
    await pressModule(LogicalKeyboardKey.digit3);
    expect(selectedIndex(), 2);
    await pressModule(LogicalKeyboardKey.digit2);
    expect(selectedIndex(), 1);
    await pressModule(LogicalKeyboardKey.digit1);
    expect(selectedIndex(), 0);

    final context = tester.element(content);
    final dialog = showFluentDialog<void>(
      context: context,
      builder: (_) => const FluentDialog(
        title: Text('模态操作'),
        content: SizedBox.shrink(),
      ),
    );
    await tester.pumpAndSettle();
    await pressModule(LogicalKeyboardKey.digit2);
    expect(find.text('模态操作'), findsOneWidget);
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    await dialog;
    expect(selectedIndex(), 0);

    await tester.tap(findMaterialTooltip('展开导航'));
    await tester.pump();
    expect(tester.getTopLeft(content).dx, expandedContentLeft);
    await tester.tap(findMaterialTooltip('收起导航'));
    await tester.pump();
    expect(tester.getTopLeft(content).dx, windowInset);
    expect(tester.element(content), same(contentElement));
    expect(tester.takeException(), isNull);
  });

  testWidgets('左侧导航栏支持拉伸调整宽度，达到最小宽度后再拉小则自动折叠', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('zh', 'CN')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MyApp());
    await tester.pump(const Duration(seconds: 1));

    const windowInset = 0.0;
    const paneGap = 5.0;
    const navOffset = windowInset + paneGap;
    final content = find.byKey(const ValueKey('home-content'));
    final handle = find.byKey(const ValueKey('navigation-resize'));

    Future<void> dragHandle(double dx) async {
      final gesture = await tester.startGesture(
        tester.getCenter(handle),
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(Offset(dx.sign * 2, 0));
      await gesture.moveBy(Offset(dx, 0));
      await gesture.up();
      await tester.pump();
    }

    expect(AppWindowMetrics.navWidth, AppWindowMetrics.navMinWidth);
    expect(tester.getTopLeft(content).dx, AppWindowMetrics.navWidth + navOffset);

    // 1. 向右拉伸增大宽度
    await dragHandle(80);
    expect(
      tester.getTopLeft(content).dx,
      AppWindowMetrics.navWidth + 80 + navOffset,
    );

    // 2. 继续向右拉超上限，钳制在最大宽度
    await dragHandle(300);
    expect(
      tester.getTopLeft(content).dx,
      AppWindowMetrics.navMaxWidth + navOffset,
    );

    // 3. 向左拉到最小宽度，此时仍保持展开
    await dragHandle(
      AppWindowMetrics.navMinWidth - AppWindowMetrics.navMaxWidth,
    );
    expect(
      tester.getTopLeft(content).dx,
      AppWindowMetrics.navMinWidth + navOffset,
    );
    expect(find.byKey(const ValueKey('home-navigation')), findsOneWidget);

    // 4. 达到最小宽度后轻微向左拉动未超过折叠阈值，不触发折叠
    await dragHandle(-(AppWindowMetrics.navCollapseOvershoot - 20));
    expect(find.byKey(const ValueKey('home-navigation')), findsOneWidget);
    expect(
      tester.getTopLeft(content).dx,
      AppWindowMetrics.navMinWidth + navOffset,
    );

    // 5. 继续向左拉动超过折叠阈值，触发自动折叠
    await dragHandle(-(AppWindowMetrics.navCollapseOvershoot + 8));
    expect(find.byKey(const ValueKey('home-navigation')), findsNothing);
    expect(tester.getTopLeft(content).dx, windowInset);

    // 6. 重新展开并拉宽后，双击分隔条复位为默认宽度（最小宽度）
    await tester.tap(findMaterialTooltip('展开导航'));
    await tester.pump();
    expect(tester.getTopLeft(content).dx, AppWindowMetrics.navWidth + navOffset);

    await dragHandle(60);
    expect(
      tester.getTopLeft(content).dx,
      AppWindowMetrics.navWidth + 60 + navOffset,
    );

    final handleCenter = tester.getCenter(handle);
    await tester.tapAt(handleCenter);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tapAt(handleCenter);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(content).dx, AppWindowMetrics.navWidth + navOffset);
    expect(tester.takeException(), isNull);
  });

  testWidgets('启动阶段 Mica 材质从关闭切换为启用时不重建内容区也不抛异常', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    const backdropChannel = MethodChannel('clovecom/window_backdrop');
    final capabilities = Completer<Map<String, Object>>();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(backdropChannel, (call) async {
      if (call.method == 'queryCapabilities') {
        return capabilities.future;
      }
      if (call.method == 'syncTheme') {
        return true;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(backdropChannel, null));

    await tester.pumpWidget(const MyApp());

    final content = find.byKey(const ValueKey('home-content'));
    final stackFinder = find
        .descendant(of: content, matching: find.byType(IndexedStack))
        .first;
    final stackElementBefore = tester.element(stackFinder);
    expect(FluentTheme.of(tester.element(content)).micaActive, isFalse);

    capabilities.complete(const <String, Object>{
      'isWindows11': true,
      'micaSupported': true,
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(FluentTheme.of(tester.element(content)).micaActive, isTrue);
    expect(identical(tester.element(stackFinder), stackElementBefore), isTrue);
  });
}
