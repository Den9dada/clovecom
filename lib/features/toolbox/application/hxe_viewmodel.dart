import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:clovecom/shared/l10n/l10n.dart';
import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:clovecom_core/shared/binary/bin_fill_pattern.dart';
import 'package:clovecom_core/shared/binary/byte_source.dart';
import 'package:clovecom_core/shared/binary/hex_lookup_tables.dart';
import 'package:clovecom_core/shared/binary/hex_parser.dart';
import 'package:clovecom_core/shared/binary/hex_text_parser.dart';
import 'package:flutter/foundation.dart';

import '../domain/bin_edit_operation.dart';
import '../domain/bin_file_entry.dart';
import 'hxe_export.dart';

export 'hxe_export.dart' show HxeExportReport, HxeExportItem, HxeExportStatus, DecideExistingFiles, ExistingFilesChoice;

typedef HxeSelectionRange = ({int start, int end});

/// HxE（十六进制编辑器）状态与命令模型：
/// 统一支持 HEX / BIN 文件导入、多标签页切换、按文档持久化的光标与字节选区、
/// 原子化剪贴/粘贴/填充/撤销命令以及单文件/批量 HEX/BIN 导出。
class HxeViewModel extends ChangeNotifier {
  final List<BinFileEntry> _files = [];
  final Set<String> _pendingPaths = <String>{};
  final Expando<({int cursor, HxeSelectionRange? selection})> _cursorStates =
      Expando<({int cursor, HxeSelectionRange? selection})>('hxeCursorStates');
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

  /// 当前活动文档的光标字节偏移（-1 表示无光标）。
  int get cursorOffset {
    final file = activeFile;
    if (file == null) return -1;
    return _cursorStates[file]?.cursor ?? -1;
  }

  /// 当前活动文档的闭区间字节选区 `[start, end]`。
  HxeSelectionRange? get selection {
    final file = activeFile;
    if (file == null) return null;
    return _cursorStates[file]?.selection;
  }

  bool get hasSelection => selection != null;

  void _storeCursorState(int cursor, HxeSelectionRange? sel) {
    final file = activeFile;
    if (file == null) return;
    _cursorStates[file] = (cursor: cursor, selection: sel);
  }

  /// 从视口控制器同步用户点击或拖拽产生的光标与字节选区（不触发额外重建）。
  void syncSelectionFromViewer({
    required int cursorOffset,
    HxeSelectionRange? selection,
  }) {
    _storeCursorState(cursorOffset, selection);
  }

  void setCursor(int offset) {
    final len = bytes.length;
    final clamped = (offset < 0 || len == 0) ? -1 : offset.clamp(0, len - 1);
    _storeCursorState(clamped, null);
    notifyListeners();
  }

  void selectRange(int start, int end) {
    final len = bytes.length;
    if (len == 0) {
      _storeCursorState(-1, null);
    } else {
      final s = start.clamp(0, len - 1);
      final e = end.clamp(s, len - 1);
      _storeCursorState(e, (start: s, end: e));
    }
    notifyListeners();
  }

  void selectAll() {
    if (bytes.isEmpty) return;
    selectRange(0, bytes.length - 1);
  }

  void _clampActiveCursorToLength() {
    final len = bytes.length;
    if (len == 0) {
      _storeCursorState(-1, null);
      return;
    }
    final cur = cursorOffset;
    final sel = selection;
    final nextCursor = cur < 0 ? -1 : cur.clamp(0, len - 1);
    final nextSel = sel == null
        ? null
        : (
            start: sel.start.clamp(0, len - 1),
            end: sel.end.clamp(sel.start.clamp(0, len - 1), len - 1),
          );
    _storeCursorState(nextCursor, nextSel);
  }

  /// 将字节列表格式化为空格分隔的大写十六进制文本（如 `0A FF 10`）。
  static String formatHexBytes(List<int> bytes, [int start = 0, int? end]) =>
      HexLookupTables.hexLine(bytes, start, end ?? bytes.length);

  /// 解析剪贴板文本为字节序列：优先按十六进制解析，格式不符时回退为 UTF-8 字节。
  static List<int> parseClipboardBytes(String text) {
    if (text.isEmpty) return const [];
    try {
      final parsed = HexTextParser.parseBytes(text);
      if (parsed.isNotEmpty) return parsed;
    } on FormatException {
      // 非十六进制文本，回退为 UTF-8 原始字节。
    }
    return utf8.encode(text);
  }

  /// 将字节偏移格式化为与地址列一致的大写十六进制字符串（至少 8 位）。
  static String formatOffset(int offset) {
    final safe = offset < 0 ? 0 : offset;
    final raw = safe.toRadixString(16).toUpperCase();
    return raw.length < 8 ? raw.padLeft(8, '0') : raw;
  }

  /// 返回当前选区格式化后的十六进制文本（无选区返回 `null`）。
  String? copySelectionHex() {
    final range = selection;
    if (range == null || bytes.isEmpty) return null;
    return formatHexBytes(bytes, range.start, range.end + 1);
  }

  /// 原子执行剪切：返回剪贴板文本、删除选区并将光标定位至删除起点。
  String? cutSelectionHex() {
    final range = selection;
    if (range == null || !hasFile || bytes.isEmpty) return null;
    final text = formatHexBytes(bytes, range.start, range.end + 1);
    deleteSelection(range.start, range.end);
    if (_lastError == null) {
      _storeCursorState(
        bytes.isEmpty ? -1 : range.start.clamp(0, bytes.length - 1),
        null,
      );
      notifyListeners();
    }
    return text;
  }

  /// 原子删除当前选区并将光标定位至删除起点。
  bool deleteActiveSelection() {
    final range = selection;
    if (range == null || !hasFile) return false;
    deleteSelection(range.start, range.end);
    if (_lastError == null) {
      _storeCursorState(
        bytes.isEmpty ? -1 : range.start.clamp(0, bytes.length - 1),
        null,
      );
      notifyListeners();
    }
    return true;
  }

  /// 原子执行剪贴板粘贴（支持覆盖式/插入式），并自动选中新写入字节区间。
  bool pasteHexText(String rawText, {required bool overwrite}) {
    if (!hasFile) return false;
    final data = parseClipboardBytes(rawText);
    if (data.isEmpty) return false;
    final range = selection;
    final int targetStart;
    if (overwrite) {
      targetStart =
          range?.start ??
          (cursorOffset >= 0 ? cursorOffset.clamp(0, bytes.length) : 0);
      overwriteBytesAt(targetStart, data);
    } else if (range != null) {
      targetStart = range.start;
      replaceSelectionWithInsert(range.start, range.end, data);
    } else {
      targetStart = cursorOffset >= 0
          ? cursorOffset.clamp(0, bytes.length)
          : bytes.length;
      insertBytesAt(targetStart, data);
    }
    if (_lastError == null) {
      final end = (targetStart + data.length - 1).clamp(
        targetStart,
        bytes.isEmpty ? targetStart : bytes.length - 1,
      );
      _storeCursorState(end, (start: targetStart, end: end));
      notifyListeners();
    }
    return true;
  }

  /// 原子填充当前选区并保持选区高亮。
  bool fillActiveSelection(List<BinFillPass> passes) {
    final range = selection;
    if (range == null || !hasFile) return false;
    final length = range.end - range.start + 1;
    final replacement = BinFillPattern.forSelection(
      length: length,
      passes: passes,
      sparse: bytes is SparseBytes,
    );
    fillSelection(range.start, range.end, replacement);
    if (_lastError == null) {
      _storeCursorState(range.end, range);
      notifyListeners();
    }
    return true;
  }

  /// 返回当前选区起点或光标处对应的格式化地址文本。
  String? formatCurrentOffset() {
    if (bytes.isEmpty) return null;
    final offset = selection?.start ?? (cursorOffset >= 0 ? cursorOffset : 0);
    return formatOffset(baseAddress + offset);
  }

  // 空态返回规范化 const 空列表，供查看器域的 Selector 做廉价身份判定。
  List<int> get bytes => activeFile?.currentBytes ?? const <int>[];
  int get baseAddress => activeFile?.baseAddress ?? 0;
  List<BinEditOperation> get history =>
      activeFile?.history ?? const <BinEditOperation>[];
  String get fileName =>
      activeFile?.name ?? (AppL10n.isZh ? '未导入文件' : 'No file imported');
  String? get lastError => _lastError;
  bool get hasFile => activeFile != null;
  bool get canUndo => activeFile?.history.isNotEmpty ?? false;
  bool get hasUnsavedChanges => activeFile?.hasUnsavedChanges ?? false;
  bool _exporting = false;
  bool get canExportCurrent => !_exporting && hasFile;
  bool get canExportBatch => !_exporting && _files.isNotEmpty;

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
      _lastError = AppL10n.isZh ? '文件已导入：$name' : 'File already imported: $name';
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
      _lastError = AppL10n.isZh
          ? '解析 $name 失败：$error'
          : 'Failed to parse $name: $error';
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
      _lastError = AppL10n.isZh ? '文件已导入：$name' : 'File already imported: $name';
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

  // 文件内容与初始保存基线在同一个后台任务中构建，直接移交独占缓冲。
  static Future<BinFileEntry> _readDocument(String path, String name, String ext) =>
      Isolate.run(() async {
        final file = File(path);
        final parsed = ext == 'hex'
            ? IntelHexParser.parse(await file.readAsString())
            : null;
        final bytes = parsed?.bytes ?? await file.readAsBytes();
        if (bytes is Uint8List) {
          return BinFileEntry.takeOwned(
            name: name,
            path: path,
            extension: ext,
            baseAddress: parsed?.baseAddress ?? 0,
            bytes: bytes,
          );
        }
        return BinFileEntry(
          name: name,
          path: path,
          extension: ext,
          baseAddress: parsed!.baseAddress,
          bytes: bytes,
        );
      });

  /// 异步导入一个或多个 `.hex` / `.bin` 文件。
  Future<void> importPaths(List<String> paths) async {
    for (final path in paths) {
      if (_disposed) return;
      final name = _fileNameFromPath(path);
      final ext = _extensionOf(path);
      final key = path.toLowerCase();
      if (_isDuplicatePath(path) || !_pendingPaths.add(key)) {
        _lastError = AppL10n.isZh
            ? '文件已导入：$name'
            : 'File already imported: $name';
        continue;
      }
      try {
        if (ext == 'hex' || ext == 'bin') {
          final document = await _readDocument(path, name, ext);
          if (_disposed) return;
          if (_isDuplicatePath(path)) {
            _lastError = AppL10n.isZh
                ? '文件已导入：$name'
                : 'File already imported: $name';
          } else {
            _files.add(document);
            _activeFileIndex = _files.length - 1;
            _lastError = null;
          }
        } else {
          _lastError = AppL10n.isZh
              ? '不支持的文件类型：$name'
              : 'Unsupported file type: $name';
        }
      } catch (error) {
        if (_disposed) return;
        _lastError = AppL10n.isZh
            ? '读取 $name 失败：$error'
            : 'Failed to read $name: $error';
      } finally {
        _pendingPaths.remove(key);
      }
    }
    if (!_disposed) notifyListeners();
  }

  void replaceByte(int index, String hexText) {
    _applyEdit(() {
      final data = HexTextParser.parseBytes(hexText);
      if (data.length != 1) {
        throw FormatException(
          AppL10n.isZh ? '请输入 1 个字节' : 'Enter exactly 1 byte',
        );
      }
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
        throw FormatException(
          AppL10n.isZh
              ? '填充字节长度与选区不一致'
              : 'Fill byte length does not match selection',
        );
      }
      activeFile!.replace(s, replacement);
    });
  }

  void undoLast() {
    if (activeFile == null || activeFile!.history.isEmpty) return;
    _applyEdit(() {
      activeFile!.undo();
      _clampActiveCursorToLength();
    });
  }

  Future<HxeExportReport> exportCurrentBin() => _export(batch: false, hex: false);

  Future<HxeExportReport> exportCurrentHex({int? baseAddress, bool skipHoles = false}) =>
    _export(batch: false, hex: true, baseAddress: baseAddress, skipHoles: skipHoles);

  Future<HxeExportReport> exportBatchBin({DecideExistingFiles? decideExisting}) =>
    _export(batch: true, hex: false, decideExisting: decideExisting);

  Future<HxeExportReport> exportBatchHex({
    int? baseAddress, bool skipHoles = false, DecideExistingFiles? decideExisting,
  }) => _export(batch: true, hex: true, baseAddress: baseAddress,
      skipHoles: skipHoles, decideExisting: decideExisting);

  Future<HxeExportReport> _export({
    required bool batch,
    required bool hex,
    int? baseAddress,
    bool skipHoles = false,
    DecideExistingFiles? decideExisting,
  }) async {
    final l10n = AppL10n.current;
    if (_disposed) return const HxeExportReport(cancelled: true);
    if (_exporting) return HxeExportReport(error: l10n.hxeExportBusy);
    final current = activeFile;
    if (current == null) {
      _lastError = l10n.hxeNoFiles;
      notifyListeners();
      return HxeExportReport(error: _lastError);
    }
    _exporting = true;
    _lastError = null;
    notifyListeners();
    try {
      final ext = hex ? 'hex' : 'bin';
      final suffix = current.hasUnsavedChanges && current.extension == ext ? '_edited' : '';
      final destination = batch
          ? await FileDialogs.selectDirectory(confirmButtonText: l10n.hxeChooseFolder)
          : await FileDialogs.savePath(
              confirmButtonText: l10n.commonExport,
              suggestedName: '${_baseName(current.name)}$suffix.$ext',
              filter: FileDialogFilter(ext.toUpperCase(), [ext]),
            );
      if (destination == null || _disposed ||
          (batch ? _files.isEmpty : !_files.contains(current))) {
        return const HxeExportReport(cancelled: true);
      }
      final report = await HxeExport.run(
        files: batch ? _files : [current],
        destination: destination,
        batch: batch,
        hex: hex,
        baseAddress: baseAddress,
        skipHoles: skipHoles,
        decideExisting: decideExisting,
      );
      _lastError = report.error ?? report.failures.firstOrNull?.error;
      return report;
    } catch (error) {
      _lastError = '$error';
      return HxeExportReport(error: _lastError);
    } finally {
      _exporting = false;
      if (!_disposed) notifyListeners();
    }
  }

  static Future<void> writeHexSnapshot(
    List<int> snapshot, String path, int base, {bool skipHoles = false}
  ) => HxeExport.writeHexSnapshot(snapshot, path, base, skipHoles: skipHoles);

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
      _lastError = AppL10n.isZh
          ? '请先导入 HEX/BIN 文件'
          : 'Import a HEX/BIN file first';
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
