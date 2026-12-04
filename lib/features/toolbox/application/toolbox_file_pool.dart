import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// 右侧统一文件列表中的单条磁盘文件记录。
class ToolboxFilePoolEntry {
  const ToolboxFilePoolEntry({
    required this.path,
    required this.name,
    required this.extension,
    this.sizeBytes,
  });

  final String path;
  final String name;

  /// 小写扩展名（含点号，例如 `.bin` / `.hex`），无扩展名时为空字符串。
  final String extension;
  final int? sizeBytes;

  String get formattedSize {
    final size = sizeBytes;
    if (size == null) return '--';
    if (size < 1024) return '$size B';
    if (size < 1024 * 1024) return '${(size / 1024).toStringAsFixed(1)} KB';
    return '${(size / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}

/// 单个工具页向工具箱文件池注册的导入处理器缝（seam）。
class ToolboxToolImportHandler {
  const ToolboxToolImportHandler({
    required this.toolId,
    required this.toolTitle,
    required this.onImportPaths,
    this.allowedExtensions,
    this.onAfterImport,
  });

  final String toolId;
  final String toolTitle;

  /// 允许导入的小写扩展名（含点号）；为 `null` 或空列表时接受任意文件。
  final List<String>? allowedExtensions;
  final Future<void> Function(List<String> paths) onImportPaths;
  final VoidCallback? onAfterImport;

  bool acceptsPath(String path) {
    if (path.trim().isEmpty) return false;
    final exts = allowedExtensions;
    if (exts == null || exts.isEmpty) return true;
    final lower = path.toLowerCase();
    return exts.any(lower.endsWith);
  }
}

/// 拖拽或从右侧文件列表向当前激活工具派发后的结构化结果。
class ToolboxDispatchResult {
  const ToolboxDispatchResult({
    required this.addedToPool,
    required this.importedCount,
    required this.rejectedPaths,
    this.toolTitle,
  });

  final int addedToPool;
  final int importedCount;
  final List<String> rejectedPaths;
  final String? toolTitle;
}

/// 工具箱统一文件池与单工具隔离分发深模块。
///
/// 职责：
/// - 统一管理所有导入到工具箱的磁盘文件索引（路径规范化去重、移除、清空）；
/// - 维护各工具页按 `toolId` 注册的导入处理器；
/// - 全局拖拽时，统一收入文件池，且**只**向当前激活工具分发兼容文件，彻底隔离各工具的工作态；
/// - 在右侧悬浮文件列表中双击时，按当前激活工具校验兼容性并定向载入。
class ToolboxFilePool extends ChangeNotifier {
  ToolboxFilePool({int? Function(String path)? readFileSize})
    : _readFileSize = readFileSize ?? _defaultReadFileSize;

  final int? Function(String path) _readFileSize;
  final List<ToolboxFilePoolEntry> _entries = [];
  final Map<String, ToolboxToolImportHandler> _handlers = {};
  bool _disposed = false;

  List<ToolboxFilePoolEntry> get entries => List.unmodifiable(_entries);
  bool get isEmpty => _entries.isEmpty;
  int get length => _entries.length;

  static int? _defaultReadFileSize(String path) {
    try {
      final file = File(path);
      if (!file.existsSync()) return null;
      return file.lengthSync();
    } catch (_) {
      return null;
    }
  }

  static String _keyOf(String path) {
    final normalized = p.normalize(path.trim());
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  /// 工具页挂载时注册其定向导入处理器，返回注销回调。
  VoidCallback registerTool(ToolboxToolImportHandler handler) {
    _handlers[handler.toolId] = handler;
    return () {
      if (identical(_handlers[handler.toolId], handler)) {
        _handlers.remove(handler.toolId);
      }
    };
  }

  /// 查询某文件是否可被指定工具接受。
  bool supportsForTool(String toolId, String path) {
    final handler = _handlers[toolId];
    if (handler == null) return false;
    return handler.acceptsPath(path);
  }

  /// 将路径收入文件池（按规范化路径去重并刷新文件大小），返回新增条目数。
  int addPaths(Iterable<String> paths) {
    if (_disposed) return 0;
    var added = 0;
    var changed = false;
    for (final raw in paths) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final normalized = p.normalize(trimmed);
      final key = _keyOf(normalized);
      final entry = ToolboxFilePoolEntry(
        path: normalized,
        name: p.basename(normalized),
        extension: p.extension(normalized).toLowerCase(),
        sizeBytes: _readFileSize(normalized),
      );
      final existingIndex = _entries.indexWhere((e) => _keyOf(e.path) == key);
      if (existingIndex >= 0) {
        if (_entries[existingIndex].sizeBytes != entry.sizeBytes ||
            _entries[existingIndex].path != entry.path) {
          _entries[existingIndex] = entry;
          changed = true;
        }
      } else {
        _entries.add(entry);
        added++;
        changed = true;
      }
    }
    if (changed) notifyListeners();
    return added;
  }

  void removePath(String path) {
    if (_disposed) return;
    final key = _keyOf(path);
    final before = _entries.length;
    _entries.removeWhere((e) => _keyOf(e.path) == key);
    if (_entries.length != before) notifyListeners();
  }

  void clear() {
    if (_disposed || _entries.isEmpty) return;
    _entries.clear();
    notifyListeners();
  }

  /// 工具箱全局拖拽入口：统一收入右侧文件列表，并仅将兼容文件载入当前激活工具。
  Future<ToolboxDispatchResult> importDroppedPaths({
    required String activeToolId,
    required Iterable<String> paths,
  }) async {
    final cleaned = [
      for (final raw in paths)
        if (raw.trim().isNotEmpty) p.normalize(raw.trim()),
    ];
    final added = addPaths(cleaned);
    final dispatch = await openInTool(
      activeToolId: activeToolId,
      paths: cleaned,
    );
    return ToolboxDispatchResult(
      addedToPool: added,
      importedCount: dispatch.importedCount,
      rejectedPaths: dispatch.rejectedPaths,
      toolTitle: dispatch.toolTitle,
    );
  }

  /// 从右侧文件列表定向载入到指定激活工具（仅影响 `activeToolId`，其他工具完全隔离）。
  Future<ToolboxDispatchResult> openInTool({
    required String activeToolId,
    required Iterable<String> paths,
  }) async {
    final handler = _handlers[activeToolId];
    final cleaned = [
      for (final raw in paths)
        if (raw.trim().isNotEmpty) p.normalize(raw.trim()),
    ];
    if (handler == null) {
      return ToolboxDispatchResult(
        addedToPool: 0,
        importedCount: 0,
        rejectedPaths: cleaned,
      );
    }
    final accepted = <String>[];
    final rejected = <String>[];
    for (final path in cleaned) {
      if (handler.acceptsPath(path)) {
        accepted.add(path);
      } else {
        rejected.add(path);
      }
    }
    if (accepted.isNotEmpty) {
      await handler.onImportPaths(accepted);
      handler.onAfterImport?.call();
    }
    return ToolboxDispatchResult(
      addedToPool: 0,
      importedCount: accepted.length,
      rejectedPaths: rejected,
      toolTitle: handler.toolTitle,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _handlers.clear();
    super.dispose();
  }
}
