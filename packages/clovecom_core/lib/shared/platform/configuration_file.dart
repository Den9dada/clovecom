import 'dart:io';

import 'file_lock.dart';

Map<String, dynamic> readConfigurationObject(
  Object? value, {
  required String name,
  required int currentVersion,
}) {
  if (value is! Map<String, dynamic>) {
    throw FormatException('$name 必须是 JSON 对象');
  }
  final version = value['version'];
  if (version is! int || version != currentVersion) {
    throw FormatException('$name 版本不受支持：$version');
  }
  return value;
}

Future<void> replaceConfigurationFile(File target, String contents) async {
  await withCrossProcessFileLock(target, () async {
    await target.parent.create(recursive: true);
    final staging = await target.parent.createTemp('.clovecom-config-');
    try {
      final pending = File.fromUri(staging.uri.resolve('configuration.json'));
      await pending.writeAsString(contents, flush: true);
      // 同一文件系统内替换，失败时保留原文件。
      await pending.rename(target.absolute.path);
    } finally {
      try {
        await staging.delete(recursive: true);
      } on FileSystemException {
        // 清理失败时保留原保存结果。
      }
    }
  });
}
