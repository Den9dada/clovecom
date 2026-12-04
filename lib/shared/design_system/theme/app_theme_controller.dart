import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../platform/configuration_file.dart';
import 'terminal_color_schemes.dart';

String themeModeLabel(ThemeMode mode) => switch (mode) {
  ThemeMode.system => '系统',
  ThemeMode.light => '浅色',
  ThemeMode.dark => '深色',
};

/// 应用级主题配色控制器，管理「明暗模式（系统/浅色/深色）× 4 套主题（共 8 种表现）」并持久化。
class AppThemeController extends ChangeNotifier {
  AppThemeController({
    TerminalColorScheme? initial,
    ThemeMode? initialMode,
    AppThemePreset? initialPreset,
    Brightness? initialPlatformBrightness,
    this.file,
    Future<Directory> Function()? directoryProvider,
    this.persist = true,
  }) : _mode =
           initialMode ??
           (initial != null
               ? (initial.isDark ? ThemeMode.dark : ThemeMode.light)
               : ThemeMode.light),
       _preset =
           initialPreset ??
           (initial != null
               ? (AppThemePreset.fromSchemeId(initial.id) ??
                     AppThemePreset.oneHalf)
               : AppThemePreset.oneHalf),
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
  final Future<Directory> Function() _directoryProvider;
  final bool persist;
  ThemeMode _mode;
  AppThemePreset _preset;
  bool _platformDark;
  Future<void> _writes = Future<void>.value();
  int _selectionRevision = 0;
  bool _disposed = false;

  ThemeMode get mode => _mode;
  AppThemePreset get preset => _preset;
  String get modeLabel => themeModeLabel(_mode);

  bool get isDark => switch (_mode) {
    ThemeMode.dark => true,
    ThemeMode.light => false,
    ThemeMode.system => _platformDark,
  };

  TerminalColorScheme get scheme => _preset.resolve(dark: isDark);

  void updatePlatformBrightness(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    if (_platformDark == dark) return;
    _platformDark = dark;
    if (_mode == ThemeMode.system && !_disposed) {
      notifyListeners();
    }
  }

  Future<void> load() async {
    if (!persist) return;
    final revision = _selectionRevision;
    try {
      final target = await _resolveFile();
      if (!await target.exists()) return;
      final loaded = await _readConfig(target);
      if (!_disposed &&
          revision == _selectionRevision &&
          (loaded.mode != _mode || loaded.preset != _preset)) {
        _mode = loaded.mode;
        _preset = loaded.preset;
        notifyListeners();
      }
    } catch (error) {
      debugPrint('应用主题载入失败，使用默认值：$error');
    }
  }

  void setMode(ThemeMode next) {
    if (_mode == next) return;
    _selectionRevision++;
    _mode = next;
    _scheduleSave();
    notifyListeners();
  }

  void setPreset(AppThemePreset next) {
    if (_preset == next) return;
    _selectionRevision++;
    _preset = next;
    _scheduleSave();
    notifyListeners();
  }

  /// 兼容直接按 `TerminalColorScheme` 切换的调用：自动映射到对应的明暗模式与主题预设。
  void select(TerminalColorScheme next) {
    final nextMode = next.isDark ? ThemeMode.dark : ThemeMode.light;
    final nextPreset =
        AppThemePreset.fromSchemeId(next.id) ?? AppThemePreset.oneHalf;
    if (_mode == nextMode && _preset == nextPreset) return;
    _selectionRevision++;
    _mode = nextMode;
    _preset = nextPreset;
    _scheduleSave();
    notifyListeners();
  }

  void _scheduleSave() {
    if (!persist) return;
    final modeToSave = _mode;
    final presetToSave = _preset;
    final schemeId = presetToSave.resolve(dark: isDark).id;
    _writes = _writes.then((_) => _save(modeToSave, presetToSave, schemeId));
  }

  Future<void> flush() => _writes;

  static String _encodeMode(ThemeMode mode) => switch (mode) {
    ThemeMode.system => 'system',
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
  };

  static ThemeMode? _decodeMode(Object? raw) => switch (raw) {
    'system' => ThemeMode.system,
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => null,
  };

  Future<({ThemeMode mode, AppThemePreset preset})> _readConfig(
    File target,
  ) async {
    final json = readConfigurationObject(
      jsonDecode(await target.readAsString()),
      name: '主题配置',
      currentVersion: 1,
    );
    final parsedMode = _decodeMode(json['mode']);
    final rawPreset = json['preset'];
    if (parsedMode != null && rawPreset is String && rawPreset.isNotEmpty) {
      return (mode: parsedMode, preset: AppThemePreset.fromId(rawPreset));
    }
    // 兼容旧版仅存 scheme 的配置文件，自动迁移到明暗模式 + 主题预设。
    final id = json['scheme'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('缺少主题配色标识');
    }
    final legacy = resolveTerminalColorScheme(id);
    return (
      mode: legacy.isDark ? ThemeMode.dark : ThemeMode.light,
      preset: AppThemePreset.fromSchemeId(legacy.id) ?? AppThemePreset.oneHalf,
    );
  }

  Future<void> _save(
    ThemeMode mode,
    AppThemePreset preset,
    String schemeId,
  ) async {
    try {
      final target = await _resolveFile();
      if (await target.exists()) await _readConfig(target);
      await replaceConfigurationFile(
        target,
        jsonEncode({
          'version': 1,
          'mode': _encodeMode(mode),
          'preset': preset.id,
          'scheme': schemeId,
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
    return file = File('${dir.path}/app_theme.json');
  }
}

/// 将 `AppThemeController` 向下传递给全应用组件树。
class AppThemeScope extends InheritedNotifier<AppThemeController> {
  const AppThemeScope({
    super.key,
    required AppThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppThemeController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppThemeScope>()?.notifier;
}

/// 构建拆分后的外观菜单：一级为「明暗模式」与「主题」，各自展开二级子菜单。
List<Widget> buildThemeMenuChildren({
  required ThemeMode mode,
  required AppThemePreset preset,
  required bool effectiveDark,
  required ValueChanged<ThemeMode> onModeChanged,
  required ValueChanged<AppThemePreset> onPresetChanged,
}) {
  Widget modeItem(ThemeMode option) {
    final selected = option == mode;
    return MenuItemButton(
      key: ValueKey('theme-mode-${option.name}'),
      onPressed: () => onModeChanged(option),
      style: MenuItemButton.styleFrom(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 0),
      ),
      trailingIcon: selected
          ? const Icon(Icons.check, size: 16)
          : const SizedBox(width: 16),
      child: Text(themeModeLabel(option)),
    );
  }

  Widget presetItem(AppThemePreset option) {
    final selected = option == preset;
    final preview = option.resolve(dark: effectiveDark);
    return MenuItemButton(
      key: ValueKey('theme-preset-${option.id}'),
      onPressed: () => onPresetChanged(option),
      style: MenuItemButton.styleFrom(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 14, 0),
      ),
      leadingIcon: ThemeColorSwatch(scheme: preview),
      trailingIcon: selected
          ? const Icon(Icons.check, size: 16)
          : const SizedBox(width: 16),
      child: Text(option.label),
    );
  }

  return [
    SubmenuButton(
      key: const ValueKey('theme-mode-submenu'),
      leadingIcon: const Icon(Icons.contrast, size: 16),
      menuChildren: [
        modeItem(ThemeMode.system),
        modeItem(ThemeMode.light),
        modeItem(ThemeMode.dark),
      ],
      child: const Text('明暗模式'),
    ),
    SubmenuButton(
      key: const ValueKey('theme-preset-submenu'),
      leadingIcon: const Icon(Icons.eco_outlined, size: 16),
      menuChildren: [
        for (final option in AppThemePreset.values) presetItem(option),
      ],
      child: const Text('主题'),
    ),
  ];
}

/// 主题配色预览色块（展示背景色、RX 色与 TX 色）。
class ThemeColorSwatch extends StatelessWidget {
  const ThemeColorSwatch({super.key, required this.scheme});

  final TerminalColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final bg = scheme.background ?? Theme.of(context).colorScheme.surface;
    final border = Theme.of(context).colorScheme.outlineVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: scheme.rx, shape: BoxShape.circle),
          ),
          const SizedBox(width: 3),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: scheme.tx, shape: BoxShape.circle),
          ),
        ],
      ),
    );
  }
}
