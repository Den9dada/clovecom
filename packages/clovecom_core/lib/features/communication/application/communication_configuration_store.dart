import 'dart:io';

import '../../../shared/platform/app_data_directory.dart';
import '../../../shared/platform/configuration_file.dart';

/// 应用配置的文件系统边界；纯内核默认不接触用户配置。
abstract interface class CommunicationConfigurationStore {
  Future<String?> read();
  Future<void> write(String contents);
}

class FileCommunicationConfigurationStore
    implements CommunicationConfigurationStore {
  FileCommunicationConfigurationStore({
    this.file,
    this.filename = 'communication_connections-v3.json',
    Future<Directory> Function()? directoryProvider,
  }) : _directoryProvider = directoryProvider ?? resolveClovecomDataDirectory;
  File? file;
  final String filename;
  final Future<Directory> Function() _directoryProvider;
  Future<File> _resolve() async =>
      file ??= File('${(await _directoryProvider()).path}/$filename');
  @override
  Future<String?> read() async {
    final target = await _resolve();
    return await target.exists() ? target.readAsString() : null;
  }

  @override
  Future<void> write(String contents) async {
    final target = await _resolve();
    await replaceConfigurationFile(target, contents);
  }
}
