import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clovecom/shared/design_system/desktop_theme.dart';
import 'package:clovecom/shared/design_system/theme/terminal_color_schemes.dart';

void main() {
  test('动作禁用优先于按下和选中，危险动作不混入品牌背景', () {
    final tokens = AppDesignTokens.fallbackLight;
    final primary = desktopActionStyle(DesktopActionKind.primary);
    expect(
      primary.backgroundColor!.resolve({
        WidgetState.disabled,
        WidgetState.pressed,
        WidgetState.selected,
      }),
      tokens.bgCanvas,
    );
    expect(
      primary.backgroundColor!.resolve({WidgetState.hovered}),
      tokens.accentHover,
    );
    expect(
      primary.backgroundColor!.resolve({
        WidgetState.pressed,
        WidgetState.hovered,
      }),
      tokens.accentPressed,
    );
    final danger = desktopActionStyle(DesktopActionKind.danger, selected: true);
    expect(danger.foregroundColor!.resolve({}), tokens.statusError);
    expect(
      danger.side!.resolve({})!.color,
      tokens.statusError.withValues(alpha: 0.45),
    );
    expect(
      danger.side!.resolve({WidgetState.focused})!.color,
      tokens.accentPrimary,
    );
  });
  testWidgets('忙碌阻止重复执行，行内动作保持24高', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDesktopTheme(),
        home: Scaffold(
          body: Center(
            child: DesktopAction(
              label: '写入',
              busy: true,
              inline: true,
              onPressed: () => calls++,
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(TextButton)).height, 24);
    await tester.tap(find.byType(TextButton));
    expect(calls, 0);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  test('buildDesktopTheme 适配深色主题与高亮主色对比度', () {
    final dracula = buildDesktopTheme(
      scheme: resolveTerminalColorScheme('dracula'),
    );
    expect(dracula.brightness, Brightness.dark);
    expect(dracula.colorScheme.surface, const Color(0xff282a36));
    expect(dracula.colorScheme.onSurface, const Color(0xfff8f8f2));

    final cobalt2 = buildDesktopTheme(
      scheme: resolveTerminalColorScheme('cobalt2'),
    );
    final primary = cobalt2.colorScheme.primary;
    final foreground = cobalt2.colorScheme.onPrimary;
    final luminances = [
      primary.computeLuminance(),
      foreground.computeLuminance(),
    ]..sort();
    expect(
      (luminances.last + 0.05) / (luminances.first + 0.05),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      identical(
        buildDesktopTheme(scheme: resolveTerminalColorScheme('dracula')),
        dracula,
      ),
      isTrue,
    );
    expect(dracula.extension<TerminalThemeExtension>()?.scheme.id, 'dracula');
  });

  test('所有内置主题满足语义令牌、状态解耦、透明度与数据色板约束', () {
    for (final scheme in terminalColorSchemes) {
      final theme = buildDesktopTheme(scheme: scheme);
      final tokens = theme.extension<AppDesignTokens>();
      expect(tokens, isNotNull, reason: '${scheme.id} 缺少 AppDesignTokens');
      expect(tokens!.isDark, scheme.isDark);
      // accentSubtle 统一在 10% ~ 16% 透明度范围内自动派生
      expect(tokens.accentSubtle.a, inInclusiveRange(0.10, 0.16));
      // bgHover / bgActive 使用半透明中性叠加层，避免向纯黑透明插值发黑且适配所有表面底色
      expect(tokens.bgHover.a, inInclusiveRange(0.05, 0.10));
      expect(tokens.bgActive.a, inInclusiveRange(0.10, 0.16));
      // 独立语义状态色与数据可视化色板非空且可索引
      expect(tokens.dataPalette.length, greaterThanOrEqualTo(6));
      expect(tokens.dataColorAt(0), isNot(equals(tokens.dataColorAt(1))));
      expect(tokens.shadowColor.a, greaterThan(0));
      // 独立代码语法高亮令牌随明暗模式切换且与主 UI 强调色解耦
      expect(
        tokens.code,
        scheme.isDark ? CodeSyntaxTokens.dark : CodeSyntaxTokens.light,
      );
    }
  });
}
