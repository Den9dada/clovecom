import 'dart:io';
import 'dart:isolate';

import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:flutter/foundation.dart';

import '../domain/bin_edit_operation.dart';
import '../domain/bin_file_entry.dart';
import 'package:clovecom_core/shared/binary/hex_parser.dart';
import 'package:clovecom_core/shared/binary/hex_text_parser.dart';
import 'package:clovecom_core/shared/binary/hex_writer.dart';

/// HxE（十六进制编辑器）状态与命令模型：
/// 统一支持 HEX / BIN 文件导入、多标签页切换、字节/选区编辑撤销以及单文件/批量 HEX/BIN 导出。
class HxeViewModel extends ChangeNotifier {
  final List<BinFileEntry> _files = [];
  final Set<String> _pendingPaths = <String>{};
  int? _activeFileIndex;
  String? _lastError;
  bool _disposed = false;

  List<BinFileEntry> get files => List.unmodifiable(_files);
  int? get activeFileIndex => _activeFileIndex;

  BinFileEntry? get activeFile {
    final i = _activeFileIndex;
    if (i == null || i < 0 || i >= _files.length) return null;
    return _files[i];
  }

  // 空态返回规范化 const 空列表，供查看器域的 Selector 做廉价身份判定。
  List<int> get bytes => activeFile?.currentBytes ?? const <int>[];
  int get baseAddress => activeFile?.baseAddress ?? 0;
  List<BinEditOperation> get history =>
      activeFile?.history ?? const <BinEditOperation>[];
  String get fileName => activeFile?.name ?? '未导入文件';
  String? get lastError => _lastError;
  bool get hasFile => activeFile != null;
  bool get canUndo => activeFile?.history.isNotEmpty ?? false;
  bool get hasUnsavedChanges => activeFile?.hasUnsavedChanges ?? false;
  bool get canExportCurrent => hasFile;
  bool get canExportBatch => _files.isNotEmpty;

  void clearError() {
    if (_lastError == null) return;
    _lastError = null;
    notifyListeners();
  }

  void switchToFile(int index) {
    if (index < 0 || index >= _files.length) return;
    _activeFileIndex = index;
    _lastError = null;
    notifyListeners();
  }

  void removeFile(int index) {
    if (index < 0 || index >= _files.length) return;
    _files.removeAt(index);
    if (_files.isEmpty) {
      _activeFileIndex = null;
    } else if (_activeFileIndex == index) {
      _activeFileIndex = index.clamp(0, _files.length - 1);
    } else if (_activeFileIndex != null && _activeFileIndex! > index) {
      _activeFileIndex = _activeFileIndex! - 1;
    }
    _lastError = null;
    notifyListeners();
  }

  /// 同步加载 Intel HEX 文本内容。
  void loadHexContent({
    required String name,
    required String path,
    required String content,
    bool notify = true,
  }) {
    if (_isDuplicatePath(path)) {
      _lastError = '文件已导入: $name';
      if (notify) notifyListeners();
      return;
    }
    try {
      final parsed = IntelHexParser.parse(content);
      _files.add(
        BinFileEntry(
          name: name,
          path: path,
          extension: 'hex',
          baseAddress: parsed.baseAddress,
          bytes: parsed.bytes,
        ),
      );
      _activeFileIndex = _files.length - 1;
      _lastError = null;
    } catch (error) {
      _lastError = '解析 $name 失败: $error';
    }
    if (notify) notifyListeners();
  }

  /// 同步加载 BIN 原始字节。
  void loadBinBytes({
    required String name,
    required String path,
    required List<int> bytes,
    bool notify = true,
  }) {
    if (_isDuplicatePath(path)) {
      _lastError = '文件已导入: $name';
      if (notify) notifyListeners();
      return;
    }
    _files.add(
      BinFileEntry(
        name: name,
        path: path,
        extension: 'bin',
        baseAddress: 0,
        bytes: bytes,
      ),
    );
    _activeFileIndex = _files.length - 1;
    _lastError = null;
    if (notify) notifyListeners();
  }

  /// 异步导入一个或多个 `.hex` / `.bin` 文件（HEX 在后台 Isolate 解析）。
  Future<void> importPaths(List<String> paths) async {
    for (final path in paths) {
      if (_disposed) return;
      final name = _fileNameFromPath(path);
      final ext = _extensionOf(path);
      final key = path.toLowerCase();
      if (_isDuplicatePath(path) || !_pendingPaths.add(key)) {
        _lastError = '文件已导入: $name';
        continue;
      }
      try {
        if (ext == 'hex') {
          final parsed = await Isolate.run(() async {
            final content = await File(path).readAsString();
            return IntelHexParser.parse(content);
          });
          if (_disposed) return;
          if (_isDuplicatePath(path)) {
            _lastError = '文件已导入: $name';
          } else {
            _files.add(
              BinFileEntry(
                name: name,
                path: path,
                extension: 'hex',
                baseAddress: parsed.baseAddress,
                bytes: parsed.bytes,
              ),
            );
            _activeFileIndex = _files.length - 1;
            _lastError = null;
          }
        } else if (ext == 'bin') {
          final raw = await File(path).readAsBytes();
          if (_disposed) return;
          loadBinBytes(name: name, path: path, bytes: raw, notify: false);
        } else {
          _lastError = '不支持的文件类型: $name';
        }
      } catch (error) {
        if (_disposed) return;
        _lastError = '读取 $name 失败: $error';
      } finally {
        _pendingPaths.remove(key);
      }
    }
    if (!_disposed) notifyListeners();
  }

  void replaceByte(int index, String hexText) {
    _applyEdit(() {
      final data = HexTextParser.parseBytes(hexText);
      if (data.length != 1) throw const FormatException('请输入 1 个字节');
      activeFile!.replace(index, data);
    });
  }

  /// 在指定偏移处插入字节序列（用于插入式粘贴）。
  void insertBytesAt(int address, List<int> data) {
    if (data.isEmpty) return;
    _applyEdit(() {
      final clamped = address.clamp(0, activeFile!.currentBytes.length);
      activeFile!.insert(clamped, data);
    });
  }

  /// 用字节序列替换选区（单步原子可撤销；用于带选区的插入式粘贴）。
  void replaceSelectionWithInsert(int start, int end, List<int> data) {
    if (data.isEmpty) return;
    _applyEdit(() {
      final len = activeFile!.currentBytes.length;
      if (len == 0) {
        activeFile!.insert(0, data);
        return;
      }
      final s = start.clamp(0, len - 1);
      final e = end.clamp(s, len - 1);
      activeFile!.splice(s, e - s + 1, data);
    });
  }

  /// 从指定偏移开始覆盖写入字节；超出文件末尾的部分自动追加（单步原子可撤销；用于覆盖式粘贴）。
  void overwriteBytesAt(int address, List<int> data) {
    if (data.isEmpty) return;
    _applyEdit(() {
      final currentLen = activeFile!.currentBytes.length;
      final start = address.clamp(0, currentLen);
      final overlap = (currentLen - start).clamp(0, data.length);
      if (overlap == data.length) {
        activeFile!.replace(start, data);
      } else {
        activeFile!.splice(start, overlap, data);
      }
    });
  }

  /// 删除闭区间 `[start, end]` 内的字节（用于剪切与删除）。
  void deleteSelection(int start, int end) {
    _applyEdit(() {
      final len = activeFile!.currentBytes.length;
      if (len == 0) return;
      final s = start.clamp(0, len - 1);
      final e = end.clamp(s, len - 1);
      activeFile!.delete(s, e - s + 1);
    });
  }

  /// 用精确等长字节覆写选区 `[start, end]`（用于填充选区）。
  void fillSelection(int start, int end, List<int> replacement) {
    _applyEdit(() {
      final len = activeFile!.currentBytes.length;
      if (len == 0) return;
      final s = start.clamp(0, len - 1);
      final e = end.clamp(s, len - 1);
      final count = e - s + 1;
      if (replacement.length != count) {
        throw const FormatException('填充字节长度与选区不一致');
      }
      activeFile!.replace(s, replacement);
    });
  }

  void undoLast() {
    if (activeFile == null || activeFile!.history.isEmpty) return;
    _applyEdit(() => activeFile!.undo());
  }

  /// 导出当前文件为 BIN。
  Future<void> exportCurrentBin() async {
    final f = activeFile;
    if (f == null) {
      _lastError = '请先导入 HEX/BIN 文件';
      notifyListeners();
      return;
    }
    final suggested = f.hasUnsavedChanges && f.extension == 'bin'
        ? '${_baseName(f.name)}_edited.bin'
        : '${_baseName(f.name)}.bin';
    final path = await FileDialogs.savePath(
      confirmButtonText: '导出BIN文件',
      suggestedName: suggested,
      filter: const FileDialogFilter('BIN 文件', ['bin']),
    );
    if (path == null) return;
    final snapshot = f.takeExportSnapshot();
    await File(path).writeAsBytes(snapshot);
    f.markSaved(snapshot);
    _lastError = null;
    notifyListeners();
  }

  /// 导出当前文件为 Intel HEX。
  Future<void> exportCurrentHex({int? baseAddress}) async {
    final f = activeFile;
    if (f == null) {
      _lastError = '请先导入 HEX/BIN 文件';
      notifyListeners();
      return;
    }
    final suggested = f.hasUnsavedChanges && f.extension == 'hex'
        ? '${_baseName(f.name)}_edited.hex'
        : '${_baseName(f.name)}.hex';
    final path = await FileDialogs.savePath(
      confirmButtonText: '导出HEX文件',
      suggestedName: suggested,
      filter: const FileDialogFilter('HEX 文件', ['hex']),
    );
    if (path == null) return;
    final snapshot = f.takeExportSnapshot();
    final resolvedBase = baseAddress ?? f.baseAddress;
    final transferable = TransferableTypedData.fromList([snapshot]);
    await Isolate.run(() async {
      final bytes = transferable.materialize().asUint8List();
      await HexWriter.writeToFile(bytes, path, baseAddress: resolvedBase);
    });
    f.markSaved(snapshot);
    _lastError = null;
    if (!_disposed) notifyListeners();
  }

  /// 将全部打开文件批量导出为 BIN。
  Future<void> exportBatchBin() async {
    if (_files.isEmpty) {
      _lastError = '没有可批量导出的文件';
      notifyListeners();
      return;
    }
    final directory = await FileDialogs.selectDirectory(
      confirmButtonText: '选择批量导出目录',
    );
    if (directory == null) return;
    for (final f in List<BinFileEntry>.of(_files)) {
      final snapshot = f.takeExportSnapshot();
      final output = File(
        '$directory${Platform.pathSeparator}${_baseName(f.name)}.bin',
      );
      await output.writeAsBytes(snapshot);
      f.markSaved(snapshot);
    }
    _lastError = null;
    notifyListeners();
  }

  /// 将全部打开文件批量导出为 Intel HEX。
  Future<void> exportBatchHex({int? baseAddress}) async {
    if (_files.isEmpty) {
      _lastError = '没有可批量导出的文件';
      notifyListeners();
      return;
    }
    final directory = await FileDialogs.selectDirectory(
      confirmButtonText: '选择批量导出目录',
    );
    if (directory == null) return;
    for (final f in List<BinFileEntry>.of(_files)) {
      final snapshot = f.takeExportSnapshot();
      final resolvedBase = baseAddress ?? f.baseAddress;
      final outPath =
          '$directory${Platform.pathSeparator}${_baseName(f.name)}.hex';
      final transferable = TransferableTypedData.fromList([snapshot]);
      await Isolate.run(() async {
        final bytes = transferable.materialize().asUint8List();
        await HexWriter.writeToFile(bytes, outPath, baseAddress: resolvedBase);
      });
      f.markSaved(snapshot);
    }
    _lastError = null;
    if (!_disposed) notifyListeners();
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(2)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _applyEdit(VoidCallback edit) {
    if (activeFile == null) {
      _lastError = '请先导入 HEX/BIN 文件';
      notifyListeners();
      return;
    }
    try {
      edit();
      _lastError = null;
    } catch (error) {
      _lastError = error.toString();
    }
    notifyListeners();
  }

  bool _isDuplicatePath(String path) {
    final normalized = path.toLowerCase();
    return _files.any((f) => f.path.toLowerCase() == normalized);
  }

  String _fileNameFromPath(String path) => path.split(RegExp(r'[\\/]')).last;

  String _extensionOf(String path) {
    final name = _fileNameFromPath(path);
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }

  String _baseName(String name) {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? name : name.substring(0, dot);
  }
}
