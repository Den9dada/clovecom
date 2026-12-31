import 'dart:math' as math;

import 'session_traffic_stats.dart';

/// 预设时间跨度选项（`null` 表示全量范围）。
enum TrafficRangePreset {
  oneMinute('1m', 60),
  fiveMinutes('5m', 300),
  fifteenMinutes('15m', 900),
  all('全部', null);

  const TrafficRangePreset(this.label, this.seconds);
  final String label;
  final int? seconds;
}

/// 计算整洁的纵轴上限刻度（1.2 / 2 / 2.5 / 5 / 10 阶梯）。
double niceTrafficAxisMax(double value) {
  if (value <= 10) return 10;
  final exp = math.pow(10, (math.log(value) / math.ln10).floor()).toDouble();
  final f = value / exp;
  final mult = f <= 1.2
      ? 1.2
      : f <= 2.0
      ? 2.0
      : f <= 2.5
      ? 2.5
      : f <= 5.0
      ? 5.0
      : 10.0;
  return mult * exp;
}

/// 流量统计图表视窗控制器（纯 in-process，可注入时钟，零 Flutter 渲染依赖）。
///
/// 统一持有时间窗边界、稳定秒结算裁剪、拖拽平移、锚点保持滚轮缩放、
/// Y 轴自动/手动量程及采样缓存，使展示层退化为薄手势与绘制 adapter。
class TrafficChartViewportController {
  TrafficChartViewportController({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  TrafficRangePreset? _preset = TrafficRangePreset.fiveMinutes;
  double? _customSpanSec;
  bool _followLatest = true;
  bool _autoScaleY = true;
  bool _showRx = true;
  bool _showTx = true;

  double _viewStartSec = 0;
  double _viewEndSec = 60;
  double _plotWidth = 300;

  List<TrafficPlotSample> _cachedSamples = const [];
  double _cachedYMax = 10;
  int _lastStatsVersion = -1;
  int _lastTickSec = -1;
  int _renderEpoch = 0;

  TrafficRangePreset? get preset => _preset;
  double? get customSpanSec => _customSpanSec;
  bool get followLatest => _followLatest;
  bool get autoScaleY => _autoScaleY;
  bool get showRx => _showRx;
  bool get showTx => _showTx;
  double get viewStartSec => _viewStartSec;
  double get viewEndSec => _viewEndSec;
  double get plotWidth => _plotWidth;
  List<TrafficPlotSample> get cachedSamples => _cachedSamples;
  double get cachedYMax => _cachedYMax;
  int get renderEpoch => _renderEpoch;

  bool isPresetSelected(TrafficRangePreset candidate) =>
      _followLatest && _customSpanSec == null && _preset == candidate;

  int _nowSec([int? override]) =>
      override ?? _clock().millisecondsSinceEpoch ~/ 1000;

  /// 返回最近一个已完整结算的整秒时间戳。
  ///
  /// 排除当前正在累加中的未完成秒，避免稳态曲线最右端每秒出现“垂头暴跌”假象；
  /// 仅在首笔数据刚落入当前秒时临时回退到 `firstEpochSec`。
  int latestSettledSec(SessionTrafficView stats, [int? nowSec]) {
    final currentSec = _nowSec(nowSec);
    if (stats.lastEpochSec > currentSec) return stats.lastEpochSec;
    return math.max(stats.firstEpochSec, currentSec - 1);
  }

  /// 更新视口绘制宽度；变化超过阈值时返回 `true` 提示重采样。
  bool updatePlotWidth(double width, SessionTrafficView stats) {
    if (width <= 0 || (width - _plotWidth).abs() <= 1.0) return false;
    _plotWidth = width;
    if (stats.hasData) _recomputeSamples(stats);
    return true;
  }

  /// 复位视窗状态（切换会话或清空统计时调用）。
  void reset() {
    _followLatest = true;
    _customSpanSec = null;
    _preset = TrafficRangePreset.fiveMinutes;
  }

  /// 响应底层会话数据通知：清空/复位或首笔数据到达时立即同步，返回是否需重建。
  bool onSessionChanged(SessionTrafficView stats) {
    if (!stats.hasData && _lastStatsVersion != stats.version) {
      reset();
      sync(stats, force: true);
      return true;
    }
    if (stats.hasData && _cachedSamples.isEmpty) {
      sync(stats, force: true);
      return true;
    }
    return false;
  }

  /// 定时节流刷新：仅在统计版本变化或跟底模式下时钟推进时重算，返回是否需重建。
  bool tick(SessionTrafficView stats, {int? nowSec}) {
    final currentSec = _nowSec(nowSec);
    final versionChanged = stats.version != _lastStatsVersion;
    final clockAdvanced =
        _followLatest && stats.hasData && currentSec != _lastTickSec;
    if (!versionChanged && !clockAdvanced) return false;
    sync(stats, force: false, nowSec: currentSec);
    return true;
  }

  /// 同步时钟与时间窗边界，并重算当前视口采样。
  void sync(SessionTrafficView stats, {required bool force, int? nowSec}) {
    final currentSec = _nowSec(nowSec);
    _lastStatsVersion = stats.version;
    _lastTickSec = currentSec;
    if (!stats.hasData) {
      _cachedSamples = const [];
      _cachedYMax = 10;
      _renderEpoch++;
      return;
    }

    final firstSec = stats.firstEpochSec;
    final latestSec = latestSettledSec(stats, currentSec);
    final maxEnd = math.max(firstSec + 1, latestSec).toDouble();
    if (_followLatest || force) {
      final presetSpan = _preset?.seconds;
      final desiredSpan = _customSpanSec ?? presetSpan?.toDouble();
      if (desiredSpan == null) {
        _viewStartSec = firstSec.toDouble();
        _viewEndSec = maxEnd;
      } else {
        _viewEndSec = maxEnd;
        _viewStartSec = math.max(firstSec.toDouble(), maxEnd - desiredSpan);
      }
    } else {
      final minS = firstSec.toDouble();
      final span = math.max(1.0, _viewEndSec - _viewStartSec);
      if (span >= maxEnd - minS) {
        _viewStartSec = minS;
        _viewEndSec = maxEnd;
      } else {
        _viewStartSec = _viewStartSec.clamp(minS, maxEnd - span);
        _viewEndSec = _viewStartSec + span;
      }
    }
    _recomputeSamples(stats, nowSec: currentSec);
  }

  void selectPreset(TrafficRangePreset preset, SessionTrafficView stats) {
    _preset = preset;
    _customSpanSec = null;
    _followLatest = true;
    sync(stats, force: true);
  }

  void returnToLatest(SessionTrafficView stats) {
    _followLatest = true;
    sync(stats, force: true);
  }

  void toggleRx(SessionTrafficView stats) {
    _showRx = !_showRx;
    _recomputeSamples(stats);
  }

  void toggleTx(SessionTrafficView stats) {
    _showTx = !_showTx;
    _recomputeSamples(stats);
  }

  void toggleAutoScaleY(SessionTrafficView stats) {
    _autoScaleY = !_autoScaleY;
    if (_autoScaleY) _recomputeSamples(stats);
  }

  /// 横向拖拽平移时间窗，返回是否产生变化。
  bool panByPixels(double dx, SessionTrafficView stats, {int? nowSec}) {
    if (!stats.hasData || _plotWidth <= 0) return false;
    final firstSec = stats.firstEpochSec.toDouble();
    final latestSec = latestSettledSec(stats, nowSec).toDouble();
    final maxEnd = math.max(firstSec + 1, latestSec);
    final totalSpan = maxEnd - firstSec;
    final span = (_viewEndSec - _viewStartSec).clamp(1.0, totalSpan);
    if (span >= totalSpan - 1e-6) return false;

    final deltaSec = -dx / _plotWidth * span;
    final nextStart = (_viewStartSec + deltaSec).clamp(firstSec, maxEnd - span);
    final nextEnd = nextStart + span;
    _viewStartSec = nextStart;
    _viewEndSec = nextEnd;
    _followLatest = (maxEnd - nextEnd) <= 0.5;
    _recomputeSamples(stats, nowSec: nowSec);
    return true;
  }

  /// Ctrl+滚轮缩放纵轴量程，返回是否产生变化。
  bool zoomY(double scrollDeltaDy) {
    if (scrollDeltaDy == 0) return false;
    final clampedDy = scrollDeltaDy.clamp(-240.0, 240.0);
    final factor = math.pow(1.0018, clampedDy).toDouble();
    final currentYMax = _cachedYMax <= 0 ? 10.0 : _cachedYMax;
    final nextYMax = (currentYMax * factor).clamp(10.0, 1e11);
    if ((nextYMax - currentYMax).abs() < 1e-4 && !_autoScaleY) return false;
    _autoScaleY = false;
    _cachedYMax = nextYMax;
    _renderEpoch++;
    return true;
  }

  /// 滚轮锚点缩放横轴时间窗，`anchorRatio` 范围为 `[0, 1]`，返回是否产生变化。
  bool zoomX(
    double scrollDeltaDy, {
    required double anchorRatio,
    required SessionTrafficView stats,
    int? nowSec,
  }) {
    if (scrollDeltaDy == 0 || !stats.hasData || _plotWidth <= 0) return false;
    final clampedDy = scrollDeltaDy.clamp(-240.0, 240.0);
    final factor = math.pow(1.0018, clampedDy).toDouble();
    final firstSec = stats.firstEpochSec.toDouble();
    final latestSec = latestSettledSec(stats, nowSec).toDouble();
    final maxEnd = math.max(firstSec + 1, latestSec);
    final totalSpan = math.max(1.0, maxEnd - firstSec);
    final minSpan = math.min(10.0, totalSpan);
    final currentSpan = (_viewEndSec - _viewStartSec).clamp(minSpan, totalSpan);

    final nextSpan = (currentSpan * factor).clamp(minSpan, totalSpan);
    if ((nextSpan - currentSpan).abs() < 1e-4) return false;

    final ratio = anchorRatio.clamp(0.0, 1.0);
    final anchor = _viewStartSec + currentSpan * ratio;
    var nextStart = anchor - nextSpan * ratio;
    var nextEnd = nextStart + nextSpan;
    if (nextStart < firstSec) {
      nextStart = firstSec;
      nextEnd = firstSec + nextSpan;
    }
    if (nextEnd > maxEnd) {
      nextEnd = maxEnd;
      nextStart = math.max(firstSec, maxEnd - nextSpan);
    }

    final atFullRange = (totalSpan - nextSpan) <= 0.05;
    _viewStartSec = nextStart;
    _viewEndSec = nextEnd;
    if (atFullRange) {
      _preset = TrafficRangePreset.all;
      _customSpanSec = null;
      _followLatest = true;
    } else {
      // 局部缩放时锁定当前观察窗口，避免实时时钟推进把刚放大的波形滚出视野
      _preset = null;
      _customSpanSec = nextSpan;
      _followLatest = false;
    }
    _recomputeSamples(stats, nowSec: nowSec);
    return true;
  }

  void _recomputeSamples(SessionTrafficView stats, {int? nowSec}) {
    if (!stats.hasData) {
      _cachedSamples = const [];
      _cachedYMax = 10;
      _renderEpoch++;
      return;
    }
    final settledSec = latestSettledSec(stats, nowSec);
    final sampleStart = math.max(stats.firstEpochSec, _viewStartSec.floor() - 1);
    final sampleEnd = math.max(
      sampleStart,
      math.min(settledSec, _viewEndSec.ceil() + 1),
    );
    final maxPoints = (_plotWidth / 2).round().clamp(80, 480);
    final samples = stats.sampleViewport(
      startSec: sampleStart,
      endSec: sampleEnd,
      maxPoints: maxPoints,
    );
    if (_autoScaleY || _cachedYMax <= 0) {
      var peak = 0.0;
      for (final s in samples) {
        if (s.endSec < _viewStartSec || s.startSec > _viewEndSec) continue;
        if (_showRx && s.rxBps > peak) peak = s.rxBps;
        if (_showTx && s.txBps > peak) peak = s.txBps;
      }
      _cachedYMax = niceTrafficAxisMax(peak);
    }
    _cachedSamples = samples;
    _renderEpoch++;
  }
}
