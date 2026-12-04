import 'dart:io';

import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:cross_file/cross_file.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

class _DialogsPlatform extends FileSelectorPlatform {
  List<XTypeGroup>? filters;
  SaveDialogOptions? saveOptions;
  String? folderButton;
  XFile? single;
  List<XFile> multiple = [];
  FileSaveLocation? destination;
  String? directory;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    filters = acceptedTypeGroups;
    return single;
  }

  @override
  Future<List<XFile>> openFiles({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    filters = acceptedTypeGroups;
    return multiple;
  }

  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async {
    filters = acceptedTypeGroups;
    saveOptions = options;
    return destination;
  }

  @override
  Future<String?> getDirectoryPath({
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    folderButton = confirmButtonText;
    return directory;
  }
}

void main() {
  late _DialogsPlatform platform;
  setUp(() {
    final previous = FileSelectorPlatform.instance;
    platform = _DialogsPlatform();
    FileSelectorPlatform.instance = platform;
    addTearDown(() => FileSelectorPlatform.instance = previous);
  });

  test('打开文件保留过滤器、多选顺序和取消结果', () async {
    const filter = FileDialogFilter(
      '协议 JSON',
      ['json'],
      uniformTypeIdentifiers: ['public.json'],
    );
    expect(await FileDialogs.openFile(filter: filter), isNull);
    expect(platform.filters!.single.label, '协议 JSON');
    expect(platform.filters!.single.extensions, ['json']);
    expect(platform.filters!.single.uniformTypeIdentifiers, ['public.json']);
    platform.single = XFile('协议.json');
    expect(await FileDialogs.openPaths(filter: filter), ['协议.json']);
    platform.multiple = [XFile('第二个.hex'), XFile('第一个.bin')];
    expect(await FileDialogs.openPaths(allowMultiple: true), [
      '第二个.hex',
      '第一个.bin',
    ]);
    expect(platform.filters, isEmpty);
    platform.multiple = [];
    expect(await FileDialogs.openPaths(allowMultiple: true), isEmpty);
  });

  test('保留保存默认名与目录按钮文字，选择路径不提前写入', () async {
    final dir = await Directory.systemTemp.createTemp('clovecom-dialog-test-');
    addTearDown(() => dir.delete(recursive: true));
    final existing = File.fromUri(dir.uri.resolve('out.bin'));
    await existing.writeAsString('原有数据');
    platform.destination = FileSaveLocation(existing.path);
    expect(
      await FileDialogs.savePath(
        suggestedName: '默认.bin',
        filter: const FileDialogFilter('BIN 文件', ['bin']),
        confirmButtonText: '导出',
      ),
      existing.path,
    );
    expect(platform.saveOptions?.suggestedName, '默认.bin');
    expect(platform.saveOptions?.confirmButtonText, '导出');
    expect(platform.filters!.single.extensions, ['bin']);
    expect(await existing.readAsString(), '原有数据');
    final missing = File.fromUri(dir.uri.resolve('new.bin'));
    platform.destination = FileSaveLocation(missing.path);
    expect(await FileDialogs.savePath(suggestedName: 'new.bin'), missing.path);
    expect(await missing.exists(), isFalse);
    platform.destination = null;
    expect(await FileDialogs.savePath(suggestedName: 'new.bin'), isNull);
    platform.directory = dir.path;
    expect(
      await FileDialogs.selectDirectory(confirmButtonText: '选定目录'),
      dir.path,
    );
    expect(platform.folderButton, '选定目录');
    platform.directory = null;
    expect(await FileDialogs.selectDirectory(), isNull);
  });
}
