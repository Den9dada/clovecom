import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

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
    if (raw.trim().isEmpty) return const [];
    return decodeQuickCommandsJson(raw);
  }

  @override
  Future<void> save(List<SessionQuickCommand> commands) async {
    final file = await _resolveFile();
    await file.parent.create(recursive: true);
    final pending = File('${file.path}.tmp');
    await pending.writeAsString(encodeQuickCommandsJson(commands), flush: true);
    await pending.rename(file.path);
  }
}

/// 编码快捷指令列表为标准可导出的 JSON 文本。
String encodeQuickCommandsJson(List<SessionQuickCommand> commands) {
  return const JsonEncoder.withIndent('  ').convert({
    'version': 1,
    'commands': [for (final cmd in commands) cmd.toJson()],
  });
}

/// 解析快捷指令配置文件 JSON（兼容 `{version, commands}` 对象与纯数组）。
List<SessionQuickCommand> decodeQuickCommandsJson(String raw) {
  final decoded = jsonDecode(raw.replaceFirst(RegExp(r'^\uFEFF'), ''));
  final List rawList;
  if (decoded is Map<String, dynamic>) {
    final list = decoded['commands'];
    if (list is! List) {
      throw const FormatException('快捷指令配置文件缺少 commands 列表');
    }
    rawList = list;
  } else if (decoded is List) {
    rawList = decoded;
  } else {
    throw const FormatException('快捷指令配置文件必须是 JSON 对象或数组');
  }

  return [
    for (final item in rawList) ?SessionQuickCommand.fromJson(item),
  ];
}
