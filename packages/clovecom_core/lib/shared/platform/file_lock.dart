import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// 基于操作系统独占文件锁（`FileLock.exclusive`）的跨进程串行保护。
///
/// 锁文件存放于系统临时目录 `.clovecom-locks/<sha256>.lock`，按目标绝对路径哈希映射，
/// 既保证 GUI 与 CLI 跨进程严格互斥，又不会在用户导出目录或配置目录残留 `.lock` 旁车文件。
Future<T> withCrossProcessFileLock<T>(
  File target,
  Future<T> Function() action, {
  Duration timeout = const Duration(seconds: 5),
  Duration retryInterval = const Duration(milliseconds: 25),
}) async {
  final normalized = p.normalize(target.absolute.path);
  final keySource = Platform.isWindows ? normalized.toLowerCase() : normalized;
  final digest = sha256.convert(utf8.encode(keySource)).toString();
  final lockDir = Directory(p.join(Directory.systemTemp.path, '.clovecom-locks'));
  await lockDir.create(recursive: true);
  final lockFile = File(p.join(lockDir.path, '$digest.lock'));
  final deadline = DateTime.now().add(timeout);
  RandomAccessFile? handle;

  while (true) {
    try {
      handle = await lockFile.open(mode: FileMode.writeOnlyAppend);
      await handle.lock(FileLock.exclusive);
      break;
    } on FileSystemException catch (error) {
      if (handle != null) {
        try {
          await handle.close();
        } on FileSystemException {
          // 忽略关闭竞争异常
        }
        handle = null;
      }
      if (!DateTime.now().isBefore(deadline)) {
        throw FileSystemException(
          '等待跨进程配置锁超时（${timeout.inMilliseconds}ms）：${target.path}',
          target.path,
          error.osError,
        );
      }
      await Future<void>.delayed(retryInterval);
    }
  }

  try {
    return await action();
  } finally {
    try {
      await handle.unlock();
    } on FileSystemException {
      // 忽略解锁异常
    }
    try {
      await handle.close();
    } on FileSystemException {
      // 忽略关闭异常
    }
  }
}
