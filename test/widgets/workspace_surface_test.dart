import 'package:clovecom/app/presentation/home_view.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:clovecom/shared/workbench/rectangular_border_painter.dart';
import 'package:clovecom/shared/workbench/workspace_surface.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('窗口和终端边框只填充四条窄边，不重叠也不覆盖内部像素', () {
    const color = Color(0x80998877);
    const size = Size(1920, 1080);
    for (final width in [1.0, 2.0]) {
      final canvas = TestRecordingCanvas();
      final painter = RectangularBorderPainter(color: color, width: width);
      painter.paint(canvas, size);
      final rects = <Rect>[];
      for (final call in canvas.invocations) {
        expect(call.invocation.memberName, #drawRect);
        final args = call.invocation.positionalArguments;
        final rect = args.first as Rect;
        final paint = args.last as Paint;
        expect(paint.color.toARGB32(), color.toARGB32());
        expect(paint.style, PaintingStyle.fill);
        expect(rect.shortestSide, width);
        expect(rect.intersect(Offset.zero & size), rect);
        expect(rect.overlaps((Offset.zero & size).deflate(width)), isFalse);
        expect(rects.any(rect.overlaps), isFalse);
        rects.add(rect);
      }
      expect(rects, hasLength(4));
      final area = rects.fold<double>(0, (sum, r) => sum + r.width * r.height);
      expect(area, (size.width + size.height - 2 * width) * 2 * width);
    }
  });

  testWidgets('不同色、半透明和独立面板保留底色，嵌套面板以最近的底色为准', (tester) async {
    const dark = Color(0xff111111);
    const light = Color(0xffeeeeee);
    const translucent = Color(0x80111111);
    const key = ValueKey('panel');
    Widget probe(Color color) => Builder(
      builder: (context) =>
          ColoredBox(key: key, color: WorkspaceSurface.fill(context, color)),
    );
    Color fill() => tester.widget<ColoredBox>(find.byKey(key)).color;

    await tester.pumpWidget(probe(dark));
    expect(fill(), dark);
    final child = probe(light);
    await tester.pumpWidget(WorkspaceSurface(color: light, child: child));
    expect(fill().a, 0);
    await tester.pumpWidget(WorkspaceSurface(color: dark, child: child));
    expect(fill(), light);
    await tester.pumpWidget(
      WorkspaceSurface(
        color: light,
        child: WorkspaceSurface(color: dark, child: child),
      ),
    );
    expect(fill(), light);
    await tester.pumpWidget(
      WorkspaceSurface(color: translucent, child: probe(translucent)),
    );
    expect(fill(), translucent);
  });

  testWidgets('整窗底色随深浅色和 Mica 切换，导航和会话区保持挂载', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = FluentThemeController(persist: false);
    addTearDown(controller.dispose);
    final theme = ValueNotifier(FluentThemeData.fallbackLight);
    addTearDown(theme.dispose);
    await tester.pumpWidget(
      FluentThemeScope(
        controller: controller,
        child: ValueListenableBuilder(
          valueListenable: theme,
          child: const HomeView(),
          builder: (_, data, child) => FluentApp(theme: data, home: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final content = find.byKey(const ValueKey('home-content'));
    final nav = find.byKey(const ValueKey('home-navigation'));
    final list = find.byKey(const ValueKey('communication-session-list'));
    final listElement = tester.element(list);
    final navElement = tester.element(nav);
    ColoredBox backgroundOf(Finder finder) => tester.widget<ColoredBox>(
      find.ancestor(of: finder, matching: find.byType(ColoredBox)).first,
    );
    for (final data in [
      FluentThemeData.fallbackLight,
      FluentThemeData.fromWinc(
        FluentThemeData.fallbackDark.wincTheme,
        micaActive: true,
      ),
      FluentThemeData.fallbackDark,
    ]) {
      theme.value = data;
      await tester.pumpAndSettle();
      final tokens = data.tokens;
      final panel = tester.widget<WorkspaceSurface>(content);
      final window = backgroundOf(content);
      final sidebar = backgroundOf(nav);
      expect(window.isAntiAlias, isFalse);
      expect(panel.color, tokens.bgPanel);
      expect(
        window.color,
        data.micaActive ? tokens.micaChromeSurface(true) : tokens.bgPanel,
      );
      expect(
        (panel.child as ColoredBox).color,
        data.micaActive ? tokens.bgPanel : const Color(0x00000000),
      );
      expect(
        sidebar.color,
        data.micaActive ? const Color(0x00000000) : tokens.bgSidebar,
      );
      expect(tester.widget<ColoredBox>(list).color.a, 0);
      expect(tester.element(list), same(listElement));
      expect(tester.element(nav), same(navElement));
    }
  });
}
