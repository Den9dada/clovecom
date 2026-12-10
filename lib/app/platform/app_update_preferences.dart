import 'dart:convert';
import 'dart:io';

import '../application/app_update.dart';
import 'package:clovecom_core/shared/platform/configuration_file.dart';

/// 与通信配置分开保存，重启应用后仍沿用用户的自动检查间隔选择。
class AppUpdatePreferences {
  AppUpdatePreferences(this.file);
  final File file;

  Future<AppUpdateInterval> load() async {
    try {
      return await _readInterval();
    } on FileSystemException {
      // 首次启动或配置不可读时使用默认间隔，不阻止启动。
    } on FormatException {
      // 配置损坏或来自更高版本时使用默认间隔。
    }
    return AppUpdateInterval.sixHours;
  }

  Future<void> save(AppUpdateInterval value) async {
    if (await file.exists()) await _readInterval();
    await replaceConfigurationFile(
      file,
      jsonEncode({'version': 1, 'checkInterval': value.name}),
    );
  }

  Future<AppUpdateInterval> _readInterval() async {
    final json = readConfigurationObject(
      jsonDecode(await file.readAsString()),
      name: '更新偏好',
      currentVersion: 1,
    );
    for (final value in AppUpdateInterval.values) {
      if (value.name == json['checkInterval']) return value;
    }
    throw const FormatException('缺少有效的更新检查间隔');
  }
}
