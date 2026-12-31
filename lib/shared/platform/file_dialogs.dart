import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:file_selector/file_selector.dart' as selector;

class FileDialogFilter {
  const FileDialogFilter(
    this.label,
    this.extensions, {
    this.uniformTypeIdentifiers,
  });

  final String label;
  final List<String> extensions;
  final List<String>? uniformTypeIdentifiers;
}

/// 统一调用系统文件对话框。保存对话框只选择路径，由调用方写入文件。
abstract final class FileDialogs {
  static int _depth = 0;
  static Completer<void>? _pending;

  /// 原生选择器会暂时拿走顶层窗口焦点。嵌套选择器全部退出后再复核。
  static Future<void>? get pending => _pending?.future;

  static Future<T> whileSelecting<T>(Future<T> Function() action) async {
    _depth++;
    _pending ??= Completer<void>();
    try {
      return await action();
    } finally {
      if (--_depth == 0) {
        _pending!.complete();
        _pending = null;
      }
    }
  }

  static Future<XFile?> openFile({FileDialogFilter? filter}) =>
      whileSelecting(() => selector.openFile(acceptedTypeGroups: _groups(filter)));

  static Future<List<String>> openPaths({
    FileDialogFilter? filter,
    bool allowMultiple = false,
  }) async {
    if (allowMultiple) {
      final files = await whileSelecting(() => selector.openFiles(
        acceptedTypeGroups: _groups(filter),
      ));
      return [for (final file in files) file.path];
    }
    final file = await openFile(filter: filter);
    return file == null ? const [] : [file.path];
  }

  static Future<String?> selectDirectory({String? confirmButtonText}) =>
      whileSelecting(() => selector.getDirectoryPath(confirmButtonText: confirmButtonText));

  static Future<String?> savePath({
    required String suggestedName,
    FileDialogFilter? filter,
    String? confirmButtonText,
  }) async {
    final location = await whileSelecting(() => selector.getSaveLocation(
      suggestedName: suggestedName,
      acceptedTypeGroups: _groups(filter),
      confirmButtonText: confirmButtonText,
    ));
    return location?.path;
  }

  static List<selector.XTypeGroup> _groups(FileDialogFilter? filter) => [
    if (filter != null && filter.extensions.isNotEmpty)
      selector.XTypeGroup(
        label: filter.label,
        extensions: filter.extensions,
        uniformTypeIdentifiers: filter.uniformTypeIdentifiers,
      ),
  ];
}
