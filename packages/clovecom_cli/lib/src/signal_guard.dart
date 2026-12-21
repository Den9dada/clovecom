import 'dart:async';
import 'dart:io';

/// 跨平台信号守护：Windows 仅监听 SIGINT，非 Windows 同时监听 SIGTERM。
class SignalGuard {
  final List<Future<void> Function()> _cleanups = [];
  StreamSubscription<ProcessSignal>? _sigintSub;
  StreamSubscription<ProcessSignal>? _sigtermSub;
  final Completer<void> _cancelled = Completer<void>();
  bool _triggered = false;

  bool get isCancelled => _triggered;
  Future<void> get onCancelled => _cancelled.future;

  void install() {
    _sigintSub ??= ProcessSignal.sigint.watch().listen((_) {
      unawaited(cancel());
    });
    if (!Platform.isWindows) {
      _sigtermSub ??= ProcessSignal.sigterm.watch().listen((_) {
        unawaited(cancel());
      });
    }
  }

  void registerCleanup(Future<void> Function() cleanup) {
    _cleanups.add(cleanup);
  }

  Future<void> cancel() async {
    if (_triggered) return;
    _triggered = true;
    if (!_cancelled.isCompleted) _cancelled.complete();
    // dispose 可能与中断清理并行，遍历快照避免漏掉后续回调。
    for (final cleanup in _cleanups.reversed.toList()) {
      try {
        await cleanup();
      } catch (_) {
        // 清理阶段尽量释放全部资源，不中断后续清理。
      }
    }
  }

  Future<void> dispose() async {
    await _sigintSub?.cancel();
    await _sigtermSub?.cancel();
    _sigintSub = null;
    _sigtermSub = null;
    _cleanups.clear();
  }
}
