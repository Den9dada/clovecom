import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../platform/configuration_file.dart';
import 'app_design_tokens.dart';
import 'terminal_color_schemes.dart';
import 'traework_theme.dart';
import 'winc_theme_parser.dart';
import 'winc_themes.dart';

/// 主题配置文件当前版本号（version 2 对齐 Winc `theme` / `lightTheme` / `darkTheme`）。
const int currentThemeConfigVersion = 2;

String themeModeLabel(ThemeMode mode) => switch (mode) {
  ThemeMode.system => '系统',
  ThemeMode.light => '浅色',
  ThemeMode.dark => '深色',
};

/// 导入自定义 Winc 主题的结果。
@immutable
class WincThemeImportResult {
  const WincThemeImportResult({
    required this.theme,
    this.warnings = const [],
  });

  final WincThemeDefinition theme;
  final List<String> warnings;
}

/// 应用级主题配色控制器。
///
/// 采用 Winc 主题设计架构：
/// - `mode`（系统 / 浅色 / 深色）与 `lightThemeId`、`darkThemeId` 三键解耦；
/// - 内置 16 套 Winc 主题（8 浅色 + 8 深色），并扫描 `${appSupportDir}/themes/*.json`
///   加载用户自定义 Winc JSON/JSONC 主题（允许覆盖同名内置主题）。
class AppThemeController extends ChangeNotifier {
  AppThemeController({
    ThemeMode? initialMode,
    String? initialLightThemeId,
    String? initialDarkThemeId,
    Brightness? initialPlatformBrightness,
    this.file,
    this.themesDirectory,
    Future<Directory> Function()? directoryProvider,
    this.persist = true,
  }) : _mode = initialMode ?? ThemeMode.light,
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

  ThemeMode _mode;
  String _lightThemeId;
  String _darkThemeId;
  bool _platformDark;

  final Map<String, WincThemeDefinition> _customThemes = {};
  List<String> _lastLoadWarnings = const [];
  int _customRevision = 0;
  Future<void> _writes = Future<void>.value();
  int _selectionRevision = 0;
  bool _disposed = false;

  ThemeMode get mode => _mode;
  String get lightThemeId => _lightThemeId;
  String get darkThemeId => _darkThemeId;
  String get modeLabel => themeModeLabel(_mode);
  List<String> get lastLoadWarnings => _lastLoadWarnings;

  bool get isDark => switch (_mode) {
    ThemeMode.dark => true,
    ThemeMode.light => false,
    ThemeMode.system => _platformDark,
  };

  /// 当前浅色槽位生效的主题定义（若 ID 不存在或明暗不符则回退 `winc-day`）。
  WincThemeDefinition get lightTheme => _resolveThemeForBrightness(
    _lightThemeId,
    dark: false,
  );

  /// 当前深色槽位生效的主题定义（若 ID 不存在或明暗不符则回退 `winc-night`）。
  WincThemeDefinition get darkTheme => _resolveThemeForBrightness(
    _darkThemeId,
    dark: true,
  );

  /// 当前实际激活的 Winc 主题定义。
  WincThemeDefinition get activeTheme => isDark ? darkTheme : lightTheme;

  /// 当前主题对应的终端配色方案（供终端/串口视图与既有调用兼容使用）。
  TerminalColorScheme get scheme => activeTheme.toTerminalColorScheme();

  /// 返回指定明暗分类下的全部可用主题（内置列表按原顺序呈现，同名自定义主题原地覆盖，其余自定义主题追加在末尾）。
  List<WincThemeDefinition> themesForBrightness({required bool dark}) {
    final result = <WincThemeDefinition>[];
    final seen = <String>{};

    for (final builtIn in builtInWincThemes) {
      final override = _customThemes[builtIn.id];
      if (override != null) {
        seen.add(override.id);
        if (override.isDark == dark) {
          result.add(override);
        }
      } else if (builtIn.isDark == dark) {
        seen.add(builtIn.id);
        result.add(builtIn);
      }
    }

    final extraCustom = _customThemes.values
        .where((theme) => !seen.contains(theme.id) && theme.isDark == dark)
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    result.addAll(extraCustom);
    return List<WincThemeDefinition>.unmodifiable(result);
  }

  /// 按 ID 查找当前可用主题（自定义优先于内置）。
  WincThemeDefinition? findTheme(String id) =>
      _customThemes[id] ?? findBuiltInWincTheme(id);

  WincThemeDefinition _resolveThemeForBrightness(
    String id, {
    required bool dark,
  }) {
    final candidate = findTheme(id);
    if (candidate != null && candidate.isDark == dark) {
      return candidate;
    }
    return defaultWincTheme(dark: dark);
  }

  void updatePlatformBrightness(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    if (_platformDark == dark) return;
    _platformDark = dark;
    if (_mode == ThemeMode.system && !_disposed) {
      notifyListeners();
    }
  }

  /// 启动时先扫描自定义主题，再加载 `app_theme.json`。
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
          if (changed || _customThemes.isNotEmpty) {
            notifyListeners();
          }
        }
      } else if (!_disposed && _customThemes.isNotEmpty) {
        notifyListeners();
      }
    } catch (error) {
      debugPrint('应用主题载入失败，使用默认值：$error');
      if (!_disposed && _customThemes.isNotEmpty) {
        notifyListeners();
      }
    }
    return warnings;
  }

  /// 扫描 `${appSupportDir}/themes/*.json` 加载/刷新自定义主题。
  ///
  /// 单个损坏文件会被跳过并记录到返回告警中，不阻断启动与其他主题。
  Future<List<String>> reloadCustomThemes({bool notify = true}) async {
    final warnings = <String>[];
    final nextCustom = <String, WincThemeDefinition>{};
    try {
      final dir = await _resolveThemesDirectory(createIfMissing: false);
      if (await dir.exists()) {
        final entries = await dir.list(followLinks: false).toList();
        final files = entries.whereType<File>().where(
          (entry) => entry.path.toLowerCase().endsWith('.json'),
        ).toList()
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
    if (notify && !_disposed) {
      notifyListeners();
    }
    return _lastLoadWarnings;
  }

  /// 导入外部 Winc 主题 JSON 文件，校验后复制到 `themes/` 目录并自动应用到对应明暗槽位。
  Future<WincThemeImportResult> importCustomThemeFile(File sourceFile) async {
    final id = p.basenameWithoutExtension(sourceFile.path).trim();
    if (id.isEmpty) {
      throw const FormatException('主题文件名无效');
    }
    final content = await sourceFile.readAsString();
    // 先校验再落盘，防止写入损坏文件。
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
    if (!_disposed) {
      notifyListeners();
    }
    return WincThemeImportResult(
      theme: loaded,
      warnings: preview.warnings,
    );
  }

  /// 将指定主题（默认当前激活主题）导出为标准 Winc JSON 模板。
  Future<File> exportThemeTemplate(
    File destination, {
    WincThemeDefinition? theme,
  }) async {
    final target = theme ?? activeTheme;
    final formatted = const JsonEncoder.withIndent('  ').convert(
      target.toWincJson(),
    );
    await destination.parent.create(recursive: true);
    await destination.writeAsString('$formatted\n');
    return destination;
  }

  /// 确保自定义主题目录存在并返回。
  Future<Directory> ensureThemesDirectory() =>
      _resolveThemesDirectory(createIfMissing: true);

  void setMode(ThemeMode next) {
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

  static String _encodeMode(ThemeMode mode) => switch (mode) {
    ThemeMode.system => 'auto',
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
  };

  static ThemeMode? _decodeMode(Object? raw) => switch (raw) {
    'auto' || 'system' => ThemeMode.system,
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => null,
  };

  Future<({ThemeMode mode, String lightThemeId, String darkThemeId})>
  _readConfig(File target) async {
    final decoded = jsonDecode(await target.readAsString());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('主题配置必须是 JSON 对象');
    }
    final version = decoded['version'];
    if (version == currentThemeConfigVersion) {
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

    // 兼容迁移旧版 version: 1 配置。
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
      final legacy = resolveTerminalColorScheme(legacySchemeId);
      return (
        mode: legacy.isDark ? ThemeMode.dark : ThemeMode.light,
        lightThemeId: defaultWincLightThemeId,
        darkThemeId: defaultWincDarkThemeId,
      );
    }

    throw FormatException('不支持的主题配置版本：$version');
  }

  Future<void> _save(
    ThemeMode mode,
    String lightThemeId,
    String darkThemeId,
  ) async {
    try {
      final target = await _resolveFile();
      if (await target.exists()) await _readConfig(target);
      await replaceConfigurationFile(
        target,
        jsonEncode({
          'version': currentThemeConfigVersion,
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
    final dir = explicit ??
        Directory(p.join((await _directoryProvider()).path, 'themes'));
    if (createIfMissing && !await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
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

/// 构建 Winc 风格外观菜单：
/// - 顶部：明暗模式（系统 / 浅色 / 深色）
/// - 中部：浅色主题与深色主题独立子菜单（按系列分组并附三色块预览）
/// - 底部：自定义主题导入、模板导出、打开目录与刷新入口
List<Widget> buildThemeMenuChildren({
  required ThemeMode mode,
  required String lightThemeId,
  required String darkThemeId,
  required List<WincThemeDefinition> lightThemes,
  required List<WincThemeDefinition> darkThemes,
  required ValueChanged<ThemeMode> onModeChanged,
  required ValueChanged<String> onLightThemeChanged,
  required ValueChanged<String> onDarkThemeChanged,
  VoidCallback? onImportTheme,
  VoidCallback? onExportTemplate,
  VoidCallback? onOpenThemesDir,
  VoidCallback? onReloadThemes,
}) {
  final compactItemStyle = ButtonStyle(
    padding: const WidgetStatePropertyAll(
      EdgeInsetsDirectional.fromSTEB(10, 0, 10, 0),
    ),
    minimumSize: const WidgetStatePropertyAll(Size(0, 30)),
    maximumSize: const WidgetStatePropertyAll(Size(double.infinity, 30)),
    visualDensity: VisualDensity.compact,
    shape: const WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
    ),
    side: const WidgetStatePropertyAll(BorderSide.none),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
  );
  const compactMenuStyle = MenuStyle(
    padding: WidgetStatePropertyAll(EdgeInsets.all(4)),
  );

  Widget modeItem(ThemeMode option) {
    final selected = option == mode;
    return _SelectableThemeMenuItem(
      itemKey: ValueKey('theme-mode-${option.name}'),
      selected: selected,
      onPressed: () => onModeChanged(option),
      child: Text(themeModeLabel(option)),
    );
  }

  List<Widget> buildGroupedThemeItems({
    required List<WincThemeDefinition> themes,
    required String selectedId,
    required ValueChanged<String> onSelected,
    required String keyPrefix,
  }) {
    final grouped = <WincThemeSeries, List<WincThemeDefinition>>{};
    for (final theme in themes) {
      grouped.putIfAbsent(theme.series, () => []).add(theme);
    }

    final items = <Widget>[];
    const order = [
      WincThemeSeries.winc,
      WincThemeSeries.classic,
      WincThemeSeries.veil,
      WincThemeSeries.custom,
    ];
    for (final series in order) {
      final list = grouped[series];
      if (list == null || list.isEmpty) continue;
      if (items.isNotEmpty) {
        items.add(const ExcludeSemantics(child: Divider(height: 6)));
      }
      items.add(_ThemeMenuSectionHeader(label: series.label));
      for (final theme in list) {
        final selected = theme.id == selectedId;
        items.add(
          _SelectableThemeMenuItem(
            itemKey: ValueKey('$keyPrefix-${theme.id}'),
            selected: selected,
            leadingIcon: ThemeColorSwatch(theme: theme),
            onPressed: () => onSelected(theme.id),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(theme.name),
                if (theme.isCustom) ...[
                  const SizedBox(width: 6),
                  const _CustomThemeBadge(),
                ],
              ],
            ),
          ),
        );
      }
    }
    return items;
  }

  final hasCustomActions =
      onImportTheme != null ||
      onExportTemplate != null ||
      onOpenThemesDir != null ||
      onReloadThemes != null;

  return [
    ExcludeSemantics(
      child: SubmenuButton(
        key: const ValueKey('theme-mode-submenu'),
        style: compactItemStyle,
        menuStyle: compactMenuStyle,
        leadingIcon: const Icon(Icons.contrast, size: 16),
        menuChildren: [
          modeItem(ThemeMode.system),
          modeItem(ThemeMode.light),
          modeItem(ThemeMode.dark),
        ],
        child: const Text('明暗模式'),
      ),
    ),
    ExcludeSemantics(
      child: SubmenuButton(
        key: const ValueKey('theme-light-submenu'),
        style: compactItemStyle,
        menuStyle: compactMenuStyle,
        leadingIcon: const Icon(Icons.light_mode_outlined, size: 16),
        menuChildren: buildGroupedThemeItems(
          themes: lightThemes,
          selectedId: lightThemeId,
          onSelected: onLightThemeChanged,
          keyPrefix: 'theme-light',
        ),
        child: const Text('浅色主题'),
      ),
    ),
    ExcludeSemantics(
      child: SubmenuButton(
        key: const ValueKey('theme-dark-submenu'),
        style: compactItemStyle,
        menuStyle: compactMenuStyle,
        leadingIcon: const Icon(Icons.dark_mode_outlined, size: 16),
        menuChildren: buildGroupedThemeItems(
          themes: darkThemes,
          selectedId: darkThemeId,
          onSelected: onDarkThemeChanged,
          keyPrefix: 'theme-dark',
        ),
        child: const Text('深色主题'),
      ),
    ),
    if (hasCustomActions) const ExcludeSemantics(child: Divider(height: 6)),
    if (onImportTheme != null)
      ExcludeSemantics(
        child: MenuItemButton(
          key: const ValueKey('theme-action-import'),
          requestFocusOnHover: false,
          style: compactItemStyle,
          leadingIcon: const Icon(Icons.file_upload_outlined, size: 16),
          onPressed: onImportTheme,
          child: const Text('导入主题 JSON…'),
        ),
      ),
    if (onExportTemplate != null)
      ExcludeSemantics(
        child: MenuItemButton(
          key: const ValueKey('theme-action-export'),
          requestFocusOnHover: false,
          style: compactItemStyle,
          leadingIcon: const Icon(Icons.file_download_outlined, size: 16),
          onPressed: onExportTemplate,
          child: const Text('导出当前主题模板…'),
        ),
      ),
    if (onOpenThemesDir != null)
      ExcludeSemantics(
        child: MenuItemButton(
          key: const ValueKey('theme-action-open-dir'),
          requestFocusOnHover: false,
          style: compactItemStyle,
          leadingIcon: const Icon(Icons.folder_open_outlined, size: 16),
          onPressed: onOpenThemesDir,
          child: const Text('打开主题目录'),
        ),
      ),
    if (onReloadThemes != null)
      ExcludeSemantics(
        child: MenuItemButton(
          key: const ValueKey('theme-action-reload'),
          requestFocusOnHover: false,
          style: compactItemStyle,
          leadingIcon: const Icon(Icons.refresh, size: 16),
          onPressed: onReloadThemes,
          child: const Text('刷新自定义主题'),
        ),
      ),
  ];
}

class _SelectableThemeMenuItem extends StatelessWidget {
  const _SelectableThemeMenuItem({
    required this.itemKey,
    required this.selected,
    required this.onPressed,
    required this.child,
    this.leadingIcon,
  });

  final Key itemKey;
  final bool selected;
  final VoidCallback onPressed;
  final Widget child;
  final Widget? leadingIcon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ExcludeSemantics(
      child: MenuItemButton(
        key: itemKey,
        requestFocusOnHover: false,
        onPressed: onPressed,
        leadingIcon: leadingIcon,
        style: ButtonStyle(
          padding: const WidgetStatePropertyAll(
            EdgeInsetsDirectional.fromSTEB(10, 0, 12, 0),
          ),
          minimumSize: const WidgetStatePropertyAll(Size(0, 30)),
          maximumSize: const WidgetStatePropertyAll(Size(double.infinity, 30)),
          visualDensity: VisualDensity.compact,
          shape: const WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
          ),
          side: const WidgetStatePropertyAll(BorderSide.none),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          foregroundColor: WidgetStatePropertyAll(
            selected ? tokens.accentPrimary : tokens.textPrimary,
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (selected) {
              if (states.contains(WidgetState.pressed) ||
                  states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused)) {
                return tokens.accentPrimary.withValues(
                  alpha: tokens.isDark ? 0.22 : 0.18,
                );
              }
              return tokens.accentSubtle;
            }
            if (states.contains(WidgetState.pressed)) return tokens.bgActive;
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)) {
              return tokens.bgHover;
            }
            return Colors.transparent;
          }),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(
            color: selected ? tokens.accentPrimary : tokens.textPrimary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _ThemeMenuSectionHeader extends StatelessWidget {
  const _ThemeMenuSectionHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
        child: Text(
          label,
          style: TextStyle(
            fontSize: TraeWorkFontSizes.bodySm,
            fontWeight: FontWeight.w600,
            color: tokens.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _CustomThemeBadge extends StatelessWidget {
  const _CustomThemeBadge();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: tokens.accentSubtle,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: tokens.accentBorder, width: 0.75),
      ),
      child: Text(
        '自定义',
        style: TextStyle(
          fontSize: TraeWorkFontSizes.bodyXs,
          color: tokens.accentPrimary,
          height: 1.2,
        ),
      ),
    );
  }
}

/// 主题配色预览色块（展示卡片底色、强调色、关键字色与字符串色）。
class ThemeColorSwatch extends StatelessWidget {
  const ThemeColorSwatch({super.key, this.theme, this.scheme})
    : assert(theme != null || scheme != null, '必须提供 theme 或 scheme');

  final WincThemeDefinition? theme;
  final TerminalColorScheme? scheme;

  @override
  Widget build(BuildContext context) {
    final bg =
        theme?.tokens.card ??
        scheme?.background ??
        Theme.of(context).colorScheme.surface;
    final dot1 = theme?.tokens.accent ?? scheme!.rx;
    final dot2 = theme?.tokens.syntax[1] ?? scheme!.tx;
    final dot3 = theme?.tokens.syntax[3];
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
          _dot(dot1),
          const SizedBox(width: 3),
          _dot(dot2),
          if (dot3 != null) ...[
            const SizedBox(width: 3),
            _dot(dot3),
          ],
        ],
      ),
    );
  }

  Widget _dot(Color color) => Container(
    width: 6,
    height: 6,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}
