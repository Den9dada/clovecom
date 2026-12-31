import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clovecom_core/shared/platform/configuration_file.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

/// 应用界面语言偏好。
enum AppLanguagePreference {
  /// 跟随系统语言：中文系统使用简体中文，其余回退为英文。
  system,

  /// 简体中文。
  zh,

  /// English。
  en,
}

/// 将界面语言偏好独立持久化至 `app_locale.json`，沿用原子写入。
class AppLocalePreferences {
  AppLocalePreferences(this.file);

  final File file;

  Future<AppLanguagePreference> load() async {
    try {
      return await _readPreference();
    } on FileSystemException {
      // 首次启动或文件不可读时回退默认设置，不阻塞启动。
    } on FormatException {
      // 文件损坏或来自更高版本时回退默认设置。
    }
    return AppLanguagePreference.system;
  }

  Future<void> save(AppLanguagePreference value) async {
    await replaceConfigurationFile(
      file,
      jsonEncode({'version': 1, 'language': value.name}),
    );
  }

  Future<AppLanguagePreference> _readPreference() async {
    final json = readConfigurationObject(
      jsonDecode(await file.readAsString()),
      name: '语言偏好',
      currentVersion: 1,
    );
    final raw = json['language'];
    for (final value in AppLanguagePreference.values) {
      if (value.name == raw) return value;
    }
    throw const FormatException('缺少有效的界面语言配置');
  }
}

/// 管理应用当前语言偏好，支持即时热切换与异步落盘。
class AppLocaleController extends ChangeNotifier {
  AppLocaleController({
    AppLanguagePreference initialPreference = AppLanguagePreference.system,
    Future<File> Function()? resolveFile,
  }) : _preference = initialPreference,
       _resolveFile = resolveFile ?? _defaultLocaleFile;

  final Future<File> Function() _resolveFile;
  AppLanguagePreference _preference;
  Future<void> _pendingWrite = Future<void>.value();
  bool _loaded = false;
  bool _disposed = false;

  AppLanguagePreference get preference => _preference;
  bool get loaded => _loaded;

  /// 传给根组件 [FluentApp.locale] 的值；`system` 返回 `null` 交由
  /// [resolveLocale] 根据系统语言解析。
  Locale? get effectiveLocale => switch (_preference) {
    AppLanguagePreference.system => null,
    AppLanguagePreference.zh => const Locale('zh'),
    AppLanguagePreference.en => const Locale('en'),
  };

  /// 系统语言解析回调：中文系语言命中 `zh`，其余统一回退 `en`。
  static Locale resolveLocale(
    Locale? deviceLocale,
    Iterable<Locale> supportedLocales,
  ) {
    final code = deviceLocale?.languageCode.toLowerCase();
    if (code == 'zh') return const Locale('zh');
    return const Locale('en');
  }

  Future<void> load() async {
    try {
      final file = await _resolveFile();
      final loaded = await AppLocalePreferences(file).load();
      if (_disposed) return;
      _loaded = true;
      if (loaded != _preference) {
        _preference = loaded;
        notifyListeners();
      }
    } catch (_) {
      _loaded = true;
    }
  }

  void setPreference(AppLanguagePreference value) {
    if (_preference == value) return;
    _preference = value;
    notifyListeners();
    _enqueueWrite(value);
  }

  void _enqueueWrite(AppLanguagePreference value) {
    _pendingWrite = _pendingWrite
        .catchError((Object _) {})
        .then((_) async {
          final file = await _resolveFile();
          await AppLocalePreferences(file).save(value);
        })
        .catchError((Object error) {
          debugPrint('保存语言偏好失败：$error');
        });
  }

  Future<void> flush() => _pendingWrite.catchError((Object _) {});

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  static Future<File> _defaultLocaleFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/app_locale.json');
  }
}

/// 向子树暴露 [AppLocaleController]，供设置页与语言相关组件读取或切换语言。
class AppLocaleScope extends InheritedNotifier<AppLocaleController> {
  const AppLocaleScope({
    super.key,
    required AppLocaleController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppLocaleController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AppLocaleScope>()
      ?.notifier;

  static AppLocaleController of(BuildContext context) {
    final controller = maybeOf(context);
    assert(controller != null, '未在上下文中找到 AppLocaleScope');
    return controller!;
  }
}
