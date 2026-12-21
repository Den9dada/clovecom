import 'dart:convert';
import 'dart:io';

import 'package:clovecom/features/lua/presentation/lua_code_editor_view.dart';
import 'package:clovecom/shared/design_system/desktop_theme.dart';
import 'package:clovecom/shared/design_system/theme/app_theme_controller.dart';
import 'package:clovecom/shared/design_system/theme/winc_theme_parser.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('内置 16 套 Winc 主题（8 浅 + 8 深）ID 唯一且结构完整', () {
    expect(builtInWincThemes, hasLength(16));
    expect(builtInWincThemes.where((t) => !t.isDark), hasLength(8));
    expect(builtInWincThemes.where((t) => t.isDark), hasLength(8));
    expect(
      builtInWincThemes.map((t) => t.id).toSet().length,
      builtInWincThemes.length,
    );
    expect(defaultWincTheme(dark: false).id, 'winc-day');
    expect(defaultWincTheme(dark: true).id, 'winc-night');

    // 验证特例覆写生效（sky / ember）
    final skyPalette = findBuiltInWincTheme('sky')!.buildPalette();
    expect(skyPalette.currentLine, const Color(0xFFF5F8FE));
    expect(skyPalette.occurrence, const Color(0xFFEDEBFC));

    final emberPalette = findBuiltInWincTheme('ember')!.buildPalette();
    expect(emberPalette.searchMatch, const Color(0xFF32593D));
    expect(emberPalette.searchCurrent, const Color(0xFF3F7F4E));
  });

  test('parseWincThemeJson 支持 Winc 原生 JSONC、base 继承、#RGB 展开与非法字段容错', () {
    const raw = '''
    {
      // 单行注释
      "name": "深海定制",
      "base": "winc-night",
      /* 块注释 */
      "colors": {
        "accent": "#0af",
        "accentFill": "#123456",
        "warning": "not-a-color",
        "syntax": {
          "keyword": "#ff8800",
        },
        "ansi": {
          "brightCyan": "#00ffff",
        },
      },
    }
    ''';

    final result = parseWincThemeJson(raw, id: 'deep-sea');
    expect(result.theme.id, 'deep-sea');
    expect(result.theme.name, '深海定制');
    expect(result.theme.isDark, isTrue);
    expect(result.theme.isCustom, isTrue);
    expect(result.theme.baseId, 'winc-night');
    expect(result.theme.tokens.accent, const Color(0xFF00AAFF));
    expect(result.theme.tokens.accentFill, const Color(0xFF123456));
    // 非法色值自动回退到 base (winc-night) 并记录告警
    expect(
      result.theme.tokens.warning,
      findBuiltInWincTheme('winc-night')!.tokens.warning,
    );
    expect(result.warnings, hasLength(1));
    expect(result.warnings.first, contains('colors.warning'));
    expect(result.theme.tokens.syntax[1], const Color(0xFFFF8800));
    expect(result.theme.tokens.ansi[14], const Color(0xFF00FFFF));
    // 未覆写字段继承 base
    expect(
      result.theme.tokens.card,
      findBuiltInWincTheme('winc-night')!.tokens.card,
    );
  });

  test('导出标准 Winc JSON 后重新解析可无损还原全部色值', () {
    final vermilion = findBuiltInWincTheme('vermilion')!;
    final encoded = jsonEncode(vermilion.toWincJson());
    final reparsed = parseWincThemeJson(encoded, id: 'vermilion-copy');
    expect(reparsed.warnings, isEmpty);
    expect(reparsed.theme.isDark, vermilion.isDark);
    expect(reparsed.theme.tokens.frame, vermilion.tokens.frame);
    expect(reparsed.theme.tokens.card, vermilion.tokens.card);
    expect(reparsed.theme.tokens.accent, vermilion.tokens.accent);
    expect(reparsed.theme.tokens.accentFill, vermilion.tokens.accentFill);
    expect(reparsed.theme.tokens.syntax, vermilion.tokens.syntax);
    expect(reparsed.theme.tokens.ansi, vermilion.tokens.ansi);
  });

  test('自定义主题支持重名覆盖内置、跳过损坏文件及导入自动生效', () async {
    final dir = await Directory.systemTemp.createTemp('winc_custom_theme_');
    addTearDown(() => dir.delete(recursive: true));
    final configFile = File('${dir.path}/app_theme.json');
    final themesDir = Directory('${dir.path}/themes')..createSync();

    // 1. 写入损坏文件 + 同名覆盖 winc-day
    await File('${themesDir.path}/broken.json').writeAsString('{broken');
    await File('${themesDir.path}/winc-day.json').writeAsString(
      jsonEncode({
        'name': '晴昼微调',
        'base': 'winc-day',
        'colors': {'accent': '#FF5500'},
      }),
    );

    final controller = AppThemeController(
      file: configFile,
      themesDirectory: themesDir,
    );
    addTearDown(controller.dispose);

    final warnings = await controller.load();
    expect(warnings, hasLength(1));
    expect(warnings.first, contains('broken.json'));
    expect(controller.activeTheme.id, 'winc-day');
    expect(controller.activeTheme.isCustom, isTrue);
    expect(controller.activeTheme.name, '晴昼微调');
    expect(controller.activeTheme.tokens.accent, const Color(0xFFFF5500));

    // 2. 导入新的深色自定义主题
    final external = File('${dir.path}/solar-dark.json');
    await external.writeAsString(
      jsonEncode({
        'name': '极夜定制',
        'base': 'midnight',
        'dark': true,
        'colors': {'card': '#101418'},
      }),
    );
    final imported = await controller.importCustomThemeFile(external);
    expect(imported.theme.id, 'solar-dark');
    expect(imported.warnings, isEmpty);
    expect(controller.darkTheme.id, 'solar-dark');
    expect(controller.darkTheme.tokens.card, const Color(0xFF101418));
    expect(
      await File('${themesDir.path}/solar-dark.json').exists(),
      isTrue,
    );

    // 3. 删除覆盖文件并刷新，应自动恢复内置 winc-day
    await File('${themesDir.path}/winc-day.json').delete();
    await controller.reloadCustomThemes();
    await controller.flush();
    expect(controller.lightTheme.isCustom, isFalse);
    expect(controller.lightTheme.name, 'Winc 晴昼');
    expect(
      controller.lightTheme.tokens.accent,
      findBuiltInWincTheme('winc-day')!.tokens.accent,
    );
  });

  testWidgets('LuaCodeEditorView.buildHighlightTheme 随 Winc 主题联动', (
    tester,
  ) async {
    final dusk = findBuiltInWincTheme('dusk')!;
    late Map<String, TextStyle> highlightTheme;

    await tester.pumpWidget(
      FluentApp(
        theme: FluentThemeData.fromWinc(dusk),
        home: Builder(
          builder: (context) {
            highlightTheme = LuaCodeEditorView.buildHighlightTheme(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(highlightTheme['root']?.color, dusk.tokens.syntax[0]);
    expect(highlightTheme['keyword']?.color, dusk.tokens.syntax[1]);
    expect(highlightTheme['built_in']?.color, dusk.tokens.syntax[2]);
    expect(highlightTheme['string']?.color, dusk.tokens.syntax[3]);
    expect(highlightTheme['number']?.color, dusk.tokens.syntax[4]);
    expect(highlightTheme['comment']?.color, dusk.tokens.syntax[5]);
    expect(highlightTheme['title']?.color, dusk.tokens.syntax[6]);
  });
}
