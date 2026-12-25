import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

const int _kJobObjectExtendedLimitInformation = 9;
const int _kJobObjectLimitKillOnJobClose = 0x00002000;
const int _kProcessSetQuota = 0x0100;
const int _kProcessTerminate = 0x0001;

// x64 Windows 下 JOBOBJECT_EXTENDED_LIMIT_INFORMATION 结构体总大小为 144 字节：
// - BasicLimitInformation (JOBOBJECT_BASIC_LIMIT_INFORMATION): 64 bytes
//   - PerProcessUserTimeLimit (8), PerJobUserTimeLimit (8),
//   - LimitFlags (Uint32 @ offset 16)
// - IoInfo (48 bytes), ProcessMemoryLimit (8), JobMemoryLimit (8),
//   PeakProcessMemoryUsed (8), PeakJobMemoryUsed (8)
const int _kJobObjectExtendedLimitInfoSize = 144;
const int _kLimitFlagsOffset = 16;

typedef _CreateJobObjectWNative =
    IntPtr Function(Pointer<Void> lpJobAttributes, Pointer<Utf16> lpName);
typedef _CreateJobObjectWDart =
    int Function(Pointer<Void> lpJobAttributes, Pointer<Utf16> lpName);
typedef _SetInfoJobObjectNative =
    Int32 Function(
      IntPtr hJob,
      Int32 jobObjectInfoClass,
      Pointer<Void> lpJobObjectInfo,
      Uint32 cbJobObjectInfoLength,
    );
typedef _SetInfoJobObjectDart =
    int Function(
      int hJob,
      int jobObjectInfoClass,
      Pointer<Void> lpJobObjectInfo,
      int cbJobObjectInfoLength,
    );
typedef _OpenProcessNative =
    IntPtr Function(Uint32 dwDesiredAccess, Int32 bInheritHandle, Uint32 dwProcessId);
typedef _OpenProcessDart =
    int Function(int dwDesiredAccess, int bInheritHandle, int dwProcessId);
typedef _AssignProcessToJobObjectNative =
    Int32 Function(IntPtr hJob, IntPtr hProcess);
typedef _AssignProcessToJobObjectDart = int Function(int hJob, int hProcess);
typedef _CloseHandleNative = Int32 Function(IntPtr hObject);
typedef _CloseHandleDart = int Function(int hObject);

/// Windows Job Object 托管器：将 Sidecar 子进程绑定到父进程生命周期。
///
/// 启用 `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` 后，即使 Flutter 主进程崩溃或被强杀，
/// Windows 内核也会立即终止子进程并释放占用的 USB 调试探针，彻底杜绝僵尸进程。
class Win32ProcessJob {
  Win32ProcessJob._(this._hJob);

  int _hJob;

  static _CreateJobObjectWDart? _createJobObjectW;
  static _SetInfoJobObjectDart? _setInfoJobObject;
  static _OpenProcessDart? _openProcess;
  static _AssignProcessToJobObjectDart? _assignProcess;
  static _CloseHandleDart? _closeHandle;
  static bool _initialized = false;

  static void _ensureLoaded() {
    if (_initialized) return;
    _initialized = true;
    if (!Platform.isWindows) return;
    try {
      final k32 = DynamicLibrary.open('kernel32.dll');
      _createJobObjectW = k32
          .lookupFunction<_CreateJobObjectWNative, _CreateJobObjectWDart>(
            'CreateJobObjectW',
          );
      _setInfoJobObject = k32
          .lookupFunction<_SetInfoJobObjectNative, _SetInfoJobObjectDart>(
            'SetInformationJobObject',
          );
      _openProcess = k32.lookupFunction<_OpenProcessNative, _OpenProcessDart>(
        'OpenProcess',
      );
      _assignProcess = k32
          .lookupFunction<
            _AssignProcessToJobObjectNative,
            _AssignProcessToJobObjectDart
          >('AssignProcessToJobObject');
      _closeHandle = k32.lookupFunction<_CloseHandleNative, _CloseHandleDart>(
        'CloseHandle',
      );
    } catch (_) {}
  }

  /// 创建带 `KILL_ON_JOB_CLOSE` 策略的 Job Object；非 Windows 或失败时返回 `null`。
  static Win32ProcessJob? createKillOnClose() {
    if (!Platform.isWindows) return null;
    _ensureLoaded();
    final create = _createJobObjectW;
    final setInfo = _setInfoJobObject;
    final close = _closeHandle;
    if (create == null || setInfo == null || close == null) return null;

    final hJob = create(nullptr, nullptr);
    if (hJob == 0) return null;

    final infoBuf = calloc<Uint8>(_kJobObjectExtendedLimitInfoSize);
    try {
      (infoBuf.cast<Uint32>() + (_kLimitFlagsOffset ~/ 4)).value =
          _kJobObjectLimitKillOnJobClose;
      final ok = setInfo(
        hJob,
        _kJobObjectExtendedLimitInformation,
        infoBuf.cast(),
        _kJobObjectExtendedLimitInfoSize,
      );
      if (ok == 0) {
        close(hJob);
        return null;
      }
      return Win32ProcessJob._(hJob);
    } finally {
      calloc.free(infoBuf);
    }
  }

  /// 将指定 PID 的子进程绑定到此 Job Object。
  bool assignPid(int pid) {
    if (_hJob == 0 || !Platform.isWindows) return false;
    final openProc = _openProcess;
    final assign = _assignProcess;
    final close = _closeHandle;
    if (openProc == null || assign == null || close == null) return false;

    final hProc = openProc(_kProcessSetQuota | _kProcessTerminate, 0, pid);
    if (hProc == 0) return false;
    try {
      return assign(_hJob, hProc) != 0;
    } finally {
      close(hProc);
    }
  }

  /// 关闭 Job 句柄（同时触发内核立即终止所有尚未退出的绑定子进程）。
  void close() {
    if (_hJob == 0) return;
    final h = _hJob;
    _hJob = 0;
    _closeHandle?.call(h);
  }
}
