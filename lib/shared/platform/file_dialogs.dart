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
  static Future<XFile?> openFile({FileDialogFilter? filter}) =>
      selector.openFile(acceptedTypeGroups: _groups(filter));

  static Future<List<String>> openPaths({
    FileDialogFilter? filter,
    bool allowMultiple = false,
  }) async {
    if (allowMultiple) {
      final files = await selector.openFiles(
        acceptedTypeGroups: _groups(filter),
      );
      return [for (final file in files) file.path];
    }
    final file = await openFile(filter: filter);
    return file == null ? const [] : [file.path];
  }

  static Future<String?> selectDirectory({String? confirmButtonText}) =>
      selector.getDirectoryPath(confirmButtonText: confirmButtonText);

  static Future<String?> savePath({
    required String suggestedName,
    FileDialogFilter? filter,
    String? confirmButtonText,
  }) async {
    final location = await selector.getSaveLocation(
      suggestedName: suggestedName,
      acceptedTypeGroups: _groups(filter),
      confirmButtonText: confirmButtonText,
    );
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
