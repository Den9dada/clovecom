import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

/// CloveCOM 应用数据目录名称常量，与 `windows/runner/Runner.rc`（CompanyName / ProductName）
/// 及 `path_provider_windows` 默认约定严格保持一致。
const String clovecomCompanyName = 'com.example';
const String clovecomProductName = 'clovecom';
const String clovecomDataDirEnvKey = 'CLOVECOM_DATA_DIR';

// FOLDERID_RoamingAppData = {3EB685DB-65F9-4CF6-A03A-E3EF65729F3D}
const _folderIdRoamingAppData = <int>[
  0xDB, 0x85, 0xB6, 0x3E, // Data1 (LE)
  0xF9, 0x65, // Data2 (LE)
  0xF6, 0x4C, // Data3 (LE)
  0xA0, 0x3A, 0xE3, 0xEF, 0x65, 0x72, 0x9F, 0x3D, // Data4
];

typedef _SHGetKnownFolderPathNative = Int32 Function(
  Pointer<Uint8> rfid,
  Uint32 dwFlags,
  Pointer<Void> hToken,
  Pointer<Pointer<Utf16>> ppszPath,
);
typedef _SHGetKnownFolderPathDart = int Function(
  Pointer<Uint8> rfid,
  int dwFlags,
  Pointer<Void> hToken,
  Pointer<Pointer<Utf16>> ppszPath,
);

typedef _CoTaskMemFreeNative = Void Function(Pointer<Void> pv);
typedef _CoTaskMemFreeDart = void Function(Pointer<Void> pv);

String? _queryWindowsRoamingAppData() {
  if (!Platform.isWindows) return null;
  try {
    final shell32 = DynamicLibrary.open('shell32.dll');
    final ole32 = DynamicLibrary.open('ole32.dll');
    final shGetKnownFolderPath = shell32
        .lookupFunction<_SHGetKnownFolderPathNative, _SHGetKnownFolderPathDart>(
          'SHGetKnownFolderPath',
        );
    final coTaskMemFree = ole32
        .lookupFunction<_CoTaskMemFreeNative, _CoTaskMemFreeDart>(
          'CoTaskMemFree',
        );
    final guid = calloc<Uint8>(16);
    final pathPtr = calloc<Pointer<Utf16>>();
    try {
      guid.asTypedList(16).setAll(0, _folderIdRoamingAppData);
      final hr = shGetKnownFolderPath(guid, 0, nullptr, pathPtr);
      if (hr == 0 && pathPtr.value != nullptr) {
        final result = pathPtr.value.toDartString();
        coTaskMemFree(pathPtr.value.cast<Void>());
        if (result.trim().isNotEmpty) return result;
      }
    } finally {
      calloc.free(pathPtr);
      calloc.free(guid);
    }
  } catch (_) {
    // 兜底到环境变量
  }
  final env = Platform.environment['APPDATA'];
  if (env != null && env.trim().isNotEmpty) return env.trim();
  return null;
}

/// 纯 Dart 解析 CloveCOM 应用数据目录，零依赖 `path_provider` 插件。
///
/// 优先级：
/// 1. 显式传入的 [overridePath]（对应 CLI `--data-dir`）；
/// 2. 环境变量 `CLOVECOM_DATA_DIR`；
/// 3. Windows 下 `SHGetKnownFolderPath(FOLDERID_RoamingAppData)\com.example\clovecom`。
Future<Directory> resolveClovecomDataDirectory({String? overridePath}) async {
  final explicit = overridePath?.trim();
  if (explicit != null && explicit.isNotEmpty) {
    final dir = Directory(p.normalize(explicit));
    await dir.create(recursive: true);
    return dir;
  }
  final envOverride = Platform.environment[clovecomDataDirEnvKey]?.trim();
  if (envOverride != null && envOverride.isNotEmpty) {
    final dir = Directory(p.normalize(envOverride));
    await dir.create(recursive: true);
    return dir;
  }
  if (Platform.isWindows) {
    final roaming = _queryWindowsRoamingAppData();
    if (roaming != null) {
      final dir = Directory(
        p.join(roaming, clovecomCompanyName, clovecomProductName),
      );
      await dir.create(recursive: true);
      return dir;
    }
  }
  final home =
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
  final dir = Directory(
    p.join(home, '.clovecom', clovecomCompanyName, clovecomProductName),
  );
  await dir.create(recursive: true);
  return dir;
}

/// CloveCOM 共享用户数据目录的标准文件布局（GUI / CLI / Daemon 单一事实来源）。
class ClovecomDataLayout {
  const ClovecomDataLayout(this.root);

  final Directory root;

  Directory get scriptsDirectory => Directory(p.join(root.path, 'scripts'));
  File get protocolsLibraryFile =>
      File(p.join(root.path, 'protocols', 'library-v7.json'));
  File get connectionsFile =>
      File(p.join(root.path, 'communication_connections-v3.json'));
  File get sessionsLayoutFile =>
      File(p.join(root.path, 'communication_sessions-v2.json'));
  File get quickCommandsFile => File(p.join(root.path, 'quick_commands.json'));
}
