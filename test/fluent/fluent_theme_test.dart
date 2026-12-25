import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FluentDesignTokens & FluentThemeData', () {
    test('全部 16 套内置 Winc 主题均能派生有效的 Fluent 2 令牌', () {
      expect(builtInWincThemes.length, 16);
      for (final def in builtInWincThemes) {
        final data = FluentThemeData.fromWinc(def);
        expect(data.isDark, def.isDark);
        expect(data.tokens.dataPalette.length, 8);
        expect(data.typography.body.fontFamily, 'MiSans');
        expect(data.typography.mono.fontFamily, 'MapleMonoCN');
        expect(data.terminalScheme.ansi.length, 16);
      }
    });

    test('micaChromeSurface 对中性默认主题直透透明，对彩色主题轻柔染色', () {
      final day = FluentDesignTokens.fromWinc(defaultWincTheme(dark: false));
      expect(day.micaChromeSurface(false), day.bgSidebar);
      expect(day.micaChromeSurface(true).a, 0);

      final coloredLight = builtInWincThemes.firstWhere(
        (t) => !t.isDark && t.id != defaultWincLightThemeId,
      );
      final coloredTokens = FluentDesignTokens.fromWinc(coloredLight);
      final tinted = coloredTokens.micaChromeSurface(true);
      expect(tinted.a, greaterThan(0));
      expect(tinted.a, lessThan(1));
      expect(coloredTokens.micaChromeSurface(false), coloredTokens.bgSidebar);
    });

    test('FluentThemeController 三键解耦切换与零动画重建', () async {
      final controller = FluentThemeController(
        initialMode: FluentThemeMode.light,
        persist: false,
      );
      addTearDown(controller.dispose);

      expect(controller.isDark, isFalse);
      controller.setMode(FluentThemeMode.dark);
      expect(controller.isDark, isTrue);
      expect(controller.activeTheme.id, defaultWincDarkThemeId);

      controller.setMode(FluentThemeMode.system);
      controller.updatePlatformBrightness(Brightness.light);
      expect(controller.isDark, isFalse);
      controller.updatePlatformBrightness(Brightness.dark);
      expect(controller.isDark, isTrue);
    });

    testWidgets('FluentTheme 支持同帧零动画切换主题', (tester) async {
      final controller = FluentThemeController(
        initialMode: FluentThemeMode.light,
        persist: false,
      );
      addTearDown(controller.dispose);

      Color? capturedBg;
      await tester.pumpWidget(
        ListenableBuilder(
          listenable: controller,
          builder: (context, _) => FluentApp(
            theme: controller.buildThemeData(),
            home: Builder(
              builder: (context) {
                capturedBg = context.tokens.bgPanel;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      final lightBg = capturedBg;
      controller.setMode(FluentThemeMode.dark);
      await tester.pump();
      expect(capturedBg, isNot(equals(lightBg)));
      expect(capturedBg, equals(FluentDesignTokens.fallbackDark.bgPanel));
    });

    testWidgets('FluentApp 页面与弹窗内 DefaultTextStyle 无黄色下划线回退', (tester) async {
      final data = FluentThemeData.fallbackLight;
      TextStyle? pageStyle;
      TextStyle? dialogStyle;
      await tester.pumpWidget(
        FluentApp(
          theme: data,
          home: Builder(
            builder: (context) {
              pageStyle = DefaultTextStyle.of(context).style;
              return FluentButton(
                label: '打开弹窗',
                onPressed: () {
                  showFluentDialog<void>(
                    context: context,
                    builder: (dialogContext) => FluentDialog(
                      title: const Text('测试'),
                      content: Builder(
                        builder: (innerContext) {
                          dialogStyle = DefaultTextStyle.of(innerContext).style;
                          return const Text('正文');
                        },
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      );
      expect(pageStyle?.decoration, TextDecoration.none);
      expect(pageStyle?.fontSize, FluentFontSizes.bodyMd);
      expect(pageStyle?.color, data.tokens.textPrimary);

      await tester.tap(find.text('打开弹窗'));
      await tester.pumpAndSettle();
      expect(dialogStyle?.decoration, TextDecoration.none);
      expect(dialogStyle?.fontSize, FluentFontSizes.bodyMd);
      expect(dialogStyle?.color, data.tokens.textPrimary);
    });

    testWidgets('FluentThemeColorSwatch 三个色块完整渲染无零高度塌陷', (tester) async {
      final theme = builtInWincThemes.first;
      await tester.pumpWidget(
        FluentApp(
          home: Center(child: FluentThemeColorSwatch(theme: theme)),
        ),
      );
      final boxes = find.descendant(
        of: find.byType(FluentThemeColorSwatch),
        matching: find.byType(ColoredBox),
      );
      expect(boxes, findsNWidgets(3));
      for (var i = 0; i < 3; i++) {
        final size = tester.getSize(boxes.at(i));
        expect(size.width, greaterThan(0));
        expect(size.height, greaterThan(0));
      }
    });
  });

  group('WindowsBackdropController', () {
    test('测试环境无原生通道时 initialize 与 syncTheme 安全降级', () async {
      final backdrop = WindowsBackdropController();
      addTearDown(backdrop.dispose);
      final supported = await backdrop.initialize();
      expect(supported, isFalse);
      expect(backdrop.micaSupported, isFalse);
      await backdrop.syncTheme(
        isDark: true,
        borderColor: const Color(0xFF334455),
      );
    });
  });
}
