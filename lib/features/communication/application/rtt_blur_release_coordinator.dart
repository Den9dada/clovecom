import 'dart:async';

import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/shared/transport/rtt_params.dart';

import '../../../shared/platform/file_dialogs.dart';

/// 每条连接独立等待关闭或恢复。窗口事件只更新最新意图，不提前消耗恢复资格。
class RttBlurReleaseCoordinator {
  RttBlurReleaseCoordinator({this.readWindowFocus, this.onError});

  final Future<bool> Function()? readWindowFocus;
  final void Function(bool restoring, Object error)? onError;

  final _running = <String, Future<void>>{};
  CommunicationRuntime? _runtime;
  bool _focused = true;
  bool _disposed = false;
  bool _refreshScheduled = false;
  Future<void>? _dialogWait;
  int _revision = 0;

  static Future<T> suppressDuring<T>(Future<T> Function() action) =>
      FileDialogs.whileSelecting(action);

  int get suspendedCount => _runtime?.snapshot.connections
      .where((c) => c.releasedForBlur).length ?? 0;

  Future<void> onWindowBlur(CommunicationRuntime runtime) =>
      _focusChanged(runtime, false);

  Future<void> onWindowFocus(CommunicationRuntime runtime) =>
      _focusChanged(runtime, true);

  Future<void> _focusChanged(CommunicationRuntime runtime, bool focused) {
    if (_disposed) return Future.value();
    _revision++;
    if (!_focused) _runtime?.removeListener(_changed);
    _focused = focused;
    _runtime = runtime;
    if (!focused) runtime.addListener(_changed);
    return _reconcile();
  }

  void _changed() {
    if (_focused || _disposed || _refreshScheduled) return;
    _refreshScheduled = true;
    // 避免从任务/重试通知内重入连接生命周期。
    scheduleMicrotask(() {
      _refreshScheduled = false;
      if (!_disposed && !_focused) unawaited(_reconcile());
    });
  }

  Future<void> _afterDialog(Future<void> pending) async {
    await pending;
    final revision = _revision;
    try {
      if (!_disposed && !_focused && readWindowFocus != null) {
        final focused = await readWindowFocus!();
        if (!_disposed && _revision == revision && focused) {
          await _focusChanged(_runtime!, true);
        }
      }
    } catch (_) {
      // 窗口平台暂不可用时沿用最后一次实际收到的焦点事件。
    } finally {
      _dialogWait = null;
      _changed();
    }
  }

  Future<void> _reconcile() async {
    final runtime = _runtime;
    if (_disposed || runtime == null) return;
    if (FileDialogs.pending case final pending? when !_focused) {
      _dialogWait ??= _afterDialog(pending);
      return;
    }
    if (!_focused && _dialogWait != null) {
      await _dialogWait;
      if (_disposed || _focused || FileDialogs.pending != null) return;
    }
    final pending = <Future<void>>[];
    for (final connection in runtime.snapshot.connections) {
      final rtt = connection.definition.rtt;
      if (rtt == null ||
          rtt.backend != RttBackendKind.probeRs ||
          !rtt.releaseProbeOnBlur) {
        continue;
      }
      final id = connection.id;
      pending.add(_running.putIfAbsent(id, () =>
        _drive(runtime, id).whenComplete(() { _running.remove(id); })));
    }
    await Future.wait(pending);
  }

  Future<void> _drive(CommunicationRuntime runtime, String id) async {
    while (!_disposed && identical(runtime, _runtime)) {
      final focus = _focused;
      try {
        if (focus) {
          await runtime.resumeProbeAfterBlur(id);
        } else {
          if (FileDialogs.pending != null || _dialogWait != null) return;
          await runtime.releaseProbeForBlur(id);
        }
      } catch (error) {
        if (!_disposed) onError?.call(focus, error);
        return;
      }
      if (focus == _focused) return;
    }
  }

  void dispose() {
    _disposed = true;
    _runtime?.removeListener(_changed);
    _runtime = null;
  }
}
