import 'dart:async';
import 'dart:convert';

import '../../../shared/scripting/lua_script_contract.dart';
import 'lua_ipc_codec.dart';
import 'lua_runtime.dart';
import 'lua_worker_process.dart';

/// 通用 Lua 脚本的独立子进程运行句柄。
///
/// 通过 `--run-general` 启动原生 Lua 5.4.9 工作进程，开放完整标准库与 `bytes.*`/`checksum.*`，
/// 实时流式输出 `print` / `io.write` / `stderr`，支持随时取消并由 Windows Job Object 兜底回收。
class LuaGeneralProcessRun implements LuaGeneralRun {
  LuaGeneralProcessRun({
    required this.runtime,
    required this.source,
    this.workingDirectory,
  }) {
    unawaited(Future<void>.delayed(Duration.zero, _start));
  }

  final LuaRuntime runtime;
  final String source;
  final String? workingDirectory;

  final _events = StreamController<LuaGeneralRunEvent>.broadcast();
  final _done = Completer<void>();
  LuaWorkerProcess? _worker;
  StreamSubscription<LuaIpcFrame>? _frameSub;
  bool _finished = false;
  bool _cancelled = false;

  @override
  Stream<LuaGeneralRunEvent> get events => _events.stream;

  @override
  Future<void> get completed => _done.future;

  Future<void> _start() async {
    if (_finished) return;
    try {
      final location = runtime.paths;
      final worker = await LuaWorkerProcess.start(location.executable, [
        location.sdk,
        '--run-general',
      ]);
      if (_cancelled) {
        await worker.terminate();
        _finish(LuaGeneralRunTerminal.cancelled);
        return;
      }
      _worker = worker;
      _frameSub = worker.frames.listen(
        _onFrame,
        onError: (Object error) => _finish(
          LuaGeneralRunTerminal.failed,
          error: 'Lua IPC 异常：$error',
        ),
        onDone: _onStreamDone,
      );
      final initPayload = <String, dynamic>{
        'source': source,
        if (workingDirectory != null && workingDirectory!.isNotEmpty)
          'working_dir': workingDirectory,
      };
      await worker.sendBytes(
        LuaBinaryCodec.encodeJson(LuaFrameType.jsonResp, 0, initPayload),
      );
    } catch (error) {
      _finish(LuaGeneralRunTerminal.failed, error: '启动 Lua 进程失败：$error');
    }
  }

  void _onFrame(LuaIpcFrame frame) {
    if (_finished) return;
    if (frame.type != LuaFrameType.jsonReq) return;
    try {
      final payload =
          jsonDecode(utf8.decode(frame.body)) as Map<String, dynamic>;
      final event = payload['event'] as String?;
      if (event == 'log') {
        final message = payload['message'] as String? ?? '';
        if (!_events.isClosed) {
          _events.add(LuaGeneralRunEvent.stdout(message));
        }
        return;
      }
      if (event == 'result') {
        final ok = payload['ok'] == true;
        if (ok) {
          _finish(LuaGeneralRunTerminal.done);
        } else {
          final err = payload['error'];
          String message = '脚本执行失败';
          if (err is Map) {
            final msg = err['message']?.toString() ?? message;
            final stack = err['stack']?.toString();
            message = stack != null && stack.trim().isNotEmpty
                ? '$msg\n$stack'
                : msg;
          } else if (err != null) {
            message = '$err';
          }
          _finish(LuaGeneralRunTerminal.failed, error: message);
        }
      }
    } catch (error) {
      _finish(LuaGeneralRunTerminal.failed, error: '解析 Lua 输出失败：$error');
    }
  }

  Future<void> _onStreamDone() async {
    if (_finished) return;
    final stderrText = _worker?.stderrText.trim() ?? '';
    if (stderrText.isNotEmpty && !_events.isClosed) {
      _events.add(LuaGeneralRunEvent.stderr(stderrText));
    }
    if (_cancelled) {
      _finish(LuaGeneralRunTerminal.cancelled);
      return;
    }
    final code = await _worker?.exitCode.catchError((_) => -1) ?? -1;
    if (code == 0) {
      _finish(LuaGeneralRunTerminal.done);
    } else {
      _finish(
        LuaGeneralRunTerminal.failed,
        error: stderrText.isNotEmpty
            ? stderrText
            : 'Lua 进程异常退出（退出码 $code）',
      );
    }
  }

  @override
  Future<void> cancel() async {
    if (_finished) return;
    _cancelled = true;
    await _worker?.terminate();
    _finish(LuaGeneralRunTerminal.cancelled);
  }

  void _finish(LuaGeneralRunTerminal terminal, {String? error}) {
    if (_finished) return;
    _finished = true;
    final stderrText = _worker?.stderrText.trim() ?? '';
    if (stderrText.isNotEmpty && terminal == LuaGeneralRunTerminal.done) {
      if (!_events.isClosed) {
        _events.add(LuaGeneralRunEvent.stderr(stderrText));
      }
    }
    if (!_events.isClosed) {
      _events.add(LuaGeneralRunEvent.finished(terminal, error: error));
      unawaited(_events.close());
    }
    unawaited(_frameSub?.cancel());
    unawaited(_worker?.terminate());
    if (!_done.isCompleted) _done.complete();
  }
}

/// 判断导入的 Lua 源码是否属于交互协议（以 `--[[protocol-config` 开头）。
bool isInteractionLuaSource(String source) {
  final content = source.startsWith('\ufeff') ? source.substring(1) : source;
  return RegExp(r'^\s*--\[\[protocol-config\b').hasMatch(content);
}
