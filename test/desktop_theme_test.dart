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
      tokens.accentFillHover,
    );
    expect(
      primary.backgroundColor!.resolve({
        WidgetState.pressed,
        WidgetState.hovered,
      }),
      tokens.accentFillPressed,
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

  test('所有内置 Winc 主题满足原生令牌、语法色、状态色与缓存约束', () {
    for (final wincTheme in builtInWincThemes) {
      final theme = buildDesktopTheme(wincTheme: wincTheme);
      final tokens = theme.extension<AppDesignTokens>();
      expect(tokens, isNotNull, reason: '${wincTheme.id} 缺少 AppDesignTokens');
      expect(tokens!.isDark, wincTheme.isDark);
      expect(tokens.bgCanvas, wincTheme.tokens.frame);
      expect(tokens.bgPanel, wincTheme.tokens.card);
      expect(tokens.bgElevated, wincTheme.tokens.popup);
      // 输入框与内嵌控件底色由当前主题同色系派生，绝不硬编码为纯白
      expect(tokens.bgInput, isNot(const Color(0xFFFFFFFF)));
      expect(tokens.bgControl, isNot(const Color(0xFFFFFFFF)));
      // 边框层级递增且区别于面板底色，确保所有主题下控件边界清晰
      expect(tokens.borderSubtle, isNot(tokens.bgPanel));
      expect(tokens.borderDefault, isNot(tokens.borderSubtle));
      expect(tokens.borderStrong, isNot(tokens.borderDefault));
      expect(tokens.accentPrimary, wincTheme.tokens.accent);
      expect(tokens.accentFill, wincTheme.tokens.accentFill);
      expect(tokens.statusError, wincTheme.tokens.error);
      expect(tokens.statusWarning, wincTheme.tokens.warning);
      expect(tokens.statusSuccess, wincTheme.tokens.gitAdded);
      expect(tokens.statusInfo, wincTheme.tokens.accent);
      expect(tokens.code.keyword, wincTheme.tokens.syntax[1]);
      expect(tokens.code.string, wincTheme.tokens.syntax[3]);
      expect(tokens.code.selection, wincTheme.tokens.selection);
      expect(tokens.accentSubtle.a, inInclusiveRange(0.10, 0.16));
      expect(tokens.bgHover.a, inInclusiveRange(0.05, 0.10));
      expect(tokens.bgActive.a, inInclusiveRange(0.10, 0.16));
      expect(tokens.dataPalette.length, greaterThanOrEqualTo(6));
      expect(tokens.shadowColor.a, greaterThan(0));
      expect(
        identical(buildDesktopTheme(wincTheme: wincTheme), theme),
        isTrue,
      );
      expect(
        theme.extension<TerminalThemeExtension>()?.scheme.id,
        wincTheme.id,
      );
    }
  });
}
