import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// 稳定滚动条滑块度量深模块。
///
/// 解决变高 `ListView`/`SliverList` 在滚动或大数据量流式增长时，
/// 因 `estimateMaxScrollOffset` 估算漂移导致滚动条滑块忽长忽短、拖拽脱手的问题：
/// - 统一桌面最小滑块长度（默认 `32px`）；
/// - 拖拽期间严格锁定滑块长度（`beginDrag()` / `endDrag()`），避免滑块在指针下伸缩；
/// - 常规滚动期间通过死区门限（`deadband`）与低通阻尼（`smoothingAlpha` + `maxStepPx`）
///   平滑吸收变高行估算抖动，同时在视口尺寸变化或内容不满一屏时立即对齐不滞后。
class StableScrollbarThumbModel {
  StableScrollbarThumbModel({
    this.minThumbLength = defaultMinThumbLength,
    this.deadbandPx = 1.5,
    this.smoothingAlpha = 0.18,
    this.maxStepPx = 8.0,
  });

  static const double defaultMinThumbLength = 32.0;

  final double minThumbLength;
  final double deadbandPx;
  final double smoothingAlpha;
  final double maxStepPx;

  double? _smoothedThumbLength;
  double? _lastTrackLength;
  bool _dragging = false;
  double? _lockedThumbLength;

  bool get isDragging => _dragging;
  double? get currentThumbLength => _dragging
      ? (_lockedThumbLength ?? _smoothedThumbLength)
      : _smoothedThumbLength;

  /// 开始拖拽滑块：锁定当前滑块长度直至 [endDrag]。
  void beginDrag({double? fallbackThumbLength}) {
    _dragging = true;
    _lockedThumbLength = _smoothedThumbLength ?? fallbackThumbLength;
  }

  /// 结束拖拽滑块：解除锁定并允许后续平滑收敛。
  void endDrag() {
    _dragging = false;
    _lockedThumbLength = null;
  }

  /// 清空内部历史状态（如切换会话、列表清空或视口重置）。
  void reset() {
    _smoothedThumbLength = null;
    _lastTrackLength = null;
    if (!_dragging) {
      _lockedThumbLength = null;
    }
  }

  /// 根据轨道长度与原始可见比例计算稳定后的滑块像素长度。
  double resolveThumbLength({
    required double trackLength,
    required double rawRatio,
  }) {
    if (trackLength <= 0 || !trackLength.isFinite) {
      reset();
      return 0;
    }
    final clampedMin = math.min(minThumbLength, trackLength);
    final safeRatio = rawRatio.isFinite ? rawRatio.clamp(0.0, 1.0) : 1.0;
    final target = (trackLength * safeRatio).clamp(clampedMin, trackLength);

    if (_dragging) {
      final locked = (_lockedThumbLength ?? _smoothedThumbLength ?? target)
          .clamp(clampedMin, trackLength);
      _lockedThumbLength = locked;
      _smoothedThumbLength = locked;
      _lastTrackLength = trackLength;
      return locked;
    }

    final trackResized =
        _lastTrackLength == null ||
        (trackLength - _lastTrackLength!).abs() > 1.0;
    _lastTrackLength = trackLength;

    // 首次采样、窗口缩放或内容已不满一屏时立即对齐，避免滞后感。
    if (_smoothedThumbLength == null ||
        trackResized ||
        target >= trackLength - 0.5) {
      _smoothedThumbLength = target;
      return target;
    }

    final prev = _smoothedThumbLength!.clamp(clampedMin, trackLength);
    final delta = target - prev;
    if (delta.abs() <= deadbandPx) {
      return prev;
    }

    var step = delta * smoothingAlpha;
    if (step.abs() > maxStepPx) {
      step = step.sign * maxStepPx;
    } else if (step.abs() < 0.5) {
      step = delta.sign * math.min(0.5, delta.abs());
    }
    final next = (prev + step).clamp(clampedMin, trackLength);
    _smoothedThumbLength = next;
    return next;
  }

  /// 将原始 [ScrollMetrics] 转换为滑块长度稳定、滚动进度百分比精确对齐的 [FixedScrollMetrics]。
  ///
  /// 仅用于喂给 `ScrollbarPainter.update(...)` 渲染滑块，绝不修改原始 `ScrollPosition` 或通知。
  ScrollMetrics stabilizeMetrics(ScrollMetrics metrics) {
    final viewport = metrics.viewportDimension;
    final rawExtent = metrics.maxScrollExtent - metrics.minScrollExtent;
    if (viewport <= 0 ||
        !viewport.isFinite ||
        rawExtent <= 0 ||
        !rawExtent.isFinite) {
      reset();
      return metrics;
    }

    final rawRatio = viewport / (viewport + rawExtent);
    final stableThumb = resolveThumbLength(
      trackLength: viewport,
      rawRatio: rawRatio,
    );

    if (stableThumb >= viewport - 0.5) {
      return metrics;
    }

    final stableRatio = (stableThumb / viewport).clamp(0.001, 0.999);
    final stableExtent = viewport * (1.0 - stableRatio) / stableRatio;
    final fraction = ((metrics.pixels - metrics.minScrollExtent) / rawExtent)
        .clamp(0.0, 1.0);
    final stablePixels = metrics.minScrollExtent + stableExtent * fraction;

    return FixedScrollMetrics(
      minScrollExtent: metrics.minScrollExtent,
      maxScrollExtent: metrics.minScrollExtent + stableExtent,
      pixels: stablePixels,
      viewportDimension: viewport,
      axisDirection: metrics.axisDirection,
      devicePixelRatio: metrics.devicePixelRatio,
    );
  }
}
