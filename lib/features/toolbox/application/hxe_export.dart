import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:clovecom/shared/l10n/l10n.dart';
import 'package:clovecom_core/shared/binary/binary_file.dart';
import 'package:clovecom_core/shared/binary/byte_source.dart';
import 'package:clovecom_core/shared/binary/hex_writer.dart';
import 'package:path/path.dart' as p;

import '../domain/bin_file_entry.dart';

enum ExistingFilesChoice { overwrite, skip, cancel }

typedef DecideExistingFiles = Future<ExistingFilesChoice> Function(List<String> paths);

enum HxeExportStatus { saved, skipped, failed }

typedef HxeExportItem = ({
  String source, String target, HxeExportStatus status, String? error,
});

final class HxeExportReport {
  const HxeExportReport({this.items = const [], this.error, this.cancelled = false});
  final List<HxeExportItem> items;
  final String? error;
  final bool cancelled;

  int get saved => items.where((e) => e.status == HxeExportStatus.saved).length;
  int get skipped => items.where((e) => e.status == HxeExportStatus.skipped).length;
  Iterable<HxeExportItem> get failures =>
      items.where((e) => e.status == HxeExportStatus.failed);
}

/// 单份和批量导出共用一条路径。先固定全部文档，再执行任何异步预检。
final class _Output {
  _Output(this.file, this.path, int? baseAddress)
    : bytes = file.takeExportSnapshot(), base = baseAddress ?? file.baseAddress;

  final BinFileEntry file;
  final String path;
  final List<int> bytes;
  final int base;
  BinaryOutputTarget? expected;
  String? error;

  HxeExportItem result(HxeExportStatus status) =>
      (source: file.path, target: path, status: status, error: error);
}

abstract final class HxeExport {
  static Future<HxeExportReport> run({
    required List<BinFileEntry> files,
    required String destination,
    required bool batch,
    required bool hex,
    required bool skipHoles,
    int? baseAddress,
    DecideExistingFiles? decideExisting,
  }) async {
    final l10n = AppL10n.current;
    final outputs = [
      for (final file in files)
        _Output(file,
          batch ? p.join(destination, '${p.basenameWithoutExtension(file.name)}.${hex ? 'hex' : 'bin'}') : destination,
          baseAddress),
    ];
    final targets = <String, List<_Output>>{};
    var blocked = false;
    for (final output in outputs) {
      if (hex && !HexWriter.fitsAddressSpace(output.bytes, output.base, skipHoles: skipHoles)) {
        output.error = l10n.hxeInvalidAddress;
        blocked = true;
      }
      var resolved = p.normalize(p.absolute(output.path));
      try {
        resolved = await BinaryOutputTarget.resolve(File(output.path));
      } on FileSystemException catch (e) {
        output.error ??= e.message;
      }
      final key = Platform.isWindows ? resolved.toLowerCase() : resolved;
      (targets[key] ??= []).add(output);
    }
    for (final group in targets.values.where((group) => group.length > 1)) {
      blocked = true;
      for (final output in group) {
        output.error = l10n.hxeTargetCollision;
      }
    }
    if (blocked) {
      return HxeExportReport(
        error: l10n.hxePreflightFailed,
        items: [
          for (final o in outputs)
            o.result(o.error == null ? HxeExportStatus.skipped : HxeExportStatus.failed),
        ],
      );
    }

    final existing = <String>[];
    for (final output in outputs) {
      if (output.error != null) continue;
      try {
        final expected = await BinaryOutputTarget.capture(File(output.path));
        final key = Platform.isWindows ? expected.path.toLowerCase() : expected.path;
        if (targets[key]?.single != output) {
          output.error = l10n.hxeDestinationChanged;
          continue;
        }
        output.expected = expected;
        if (expected.exists) existing.add(output.path);
      } on FileSystemException catch (e) {
        output.error = e.message;
      }
    }
    // 单文件的系统保存对话框已询问是否覆盖。批量导出未得到授权时默认取消。
    var choice = ExistingFilesChoice.overwrite;
    if (batch && existing.isNotEmpty) {
      choice = await decideExisting?.call(List.unmodifiable(existing)) ??
          ExistingFilesChoice.cancel;
      if (choice == ExistingFilesChoice.cancel) {
        return const HxeExportReport(cancelled: true);
      }
    }

    final items = <HxeExportItem>[];
    for (final output in outputs) {
      final expected = output.expected;
      if (expected == null) {
        items.add(output.result(HxeExportStatus.failed));
        continue;
      }
      if (expected.exists && choice == ExistingFilesChoice.skip) {
        items.add(output.result(HxeExportStatus.skipped));
        continue;
      }
      try {
        if (hex) {
          await writeHexSnapshot(output.bytes, output.path, output.base,
              skipHoles: skipHoles, expected: expected);
        } else {
          await writeBinaryFile(File(output.path), output.bytes, expected: expected);
        }
        output.file.markSaved(output.bytes);
        items.add(output.result(HxeExportStatus.saved));
      } catch (e) {
        output.error = e is BinaryOutputChanged ? l10n.hxeDestinationChanged : '$e';
        items.add(output.result(HxeExportStatus.failed));
      }
    }
    return HxeExportReport(items: List.unmodifiable(items));
  }

  /// 稀疏快照只传输有效片段，连续文件使用可转移的紧凑缓冲区。
  static Future<void> writeHexSnapshot(List<int> snapshot, String path, int base, {
    bool skipHoles = false,
    BinaryOutputTarget? expected,
  }) {
    if (!HexWriter.fitsAddressSpace(snapshot, base, skipHoles: skipHoles)) {
      throw FormatException(AppL10n.current.hxeInvalidAddress);
    }
    if (snapshot is SparseBytes) {
      return Isolate.run(() => HexWriter.writeToFile(
        snapshot, path, baseAddress: base, skipHoles: skipHoles, expected: expected,
      ));
    }
    final data = TransferableTypedData.fromList([
      snapshot is Uint8List ? snapshot : Uint8List.fromList(snapshot),
    ]);
    return _writeDenseHex(data, path, base, expected);
  }

  static Future<void> _writeDenseHex(
    TransferableTypedData data, String path, int base, BinaryOutputTarget? expected,
  ) => Isolate.run(() => HexWriter.writeToFile(
    data.materialize().asUint8List(), path, baseAddress: base, expected: expected,
  ));
}
