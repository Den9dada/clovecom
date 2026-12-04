import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../../shared/platform/configuration_file.dart';
import 'communication_sessions.dart';

/// 快捷指令独立配置文件存储接口（与会话布局解耦，方便单独导入导出）。
abstract class QuickCommandsStore {
  Future<List<SessionQuickCommand>?> load();
  Future<void> save(List<SessionQuickCommand> commands);
}

/// 基于应用数据目录 `quick_commands.json` 的独立快捷指令持久化存储。
class FileQuickCommandsStore implements QuickCommandsStore {
  FileQuickCommandsStore({Future<File> Function()? resolveFile})
    : _resolveFile = resolveFile ?? _defaultFile;

  final Future<File> Function() _resolveFile;

  static Future<File> _defaultFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/quick_commands.json');
  }

  @override
  Future<List<SessionQuickCommand>?> load() async {
    final file = await _resolveFile();
    if (!await file.exists()) return null;
    final raw = await file.readAsString();
    return decodeQuickCommandsJson(raw);
  }

  @override
  Future<void> save(List<SessionQuickCommand> commands) async {
    final file = await _resolveFile();
    if (await file.exists()) {
      decodeQuickCommandsJson(await file.readAsString());
    }
    await replaceConfigurationFile(file, encodeQuickCommandsJson(commands));
  }
}

/// 编码快捷指令列表为标准可导出的 JSON 文本。
String encodeQuickCommandsJson(List<SessionQuickCommand> commands) {
  return const JsonEncoder.withIndent('  ').convert({
    'version': 1,
    'commands': [for (final cmd in commands) cmd.toJson()],
  });
}

/// 解析当前版本的快捷指令配置文件。
List<SessionQuickCommand> decodeQuickCommandsJson(String raw) {
  final root = readConfigurationObject(
    jsonDecode(raw.replaceFirst(RegExp(r'^\uFEFF'), '')),
    name: '快捷指令配置',
    currentVersion: 1,
  );
  final rawList = root['commands'];
  if (rawList is! List) {
    throw const FormatException('快捷指令配置文件缺少 commands 列表');
  }

  return [
    for (final item in rawList)
      SessionQuickCommand.fromJson(item) ??
          (throw const FormatException('包含无效的快捷指令')),
  ];
}
