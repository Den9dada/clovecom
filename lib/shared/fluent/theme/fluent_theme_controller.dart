/// 应用级 Fluent 主题控制器（纯 `flutter/widgets.dart`，无 `material_ui` 依赖）。
///
/// 保持与 ADR-0012 `app_theme.json`（version 2）100% 兼容：
/// - `mode`（system / light / dark）与 `lightThemeId`、`darkThemeId` 三键解耦；
/// - 16 套内置 Winc 主题 + `${appSupportDir}/themes/*.json` 自定义主题加载、导入、导出。
library;

import 'dart:convert';
import 'dart:io';

import 'package:clovecom_core/shared/platform/configuration_file.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'fluent_theme.dart';
import 'terminal_color_schemes.dart';
import 'winc_theme_parser.dart';
import 'winc_themes.dart';

/// 主题配置文件当前版本号（version 2 对齐 Winc `theme` / `lightTheme` / `darkTheme`）。
const int currentFluentThemeConfigVersion = 2;

/// 导入自定义 Winc 主题的结果。
@immutable
class FluentThemeImportResult {
  const FluentThemeImportResult({
    required this.theme,
    this.warnings = const [],
  });

  final WincThemeDefinition theme;
  final List<String> warnings;
}

/// Fluent 应用主题配色控制器。
class FluentThemeController extends ChangeNotifier {
  FluentThemeController({
    FluentThemeMode? initialMode,
    String? initialLightThemeId,
    String? initialDarkThemeId,
    Brightness? initialPlatformBrightness,
    this.file,
    this.themesDirectory,
    Future<Directory> Function()? directoryProvider,
    this.persist = true,
  }) : _mode = initialMode ?? FluentThemeMode.light,
       _lightThemeId = initialLightThemeId ?? defaultWincLightThemeId,
       _darkThemeId = initialDarkThemeId ?? defaultWincDarkThemeId,
       _platformDark =
           (initialPlatformBrightness ?? _currentPlatformBrightness()) ==
           Brightness.dark,
       _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  static Brightness _currentPlatformBrightness() {
    try {
      return WidgetsBinding.instance.platformDispatcher.platformBrightness;
    } catch (_) {
      return Brightness.light;
    }
  }

  File? file;
  Directory? themesDirectory;
  final Future<Directory> Function() _directoryProvider;
  final bool persist;

  FluentThemeMode _mode;
  String _lightThemeId;
  String _darkThemeId;
  bool _platformDark;

  final Map<String, WincThemeDefinition> _customThemes = {};
  List<String> _lastLoadWarnings = const [];
  int _customRevision = 0;
  Future<void> _writes = Future<void>.value();
  int _selectionRevision = 0;
  bool _disposed = false;

  FluentThemeMode get mode => _mode;
  String get lightThemeId => _lightThemeId;
  String get darkThemeId => _darkThemeId;
  String get modeLabel => fluentThemeModeLabel(_mode);
  List<String> get lastLoadWarnings => _lastLoadWarnings;

  bool get isDark => switch (_mode) {
    FluentThemeMode.dark => true,
    FluentThemeMode.light => false,
    FluentThemeMode.system => _platformDark,
  };

  WincThemeDefinition get lightTheme =>
      _resolveThemeForBrightness(_lightThemeId, dark: false);

  WincThemeDefinition get darkTheme =>
      _resolveThemeForBrightness(_darkThemeId, dark: true);

  WincThemeDefinition get activeTheme => isDark ? darkTheme : lightTheme;

  TerminalColorScheme get scheme => activeTheme.toTerminalColorScheme();

  /// 构建当前激活的 [FluentThemeData]（带缓存，零动画切换）。
  FluentThemeData buildThemeData({
    bool micaActive = false,
    bool softwareRendering = false,
  }) => FluentThemeData.fromWinc(
    activeTheme,
    micaActive: micaActive,
    softwareRendering: softwareRendering,
  );

  List<WincThemeDefinition> themesForBrightness({required bool dark}) {
    final result = <WincThemeDefinition>[];
    final seen = <String>{};

    for (final builtIn in builtInWincThemes) {
      final override = _customThemes[builtIn.id];
      if (override != null) {
        seen.add(override.id);
        if (override.isDark == dark) result.add(override);
      } else if (builtIn.isDark == dark) {
        seen.add(builtIn.id);
        result.add(builtIn);
      }
    }

    final extraCustom =
        _customThemes.values
            .where((theme) => !seen.contains(theme.id) && theme.isDark == dark)
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    result.addAll(extraCustom);
    return List<WincThemeDefinition>.unmodifiable(result);
  }

  WincThemeDefinition? findTheme(String id) =>
      _customThemes[id] ?? findBuiltInWincTheme(id);

  WincThemeDefinition _resolveThemeForBrightness(
    String id, {
    required bool dark,
  }) {
    final candidate = findTheme(id);
    if (candidate != null && candidate.isDark == dark) return candidate;
    return defaultWincTheme(dark: dark);
  }

  void updatePlatformBrightness(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    if (_platformDark == dark) return;
    _platformDark = dark;
    if (_mode == FluentThemeMode.system && !_disposed) {
      notifyListeners();
    }
  }

  Future<List<String>> load() async {
    final warnings = await reloadCustomThemes(notify: false);
    if (!persist) {
      if (!_disposed) notifyListeners();
      return warnings;
    }
    final revision = _selectionRevision;
    try {
      final target = await _resolveFile();
      if (await target.exists()) {
        final loaded = await _readConfig(target);
        if (!_disposed && revision == _selectionRevision) {
          final changed =
              loaded.mode != _mode ||
              loaded.lightThemeId != _lightThemeId ||
              loaded.darkThemeId != _darkThemeId;
          _mode = loaded.mode;
          _lightThemeId = loaded.lightThemeId;
          _darkThemeId = loaded.darkThemeId;
          if (changed || _customThemes.isNotEmpty) notifyListeners();
        }
      } else if (!_disposed && _customThemes.isNotEmpty) {
        notifyListeners();
      }
    } catch (error) {
      debugPrint('应用主题载入失败，使用默认值：$error');
      if (!_disposed && _customThemes.isNotEmpty) notifyListeners();
    }
    return warnings;
  }

  Future<List<String>> reloadCustomThemes({bool notify = true}) async {
    final warnings = <String>[];
    final nextCustom = <String, WincThemeDefinition>{};
    try {
      final dir = await _resolveThemesDirectory(createIfMissing: false);
      if (await dir.exists()) {
        final entries = await dir.list(followLinks: false).toList();
        final files =
            entries
                .whereType<File>()
                .where((entry) => entry.path.toLowerCase().endsWith('.json'))
                .toList()
              ..sort((a, b) => a.path.compareTo(b.path));

        for (final entry in files) {
          final id = p.basenameWithoutExtension(entry.path).trim();
          if (id.isEmpty) continue;
          try {
            final content = await entry.readAsString();
            _customRevision++;
            final parsed = parseWincThemeJson(
              content,
              id: id,
              revision: _customRevision,
            );
            nextCustom[id] = parsed.theme;
            for (final warning in parsed.warnings) {
              warnings.add('${p.basename(entry.path)}：$warning');
            }
          } catch (error) {
            warnings.add('跳过损坏主题 ${p.basename(entry.path)}：$error');
          }
        }
      }
    } catch (error) {
      warnings.add('读取自定义主题目录失败：$error');
    }

    _customThemes
      ..clear()
      ..addAll(nextCustom);
    _lastLoadWarnings = List<String>.unmodifiable(warnings);
    if (notify && !_disposed) notifyListeners();
    return _lastLoadWarnings;
  }

  Future<FluentThemeImportResult> importCustomThemeFile(File sourceFile) async {
    final id = p.basenameWithoutExtension(sourceFile.path).trim();
    if (id.isEmpty) throw const FormatException('主题文件名无效');
    final content = await sourceFile.readAsString();
    final preview = parseWincThemeJson(content, id: id);

    final dir = await _resolveThemesDirectory(createIfMissing: true);
    final destination = File(p.join(dir.path, '$id.json'));
    if (p.canonicalize(sourceFile.path) != p.canonicalize(destination.path)) {
      await destination.writeAsString(content);
    }

    await reloadCustomThemes(notify: false);
    final loaded = _customThemes[id] ?? preview.theme;
    _selectionRevision++;
    if (loaded.isDark) {
      _darkThemeId = loaded.id;
    } else {
      _lightThemeId = loaded.id;
    }
    _scheduleSave();
    if (!_disposed) notifyListeners();
    return FluentThemeImportResult(theme: loaded, warnings: preview.warnings);
  }

  Future<File> exportThemeTemplate(
    File destination, {
    WincThemeDefinition? theme,
  }) async {
    final target = theme ?? activeTheme;
    final formatted = const JsonEncoder.withIndent('  ')
        .convert(target.toWincJson());
    await destination.parent.create(recursive: true);
    await destination.writeAsString('$formatted\n');
    return destination;
  }

  Future<Directory> ensureThemesDirectory() =>
      _resolveThemesDirectory(createIfMissing: true);

  void setMode(FluentThemeMode next) {
    if (_mode == next) return;
    _selectionRevision++;
    _mode = next;
    _scheduleSave();
    notifyListeners();
  }

  void setLightTheme(String id) {
    final resolved = _resolveThemeForBrightness(id, dark: false).id;
    if (_lightThemeId == resolved) return;
    _selectionRevision++;
    _lightThemeId = resolved;
    _scheduleSave();
    notifyListeners();
  }

  void setDarkTheme(String id) {
    final resolved = _resolveThemeForBrightness(id, dark: true).id;
    if (_darkThemeId == resolved) return;
    _selectionRevision++;
    _darkThemeId = resolved;
    _scheduleSave();
    notifyListeners();
  }

  void selectTheme(WincThemeDefinition theme) {
    if (theme.isDark) {
      setDarkTheme(theme.id);
    } else {
      setLightTheme(theme.id);
    }
  }

  void _scheduleSave() {
    if (!persist) return;
    final modeToSave = _mode;
    final lightToSave = _lightThemeId;
    final darkToSave = _darkThemeId;
    _writes = _writes.then((_) => _save(modeToSave, lightToSave, darkToSave));
  }

  Future<void> flush() => _writes;

  static String _encodeMode(FluentThemeMode mode) => switch (mode) {
    FluentThemeMode.system => 'auto',
    FluentThemeMode.light => 'light',
    FluentThemeMode.dark => 'dark',
  };

  static FluentThemeMode? _decodeMode(Object? raw) => switch (raw) {
    'auto' || 'system' => FluentThemeMode.system,
    'light' => FluentThemeMode.light,
    'dark' => FluentThemeMode.dark,
    _ => null,
  };

  Future<({FluentThemeMode mode, String lightThemeId, String darkThemeId})>
  _readConfig(File target) async {
    final decoded = jsonDecode(await target.readAsString());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('主题配置必须是 JSON 对象');
    }
    final version = decoded['version'];
    if (version == currentFluentThemeConfigVersion) {
      final parsedMode = _decodeMode(decoded['theme'] ?? decoded['mode']);
      if (parsedMode == null) {
        throw const FormatException('主题配置缺少合法的 theme 字段');
      }
      final lightId = decoded['lightTheme'];
      final darkId = decoded['darkTheme'];
      return (
        mode: parsedMode,
        lightThemeId: lightId is String && lightId.isNotEmpty
            ? lightId
            : defaultWincLightThemeId,
        darkThemeId: darkId is String && darkId.isNotEmpty
            ? darkId
            : defaultWincDarkThemeId,
      );
    }

    if (version == 1) {
      final parsedMode = _decodeMode(decoded['mode']);
      if (parsedMode != null) {
        return (
          mode: parsedMode,
          lightThemeId: defaultWincLightThemeId,
          darkThemeId: defaultWincDarkThemeId,
        );
      }
      final legacySchemeId = decoded['scheme'];
      if (legacySchemeId is! String || legacySchemeId.isEmpty) {
        throw const FormatException('缺少主题配色标识');
      }
      final legacyIsDark = isLegacyDarkSchemeId(legacySchemeId);
      return (
        mode: legacyIsDark ? FluentThemeMode.dark : FluentThemeMode.light,
        lightThemeId: defaultWincLightThemeId,
        darkThemeId: defaultWincDarkThemeId,
      );
    }

    throw FormatException('不支持的主题配置版本：$version');
  }

  Future<void> _save(
    FluentThemeMode mode,
    String lightThemeId,
    String darkThemeId,
  ) async {
    try {
      final target = await _resolveFile();
      if (await target.exists()) await _readConfig(target);
      await replaceConfigurationFile(
        target,
        jsonEncode({
          'version': currentFluentThemeConfigVersion,
          'theme': _encodeMode(mode),
          'lightTheme': lightThemeId,
          'darkTheme': darkThemeId,
        }),
      );
    } catch (error) {
      debugPrint('应用主题保存失败：$error');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  Future<File> _resolveFile() async {
    final explicit = file;
    if (explicit != null) return explicit;
    final dir = await _directoryProvider();
    return file = File(p.join(dir.path, 'app_theme.json'));
  }

  Future<Directory> _resolveThemesDirectory({
    required bool createIfMissing,
  }) async {
    final explicit = themesDirectory;
    final dir =
        explicit ??
        Directory(p.join((await _directoryProvider()).path, 'themes'));
    if (createIfMissing && !await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }
}

/// 将 [FluentThemeController] 向下传递给全应用组件树。
class FluentThemeScope extends InheritedNotifier<FluentThemeController> {
  const FluentThemeScope({
    super.key,
    required FluentThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  static FluentThemeController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FluentThemeScope>()?.notifier;
}
