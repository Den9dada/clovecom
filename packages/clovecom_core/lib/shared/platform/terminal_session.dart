import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

const String clovecomSessionEnvKey = 'CLOVECOM_SESSION';

const _shellProcessNames = <String>{
  'pwsh.exe',
  'powershell.exe',
  'cmd.exe',
  'bash.exe',
  'zsh.exe',
  'sh.exe',
  'nu.exe',
  'fish.exe',
  'mintty.exe',
};

const _th32csSnapProcess = 0x00000002;
const _invalidHandleValue = -1;

// Win32 PROCESSENTRY32W (x64 精确布局，总大小 568 字节)
final class _ProcessEntry32W extends Struct {
  @Uint32()
  external int dwSize;
  @Uint32()
  external int cntUsage;
  @Uint32()
  external int th32ProcessID;
  @IntPtr()
  external int th32DefaultHeapID;
  @Uint32()
  external int th32ModuleID;
  @Uint32()
  external int cntThreads;
  @Uint32()
  external int th32ParentProcessID;
  @Int32()
  external int pcPriClassBase;
  @Uint32()
  external int dwFlags;
  @Array(260)
  external Array<Uint16> szExeFile;
}

typedef _CreateToolhelp32SnapshotNative =
    IntPtr Function(Uint32 dwFlags, Uint32 th32ProcessID);
typedef _CreateToolhelp32SnapshotDart =
    int Function(int dwFlags, int th32ProcessID);
typedef _Process32Native =
    Int32 Function(IntPtr hSnapshot, Pointer<_ProcessEntry32W> lppe);
typedef _Process32Dart =
    int Function(int hSnapshot, Pointer<_ProcessEntry32W> lppe);
typedef _CloseHandleNative = Int32 Function(IntPtr hObject);
typedef _CloseHandleDart = int Function(int hObject);

/// 解析当前终端会话标识，用于按终端窗口隔离默认活动通信连接。
///
/// 优先级：
/// 1. 环境变量 `CLOVECOM_SESSION`（显式指定时）；
/// 2. Windows 上通过进程快照沿父进程链查找最近的 Shell 宿主进程 PID（`shell-<pid>`）；
/// 3. 回退为 `default`。
String resolveTerminalSessionId() {
  final explicit = Platform.environment[clovecomSessionEnvKey]?.trim();
  if (explicit != null && explicit.isNotEmpty) return explicit;
  if (!Platform.isWindows) return 'default';

  try {
    final parents = _snapshotProcessParents();
    var cursor = pid;
    int? firstParent;
    for (var depth = 0; depth < 12; depth++) {
      final entry = parents[cursor];
      if (entry == null) break;
      final ppid = entry.parentPid;
      if (ppid <= 0 || ppid == cursor) break;
      firstParent ??= ppid;
      final parentEntry = parents[ppid];
      if (parentEntry != null &&
          _shellProcessNames.contains(parentEntry.exeName.toLowerCase())) {
        return 'shell-$ppid';
      }
      cursor = ppid;
    }
    if (firstParent != null) return 'ppid-$firstParent';
  } catch (_) {
    // 快照失败时安全回退
  }
  return 'default';
}

Map<int, ({int parentPid, String exeName})> _snapshotProcessParents() {
  final result = <int, ({int parentPid, String exeName})>{};
  final kernel32 = DynamicLibrary.open('kernel32.dll');
  final createSnapshot = kernel32
      .lookupFunction<
        _CreateToolhelp32SnapshotNative,
        _CreateToolhelp32SnapshotDart
      >('CreateToolhelp32Snapshot');
  final process32First = kernel32
      .lookupFunction<_Process32Native, _Process32Dart>('Process32FirstW');
  final process32Next = kernel32
      .lookupFunction<_Process32Native, _Process32Dart>('Process32NextW');
  final closeHandle = kernel32
      .lookupFunction<_CloseHandleNative, _CloseHandleDart>('CloseHandle');

  final snap = createSnapshot(_th32csSnapProcess, 0);
  if (snap == 0 || snap == _invalidHandleValue) return result;
  try {
    using((arena) {
      final entry = arena<_ProcessEntry32W>();
      entry.ref.dwSize = sizeOf<_ProcessEntry32W>();
      var ok = process32First(snap, entry);
      while (ok != 0) {
        final processId = entry.ref.th32ProcessID;
        final parentId = entry.ref.th32ParentProcessID;
        final nameUnits = <int>[];
        for (var i = 0; i < 260; i++) {
          final unit = entry.ref.szExeFile[i];
          if (unit == 0) break;
          nameUnits.add(unit);
        }
        result[processId] = (
          parentPid: parentId,
          exeName: String.fromCharCodes(nameUnits),
        );
        ok = process32Next(snap, entry);
      }
    });
  } finally {
    closeHandle(snap);
  }
  return result;
}
