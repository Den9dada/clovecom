import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'byte_source.dart';

/// 保存覆盖确认时的目标。只持有文件特征，不持有打开的句柄或文件内容。
final class BinaryOutputTarget {
  const BinaryOutputTarget._(this.path, this._stamp);

  final String path;
  final ({int size, DateTime changed, DateTime modified, Digest digest})? _stamp;
  bool get exists => _stamp != null;

  /// 先解析链接，避免名称不同的两个输出指向同一文件。
  static Future<String> resolve(File file) async {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type != FileSystemEntityType.notFound) {
      return p.normalize(await file.resolveSymbolicLinks());
    }
    return p.join(await file.parent.resolveSymbolicLinks(), p.basename(file.path));
  }

  static Future<BinaryOutputTarget> capture(File file) async {
    final path = await resolve(file);
    final target = File(path);
    final stat = await target.stat();
    if (stat.type == FileSystemEntityType.notFound) {
      return BinaryOutputTarget._(path, null);
    }
    if (stat.type != FileSystemEntityType.file) {
      throw FileSystemException('目标不是普通文件', file.path);
    }
    // 时间戳粒度可能不足以区分等长覆盖，分块读取摘要，不物化大文件。
    final digest = stat.size < 256 * 1024
        ? await _digest(path)
        : await Isolate.run(() => _digest(path));
    return BinaryOutputTarget._(path, (
      size: stat.size,
      changed: stat.changed,
      modified: stat.modified,
      digest: digest,
    ));
  }

  static Future<Digest> _digest(String path) =>
      sha256.bind(File(path).openRead()).single;

  Future<void> _check(File file) async {
    final current = await capture(file);
    if (current.path != path || current._stamp != _stamp) {
      throw BinaryOutputChanged(file.path);
    }
  }
}

final class BinaryOutputChanged extends FileSystemException {
  const BinaryOutputChanged(String path) : super('确认后导出目标已变化', path);
}

/// 在目标所在卷完成写入，关闭输入输出句柄后再替换，允许原地转换。
/// 目标是符号链接时保留链接本身。只清理本次创建的临时文件及空目录。
Future<T> writeBinaryOutput<T>(
  File file,
  Future<T> Function(File pending) write, {
  BinaryOutputTarget? expected,
}) async {
  final target = expected != null
      ? File(expected.path)
      : await FileSystemEntity.isLink(file.path)
      ? File(await file.resolveSymbolicLinks())
      : file.absolute;
  final staging = await target.parent.createTemp('.clovecom-bin-');
  final pending = File.fromUri(staging.uri.resolve('output'));
  try {
    final result = await write(pending);
    // 写临时文件可能很久，必须在最终替换前再次核对。
    if (expected != null) {
      await expected._check(file);
      if (!expected.exists) {
        // 独占创建，避免把复核之后才出现的另一个文件直接替换掉。
        try {
          await target.create(exclusive: true);
        } on PathExistsException {
          throw BinaryOutputChanged(file.path);
        }
      }
    }
    try {
      await pending.rename(target.path);
    } on FileSystemException {
      if (expected != null && !expected.exists && (await target.stat()).size == 0) {
        await target.delete();
      }
      rethrow;
    }
    return result;
  } finally {
    try {
      if (await pending.exists()) await pending.delete();
      await staging.delete();
    } on FileSystemException {
      // 不用暂存目录的清理错误覆盖实际写入结果。
    }
  }
}

/// 将逻辑字节完整写入 BIN。稀疏镜像按块补齐空洞，避免 File 一次性转换整个列表。
Future<void> writeBinaryFile(File file, List<int> bytes, {
  bool flush = false,
  BinaryOutputTarget? expected,
}) {
  if (bytes is SparseBytes) {
    return writeByteSourceFile(file, bytes, flush: flush, expected: expected);
  }
  return writeBinaryOutput(file, (pending) async {
    await pending.writeAsBytes(bytes, flush: flush);
  }, expected: expected);
}

Future<void> writeByteSourceFile(
  File file,
  ByteSource source, {
  bool flush = true,
  BinaryOutputTarget? expected,
}) => writeBinaryOutput(file, (pending) async {
  final output = await pending.open(mode: FileMode.write);
  try {
    await for (final chunk in source.openStream()) {
      await output.writeFrom(chunk);
    }
    if (flush) await output.flush();
  } finally {
    await output.close();
  }
}, expected: expected);
