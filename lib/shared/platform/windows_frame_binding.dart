import 'dart:async';

import 'package:flutter/widgets.dart';

/// 仅在 DXGI 确认使用软件设备时合并帧请求。硬件渲染、未知设备和强制帧
/// 沿用 Flutter 调度；没有绘制请求时不启动周期定时器。
class WindowsFrameBinding extends WidgetsFlutterBinding {
  final _clock = Stopwatch()..start();
  late final _requests = FrameRequestLimiter(
    () => _clock.elapsed,
    () => super.scheduleFrame(),
  );

  bool softwareRendering = false;

  @override
  void scheduleFrame() {
    if (!softwareRendering) return super.scheduleFrame();
    if (framesEnabled && !hasScheduledFrame) _requests.request();
  }
}

/// 每秒最多约 30 次，静止后首个请求立即响应，连续输入保留最后一次刷新。
class FrameRequestLimiter {
  FrameRequestLimiter(this._now, this._schedule);

  static const _interval = Duration(microseconds: 33334);
  final Duration Function() _now;
  final VoidCallback _schedule;
  Duration? _next;
  Timer? _pending;

  void request() {
    if (_pending != null) return;
    final due = _next;
    final remaining = due == null ? Duration.zero : due - _now();
    if (remaining > Duration.zero) {
      _pending = Timer(remaining, _submit);
    } else {
      _submit();
    }
  }

  void _submit() {
    _pending = null;
    // 以原定时刻为基准，避免定时器的毫秒级误差在连续滚动时逐帧累积。
    // 空闲或阻塞较久后从当前时刻重新计时，避免密集补帧。
    final now = _now();
    final due = _next;
    final base = due == null || now - due > _interval ~/ 4 ? now : due;
    _next = base + _interval;
    _schedule();
  }
}
