import 'dart:io';

import 'package:clovecom/shared/design_system/theme/app_theme_controller.dart';
import 'package:clovecom/shared/design_system/theme/terminal_color_schemes.dart';
import 'package:clovecom/shared/design_system/theme/winc_themes.dart';
import 'package:clovecom/features/communication/presentation/terminal/terminal_text_highlighter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('默认终端配色由 Winc 默认浅色主题派生，旧版深色 ID 识别准确', () {
    expect(defaultTerminalColorScheme.id, defaultWincLightThemeId);
    expect(defaultTerminalColorScheme.isDark, isFalse);
    expect(defaultTerminalColorScheme.ansi.length, 16);
    expect(defaultTerminalColorScheme.palette, isNotEmpty);

    expect(isLegacyDarkSchemeId('github-dark'), isTrue);
    expect(isLegacyDarkSchemeId('dracula'), isTrue);
    expect(isLegacyDarkSchemeId('one-half-light'), isFalse);
    expect(isLegacyDarkSchemeId('non-existent'), isFalse);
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
    final night = defaultWincTheme(dark: true).toTerminalColorScheme();
    final baseStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 13,
      color: night.foreground,
    );

    expect(
      buildTerminalTextSpans(
        'plain text',
        scheme: night,
        baseStyle: baseStyle,
      ),
      isNull,
    );

    final semanticSpans = buildTerminalTextSpans(
      '[I/USB] Clock: 72000000 Hz',
      scheme: night,
      baseStyle: baseStyle,
    );
    expect(semanticSpans, isNotNull);
    expect(
      semanticSpans!.map((s) => s.text).join(),
      '[I/USB] Clock: 72000000 Hz',
    );
    expect(semanticSpans[0].style?.color, night.info);
    expect(semanticSpans[2].style?.color, night.number);

    final ansiSpans = buildTerminalTextSpans(
      '\x1B[32mOK\x1B[0m \x1B[31mERR\x1B[0m',
      scheme: night,
      baseStyle: baseStyle,
    );
    expect(ansiSpans, isNotNull);
    expect(ansiSpans!.map((s) => s.text).join(), 'OK ERR');
    expect(ansiSpans[0].style?.color, night.ansi[2]);
    expect(ansiSpans[2].style?.color, night.ansi[1]);
  });
}
