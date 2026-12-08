import 'dart:io';

import 'package:clovecom/shared/design_system/theme/app_theme_controller.dart';
import 'package:clovecom/shared/design_system/theme/terminal_color_schemes.dart';
import 'package:clovecom/features/communication/presentation/terminal/terminal_text_highlighter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('内置配色方案唯一且可解析，默认方案为 One Half Light', () {
    final ids = terminalColorSchemes.map((s) => s.id).toList();
    expect(ids.toSet().length, ids.length);
    expect(ids, isNot(contains('default')));
    expect(defaultTerminalColorSchemeId, 'one-half-light');
    expect(defaultTerminalColorScheme.name, 'One Half Light');
    expect(ids, contains(defaultTerminalColorSchemeId));
    expect(terminalColorSchemes.where((s) => s.isDark), isNotEmpty);
    expect(terminalColorSchemes.where((s) => !s.isDark), isNotEmpty);

    for (final scheme in terminalColorSchemes) {
      expect(scheme.name, isNotEmpty);
      expect(scheme.ansi.length, 16);
      expect(scheme.palette, isNotEmpty);
      expect(resolveTerminalColorScheme(scheme.id), same(scheme));
    }

    expect(
      resolveTerminalColorScheme('non-existent-scheme'),
      same(defaultTerminalColorScheme),
    );
  });

  test('AppThemePreset 提供 4 套主题 × 明暗共 8 种互异配色', () {
    expect(AppThemePreset.values, hasLength(4));
    final resolvedIds = <String>{};
    for (final preset in AppThemePreset.values) {
      final light = preset.resolve(dark: false);
      final dark = preset.resolve(dark: true);
      expect(light.isDark, isFalse);
      expect(dark.isDark, isTrue);
      expect(light.id, isNot(dark.id));
      resolvedIds
        ..add(light.id)
        ..add(dark.id);
    }
    expect(resolvedIds, hasLength(8));
  });

  test('AppThemeController 默认使用 Winc 晴昼/夜航，支持三键解耦与版本迁移持久化', () async {
    final dir = await Directory.systemTemp.createTemp('app_theme_test_');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/theme.json');
    final themesDir = Directory('${dir.path}/themes');
    final controller = AppThemeController(
      file: file,
      themesDirectory: themesDir,
      initialPlatformBrightness: Brightness.light,
    );
    expect(controller.mode, ThemeMode.light);
    expect(controller.lightTheme.id, 'winc-day');
    expect(controller.darkTheme.id, 'winc-night');
    expect(controller.activeTheme.id, 'winc-day');
    expect(controller.scheme.id, 'winc-day');

    var notified = 0;
    controller.addListener(() => notified++);

    controller.setMode(ThemeMode.dark);
    expect(controller.activeTheme.id, 'winc-night');
    expect(notified, 1);

    controller.setDarkTheme('ember');
    controller.setLightTheme('winc-paper');
    expect(controller.activeTheme.id, 'ember');
    expect(notified, 3);

    controller.setMode(ThemeMode.system);
    expect(controller.activeTheme.id, 'winc-paper');
    controller.updatePlatformBrightness(Brightness.dark);
    expect(controller.activeTheme.id, 'ember');

    await controller.flush();
    controller.dispose();

    // 重新载入后恢复 theme、lightTheme 与 darkTheme
    final reloaded = AppThemeController(
      file: file,
      themesDirectory: themesDir,
      initialPlatformBrightness: Brightness.light,
    );
    await reloaded.load();
    expect(reloaded.mode, ThemeMode.system);
    expect(reloaded.lightTheme.id, 'winc-paper');
    expect(reloaded.darkTheme.id, 'ember');
    expect(reloaded.activeTheme.id, 'winc-paper');
    reloaded.dispose();

    // 向后兼容旧版 version: 1 配置文件，自动迁移到 Winc 架构
    final legacyFile = File('${dir.path}/legacy_theme.json');
    await legacyFile.writeAsString('{"version":1,"scheme":"github-dark"}');
    final legacy = AppThemeController(
      file: legacyFile,
      themesDirectory: themesDir,
    );
    await legacy.load();
    expect(legacy.mode, ThemeMode.dark);
    expect(legacy.activeTheme.id, 'winc-night');
    legacy.dispose();
  });

  test('buildTerminalTextSpans 支持 ANSI SGR 与终端语义着色', () {
    final dracula = resolveTerminalColorScheme('dracula');
    final baseStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 13,
      color: dracula.foreground,
    );

    expect(
      buildTerminalTextSpans(
        'plain text',
        scheme: dracula,
        baseStyle: baseStyle,
      ),
      isNull,
    );

    final semanticSpans = buildTerminalTextSpans(
      '[I/USB] Clock: 72000000 Hz',
      scheme: dracula,
      baseStyle: baseStyle,
    );
    expect(semanticSpans, isNotNull);
    expect(
      semanticSpans!.map((s) => s.text).join(),
      '[I/USB] Clock: 72000000 Hz',
    );
    expect(semanticSpans[0].style?.color, dracula.info);
    expect(semanticSpans[2].style?.color, dracula.number);

    final ansiSpans = buildTerminalTextSpans(
      '\x1B[32mOK\x1B[0m \x1B[31mERR\x1B[0m',
      scheme: dracula,
      baseStyle: baseStyle,
    );
    expect(ansiSpans, isNotNull);
    expect(ansiSpans!.map((s) => s.text).join(), 'OK ERR');
    expect(ansiSpans[0].style?.color, dracula.ansi[2]);
    expect(ansiSpans[2].style?.color, dracula.ansi[1]);
  });
}
