import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import 'lua_ipc_codec.dart';
import 'lua_runtime.dart';

/// Windows Job Object 兜底：宿主异常崩溃或退出时由内核自动回收全部在途 Lua 子进程。
final class _WindowsJobGuard {
  static HANDLE? _jobHandle;
  static bool _initialized = false;

  static void attachPid(int pid) {
    if (!Platform.isWindows || pid <= 0) return;
    final job = _ensureJob();
    if (job == null) return;
    final opened = OpenProcess(
      PROCESS_SET_QUOTA | PROCESS_TERMINATE,
      false,
      pid,
    );
    if (opened.value.isNull) return;
    try {
      AssignProcessToJobObject(job, opened.value);
    } finally {
      CloseHandle(opened.value);
    }
  }

  static HANDLE? _ensureJob() {
    if (_initialized) return _jobHandle;
    _initialized = true;
    final created = CreateJobObject(null, null);
    if (created.value.isNull) return null;
    // JOBOBJECT_EXTENDED_LIMIT_INFORMATION (x64 = 144 字节)：
    // BasicLimitInformation.LimitFlags 位于偏移 16，0x2000 = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE。
    const structSize = 144;
    const killOnJobClose = 0x00002000;
    final info = calloc<ffi.Uint8>(structSize);
    try {
      info.asTypedList(structSize).buffer.asByteData().setUint32(
        16,
        killOnJobClose,
        Endian.little,
      );
      final ok = SetInformationJobObject(
        created.value,
        const JOBOBJECTINFOCLASS(9),
        info.cast<ffi.Void>(),
        structSize,
      );
      if (!ok.value) {
        CloseHandle(created.value);
        return null;
      }
      _jobHandle = created.value;
      return _jobHandle;
    } finally {
      calloc.free(info);
    }
  }
}

/// 统一的 Lua 原生工作进程监督深模块。
///
/// 收敛子进程启动、Windows Job Object 绑定、串行 stdin 写队列（杜绝 flush/close 竞态）、
/// 有界 stderr 收集、二进制帧解码与确定性终止回收。
class LuaWorkerProcess {
  LuaWorkerProcess._(this._process) {
    _WindowsJobGuard.attachPid(_process.pid);
    unawaited(_process.stdin.done.catchError((Object _) {}));
    _stderrSub = _process.stderr.listen((data) {
      if (_stderr.length < 16384) {
        final text = utf8.decode(data, allowMalformed: true);
        final remaining = 16384 - _stderr.length;
        _stderr += text.length <= remaining
            ? text
            : text.substring(0, remaining);
      }
    });
    frames = LuaBinaryCodec.decodeStream(_process.stdout);
  }

  static Future<LuaWorkerProcess> start(
    String executable,
    List<String> arguments,
  ) async {
    final process = await Process.start(
      executable,
      arguments,
      runInShell: false,
    );
    return LuaWorkerProcess._(process);
  }

  final Process _process;
  late final Stream<LuaIpcFrame> frames;
  StreamSubscription<List<int>>? _stderrSub;
  Future<void> _writeChain = Future<void>.value();
  String _stderr = '';
  bool _stdinClosed = false;
  bool _terminated = false;

  String get stderrText => _stderr;
  Future<int> get exitCode => _process.exitCode;

  /// 串行发送二进制帧，确保并发写入与关闭之间不会触发 StreamSink 竞态。
  Future<void> sendBytes(Uint8List frame) {
    if (_stdinClosed || _terminated) return Future<void>.value();
    final next = _writeChain.then((_) async {
      if (_stdinClosed || _terminated) return;
      _process.stdin.add(frame);
      await _process.stdin.flush();
    });
    _writeChain = next.catchError((Object _) {});
    return next;
  }

  Future<void> closeStdin() {
    if (_stdinClosed) return _writeChain;
    _stdinClosed = true;
    final next = _writeChain.then((_) async {
      try {
        await _process.stdin.close();
      } catch (_) {}
    });
    _writeChain = next.catchError((Object _) {});
    return next;
  }

  /// 确定性终止子进程并等待退出证明；超时未确认退出时抛出 TimeoutException。
  Future<void> terminate({
    Duration gracefulTimeout = const Duration(milliseconds: 250),
    Duration killTimeout = const Duration(seconds: 3),
  }) async {
    if (_terminated) return;
    _terminated = true;
    await closeStdin();
    try {
      await _process.exitCode.timeout(gracefulTimeout);
    } on TimeoutException {
      _process.kill(ProcessSignal.sigkill);
      await _process.exitCode.timeout(killTimeout);
    } finally {
      await _stderrSub?.cancel();
      _stderrSub = null;
    }
  }
}

/// 常驻轻量只读语法校验器：复用单个 `--check-server` 子进程，将编辑器实时校验降至 ~1ms。
class LuaSyntaxValidator {
  LuaSyntaxValidator({
    required this.executable,
    required this.sdk,
    this.idleTimeout = const Duration(seconds: 30),
  });

  final String executable;
  final String sdk;
  final Duration idleTimeout;

  LuaWorkerProcess? _worker;
  StreamIterator<LuaIpcFrame>? _iterator;
  Future<void> _queue = Future<void>.value();
  Timer? _idleTimer;
  int _nextId = 0;

  Future<Map<String, dynamic>> validateSource(String source) {
    final completer = Completer<Map<String, dynamic>>();
    _queue = _queue.then((_) async {
      try {
        final result = await _validateLocked(source);
        completer.complete(result);
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  Future<Map<String, dynamic>> _validateLocked(String source) async {
    _idleTimer?.cancel();
    try {
      await _ensureWorker();
      final id = ++_nextId;
      final frame = LuaBinaryCodec.encodeFrame(
        LuaFrameType.validateReq,
        id,
        utf8.encode(source),
      );
      await _worker!.sendBytes(frame).timeout(const Duration(seconds: 5));
      final hasNext = await _iterator!
          .moveNext()
          .timeout(const Duration(seconds: 5));
      if (!hasNext) {
        final detail = _worker!.stderrText.trim();
        await _resetWorker();
        throw LuaHostError(
          'RuntimeUnavailable',
          detail.isEmpty ? 'Lua 校验进程异常退出' : detail,
        );
      }
      final reply = _iterator!.current;
      if (reply.id != id) {
        await _resetWorker();
        throw const LuaHostError('ProtocolViolation', 'Lua 校验响应编号不一致');
      }
      if (reply.type == LuaFrameType.errorResp) {
        final detail = jsonDecode(utf8.decode(reply.body));
        throw LuaHostError('ScriptError', '$detail');
      }
      if (reply.type != LuaFrameType.validateResp) {
        await _resetWorker();
        throw const LuaHostError('ProtocolViolation', 'Lua 校验响应帧类型无效');
      }
      return Map<String, dynamic>.from(
        jsonDecode(utf8.decode(reply.body)) as Map,
      );
    } catch (_) {
      await _resetWorker();
      rethrow;
    } finally {
      _scheduleIdleShutdown();
    }
  }

  Future<void> _ensureWorker() async {
    if (_worker != null && _iterator != null) return;
    final worker = await LuaWorkerProcess.start(executable, [
      sdk,
      '--check-server',
    ]);
    _worker = worker;
    _iterator = StreamIterator<LuaIpcFrame>(worker.frames);
  }

  void _scheduleIdleShutdown() {
    _idleTimer?.cancel();
    if (_worker == null) return;
    _idleTimer = Timer(idleTimeout, () => unawaited(dispose()));
  }

  Future<void> _resetWorker() async {
    _idleTimer?.cancel();
    final iterator = _iterator;
    final worker = _worker;
    _iterator = null;
    _worker = null;
    try {
      await iterator?.cancel();
    } catch (_) {}
    if (worker != null) {
      try {
        await worker.terminate();
      } catch (_) {}
    }
  }

  Future<void> dispose() => _queue = _queue.then((_) => _resetWorker());
}
