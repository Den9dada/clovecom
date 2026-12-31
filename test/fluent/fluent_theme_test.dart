import 'dart:math' as math;

import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

double _wcagContrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('FluentDesignTokens & FluentThemeData', () {
    test('全部 16 套内置 Winc 主题均能派生有效的 Fluent 2 令牌', () {
      expect(builtInWincThemes.length, 16);
      for (final def in builtInWincThemes) {
        final data = FluentThemeData.fromWinc(def);
        expect(data.isDark, def.isDark);
        expect(data.tokens.dataPalette.length, 8);
        expect(data.typography.body.fontFamily, AppTypography.uiFontFamily);
        expect(data.typography.mono.fontFamily, AppTypography.monoFontFamily);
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

    testWidgets('FluentThemeColorSwatch 展示卡片底色与三枚语义色点', (tester) async {
      final theme = builtInWincThemes.first;
      await tester.pumpWidget(
        FluentApp(
          home: Center(child: FluentThemeColorSwatch(theme: theme)),
        ),
      );
      final containers = find.descendant(
        of: find.byType(FluentThemeColorSwatch),
        matching: find.byType(Container),
      );
      expect(containers, findsNWidgets(4));

      final outer = tester.widget<Container>(containers.at(0));
      expect((outer.decoration! as BoxDecoration).color, theme.tokens.card);

      final expectedColors = [
        theme.tokens.accent,
        theme.tokens.syntax[1],
        theme.tokens.syntax[3],
      ];
      for (var i = 0; i < 3; i++) {
        final dotFinder = containers.at(i + 1);
        final dot = tester.widget<Container>(dotFinder);
        final decoration = dot.decoration! as BoxDecoration;
        expect(decoration.shape, BoxShape.circle);
        expect(decoration.color, expectedColors[i]);
        expect(tester.getSize(dotFinder), const Size(6, 6));
      }
    });

    test('全部 16 套内置主题满足对比度与表面阶梯单调性不变量', () {
      for (final def in builtInWincThemes) {
        final t = FluentDesignTokens.fromWinc(def);
        // 1. 主正文与背景对比度 >= 6.5（远超 WCAG AA 4.5 标准，兼容 dusk 6.57）
        expect(
          _wcagContrast(t.textPrimary, t.bgPanel),
          greaterThanOrEqualTo(6.5),
          reason: '${def.id}: textPrimary on bgPanel',
        );
        // 2. 主按钮与关闭按钮前景对比度 >= 4.0
        expect(
          _wcagContrast(t.accentFillFg, t.accentFill),
          greaterThanOrEqualTo(4.0),
          reason: '${def.id}: accentFillFg on accentFill',
        );
        expect(
          _wcagContrast(t.statusErrorFg, t.statusError),
          greaterThanOrEqualTo(3.8),
          reason: '${def.id}: statusErrorFg on statusError',
        );
        // 3. 深色主题 bgPanel <= bgControl <= bgElevated 单调不倒挂
        if (t.isDark) {
          expect(
            t.bgControl.computeLuminance(),
            greaterThanOrEqualTo(t.bgPanel.computeLuminance()),
            reason: '${def.id}: dark bgControl should not sink below bgPanel',
          );
          expect(
            t.bgElevated.computeLuminance(),
            greaterThanOrEqualTo(t.bgControl.computeLuminance() - 0.001),
            reason:
                '${def.id}: dark bgControl should not exceed bgElevated (popup)',
          );
          // 4. 暗色 borderDefault 克制不刺眼（<= 1.75）
          expect(
            _wcagContrast(t.borderDefault, t.bgPanel),
            lessThanOrEqualTo(1.75),
            reason: '${def.id}: dark borderDefault too harsh',
          );
        } else {
          // 浅色 bgControl 不得凹陷暗于 bgPanel
          expect(
            t.bgControl.computeLuminance(),
            greaterThanOrEqualTo(t.bgPanel.computeLuminance() - 0.001),
            reason: '${def.id}: light bgControl should not sink below bgPanel',
          );
        }
      }

      // 特例回归：mist 亮蓝主按钮使用纯白前景而非黑字
      final mist = FluentDesignTokens.fromWinc(findBuiltInWincTheme('mist')!);
      expect(mist.accentFillFg, const Color(0xFFFFFFFF));

      // 特例回归：同名自定义主题覆盖时 TerminalColorScheme.revisionKey 必须变化
      final baseDay = defaultWincTheme(dark: false);
      final customDay = WincThemeDefinition(
        id: baseDay.id,
        name: '自定义晴昼',
        series: WincThemeSeries.custom,
        tokens: baseDay.tokens,
        isCustom: true,
        revision: 1,
      );
      expect(
        customDay.toTerminalColorScheme().revisionKey,
        isNot(equals(baseDay.toTerminalColorScheme().revisionKey)),
      );
    });

    testWidgets('软件渲染模式关闭模糊阴影并注入 MediaQuery.disableAnimations', (
      tester,
    ) async {
      final normal = FluentThemeData.fromWinc(
        defaultWincTheme(dark: false),
        softwareRendering: false,
      );
      final software = FluentThemeData.fromWinc(
        defaultWincTheme(dark: false),
        softwareRendering: true,
      );

      const sampleShadow = [
        BoxShadow(color: Color(0x33000000), blurRadius: 8),
      ];
      expect(normal.tokens.shadowsOrNull(sampleShadow), isNotNull);
      expect(software.tokens.shadowsOrNull(sampleShadow), isNull);
      expect(
        normal.tokens.motionDuration(const Duration(milliseconds: 140)),
        const Duration(milliseconds: 140),
      );
      expect(
        software.tokens.motionDuration(const Duration(milliseconds: 140)),
        Duration.zero,
      );

      bool? disableAnimations;
      bool? isSoftware;
      await tester.pumpWidget(
        FluentApp(
          theme: software,
          home: Builder(
            builder: (context) {
              disableAnimations = MediaQuery.of(context).disableAnimations;
              isSoftware = context.softwareRendering;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(disableAnimations, isTrue);
      expect(isSoftware, isTrue);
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
