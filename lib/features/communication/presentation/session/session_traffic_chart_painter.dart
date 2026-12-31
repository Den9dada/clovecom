import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../application/session_traffic_stats.dart';

export '../../application/traffic_chart_viewport_controller.dart'
    show niceTrafficAxisMax;

/// 底层曲线与坐标轴绘制器（独立 RepaintBoundary，鼠标悬停时不重绘）。
class TrafficSeriesPainter extends CustomPainter {
  const TrafficSeriesPainter({
    required this.samples,
    required this.viewStartSec,
    required this.viewEndSec,
    required this.yMax,
    required this.showRx,
    required this.showTx,
    required this.rxColor,
    required this.txColor,
    required this.gridColor,
    required this.labelColor,
    required this.padding,
    required this.renderEpoch,
    this.softwareRendering = false,
  });

  final List<TrafficPlotSample> samples;
  final double viewStartSec;
  final double viewEndSec;
  final double yMax;
  final bool showRx;
  final bool showTx;
  final Color rxColor;
  final Color txColor;
  final Color gridColor;
  final Color labelColor;
  final EdgeInsets padding;
  final int renderEpoch;
  final bool softwareRendering;

  @override
  void paint(Canvas canvas, Size size) {
    final plotRect = _computePlotRect(size, padding);
    final span = math.max(1e-6, viewEndSec - viewStartSec);

    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0;

    final labelStyle = fluentMono(
      size: FluentFontSizes.bodyXs,
      color: labelColor,
    );

    // 水平网格与 Y 轴刻度
    const yDivs = 4;
    for (var i = 0; i <= yDivs; i++) {
      final y = plotRect.top + plotRect.height * (i / yDivs);
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        gridPaint,
      );
      final value = yMax * (1 - i / yDivs);
      final tp = TextPainter(
        text: TextSpan(text: formatTrafficRate(value), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(plotRect.left - tp.width - 8, y - tp.height / 2),
      );
      tp.dispose();
    }

    // X 轴整洁步长时间刻度（按浮点视口连续平滑滚动，不抖动）
    final maxTicks = (plotRect.width / 100).floor().clamp(2, 8);
    final stepSec = niceTrafficTimeStepSec(span, maxTicks);
    final firstTick = (viewStartSec / stepSec).ceil() * stepSec;
    final vGridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.45)
      ..strokeWidth = 1.0;
    var lastLabelRight = -1e9;
    for (var sec = firstTick; sec <= viewEndSec + 1e-6; sec += stepSec) {
      final x = _timeToX(sec.toDouble(), plotRect, viewStartSec, viewEndSec);
      if (x < plotRect.left - 0.5 || x > plotRect.right + 0.5) continue;
      canvas.drawLine(
        Offset(x, plotRect.top),
        Offset(x, plotRect.bottom),
        vGridPaint,
      );
      final tp = TextPainter(
        text: TextSpan(text: formatTrafficClock(sec), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = (x - tp.width / 2)
          .clamp(
            plotRect.left,
            math.max(plotRect.left, plotRect.right - tp.width),
          )
          .toDouble();
      if (dx >= lastLabelRight + 8) {
        tp.paint(canvas, Offset(dx, plotRect.bottom + 7));
        lastLabelRight = dx + tp.width;
      }
      tp.dispose();
    }

    if (samples.isEmpty) return;
    canvas.save();
    canvas.clipRect(plotRect);
    if (showRx) {
      _paintSeries(canvas, plotRect, (s) => s.rxBps, rxColor);
    }
    if (showTx) {
      _paintSeries(canvas, plotRect, (s) => s.txBps, txColor);
    }
    canvas.restore();
  }

  void _paintSeries(
    Canvas canvas,
    Rect plotRect,
    double Function(TrafficPlotSample) readValue,
    Color color,
  ) {
    final n = samples.length;
    final safeYMax = yMax <= 0 ? 1.0 : yMax;

    if (softwareRendering) {
      // 纯 CPU 软渲染下跳过大面积线性渐变填充，并按像素列降采样 + drawRawPoints 避开 CPU 路径三角化。
      final maxCols = math.max(1, plotRect.width.ceil());
      final coords = <double>[];
      if (n <= maxCols * 2) {
        for (var i = 0; i < n; i++) {
          final x = _timeToX(
            _sampleCenterSec(samples[i]),
            plotRect,
            viewStartSec,
            viewEndSec,
          );
          final norm = math.max(0.0, readValue(samples[i]) / safeYMax);
          final y = plotRect.bottom - plotRect.height * norm;
          coords
            ..add(x)
            ..add(y);
        }
      } else {
        final bucketSize = n / maxCols;
        for (var col = 0; col < maxCols; col++) {
          final start = (col * bucketSize).floor();
          final end = math.min(n, ((col + 1) * bucketSize).ceil());
          if (start >= end) continue;
          var minIdx = start;
          var maxIdx = start;
          var minVal = readValue(samples[start]);
          var maxVal = minVal;
          for (var i = start + 1; i < end; i++) {
            final v = readValue(samples[i]);
            if (v < minVal) {
              minVal = v;
              minIdx = i;
            }
            if (v > maxVal) {
              maxVal = v;
              maxIdx = i;
            }
          }
          final firstIdx = minIdx <= maxIdx ? minIdx : maxIdx;
          final secondIdx = minIdx <= maxIdx ? maxIdx : minIdx;
          void push(int idx) {
            final x = _timeToX(
              _sampleCenterSec(samples[idx]),
              plotRect,
              viewStartSec,
              viewEndSec,
            );
            final norm = math.max(0.0, readValue(samples[idx]) / safeYMax);
            coords
              ..add(x)
              ..add(plotRect.bottom - plotRect.height * norm);
          }

          push(firstIdx);
          if (secondIdx != firstIdx) push(secondIdx);
        }
      }
      if (coords.length < 2) return;
      final strokePaint = Paint()
        ..color = color
        ..strokeWidth = 1.5
        ..isAntiAlias = false
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.miter;
      canvas.drawRawPoints(
        ui.PointMode.polygon,
        Float32List.fromList(coords),
        strokePaint,
      );
      return;
    }

    final linePath = Path();
    final fillPath = Path();
    var lastX = plotRect.left;

    for (var i = 0; i < n; i++) {
      final x = _timeToX(
        _sampleCenterSec(samples[i]),
        plotRect,
        viewStartSec,
        viewEndSec,
      );
      // 不对上界做 clamp(0, 1)，让超出纵轴量程的峰值按真实斜率冲出上边界并由 clipRect 精准裁切
      final norm = math.max(0.0, readValue(samples[i]) / safeYMax);
      final y = plotRect.bottom - plotRect.height * norm;
      if (i == 0) {
        linePath.moveTo(x, y);
        fillPath
          ..moveTo(x, plotRect.bottom)
          ..lineTo(x, y);
      } else {
        linePath.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
      lastX = x;
    }
    fillPath
      ..lineTo(lastX, plotRect.bottom)
      ..close();

    final fillPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, plotRect.top),
        Offset(0, plotRect.bottom),
        [color.withValues(alpha: 0.22), color.withValues(alpha: 0.02)],
      )
      ..style = PaintingStyle.fill;
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant TrafficSeriesPainter oldDelegate) =>
      renderEpoch != oldDelegate.renderEpoch ||
      viewStartSec != oldDelegate.viewStartSec ||
      viewEndSec != oldDelegate.viewEndSec ||
      yMax != oldDelegate.yMax ||
      showRx != oldDelegate.showRx ||
      showTx != oldDelegate.showTx ||
      rxColor != oldDelegate.rxColor ||
      txColor != oldDelegate.txColor ||
      gridColor != oldDelegate.gridColor ||
      labelColor != oldDelegate.labelColor ||
      softwareRendering != oldDelegate.softwareRendering;
}

/// 顶层悬停十字准星与浮窗绘制器（仅由 [hoverPos] 驱动，零 Widget 重建）。
class TrafficCrosshairPainter extends CustomPainter {
  TrafficCrosshairPainter({
    required this.hoverPos,
    required this.samples,
    required this.viewStartSec,
    required this.viewEndSec,
    required this.yMax,
    required this.showRx,
    required this.showTx,
    required this.rxColor,
    required this.txColor,
    required this.lineColor,
    required this.cardBg,
    required this.cardBorder,
    required this.textPrimary,
    required this.padding,
    this.formatFrames,
  }) : super(repaint: hoverPos);

  final ValueNotifier<Offset?> hoverPos;
  final List<TrafficPlotSample> samples;
  final double viewStartSec;
  final double viewEndSec;
  final double yMax;
  final bool showRx;
  final bool showTx;
  final String Function(int count)? formatFrames;
  final Color rxColor;
  final Color txColor;
  final Color lineColor;
  final Color cardBg;
  final Color cardBorder;
  final Color textPrimary;
  final EdgeInsets padding;

  @override
  void paint(Canvas canvas, Size size) {
    final pos = hoverPos.value;
    if (pos == null || samples.isEmpty) return;
    final plotRect = _computePlotRect(size, padding);
    if (!plotRect.contains(pos)) return;

    final ratio = ((pos.dx - plotRect.left) / plotRect.width).clamp(0.0, 1.0);
    final hoverSec = viewStartSec + (viewEndSec - viewStartSec) * ratio;
    final item = _nearestSample(samples, hoverSec);
    final x = _timeToX(
      _sampleCenterSec(item),
      plotRect,
      viewStartSec,
      viewEndSec,
    ).clamp(plotRect.left, plotRect.right).toDouble();

    // 垂直准星虚线
    final linePaint = Paint()
      ..color = lineColor.withValues(alpha: 0.7)
      ..strokeWidth = 1.0;
    const dash = 4.0;
    const gap = 3.0;
    for (var y = plotRect.top; y < plotRect.bottom; y += dash + gap) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x, math.min(plotRect.bottom, y + dash)),
        linePaint,
      );
    }

    final safeYMax = yMax <= 0 ? 1.0 : yMax;
    final dotPaint = Paint();
    if (showRx) {
      final y = plotRect.bottom - plotRect.height * (item.rxBps / safeYMax);
      if (y >= plotRect.top && y <= plotRect.bottom) {
        dotPaint.color = rxColor;
        canvas.drawCircle(Offset(x, y), 3.5, dotPaint);
      }
    }
    if (showTx) {
      final y = plotRect.bottom - plotRect.height * (item.txBps / safeYMax);
      if (y >= plotRect.top && y <= plotRect.bottom) {
        dotPaint.color = txColor;
        canvas.drawCircle(Offset(x, y), 3.5, dotPaint);
      }
    }

    // 浮动数值卡片
    final timeLabel = item.startSec == item.endSec
        ? formatTrafficClock(item.startSec)
        : '${formatTrafficClock(item.startSec)} - ${formatTrafficClock(item.endSec)}';
    final lines = <TextSpan>[
      TextSpan(
        text: '$timeLabel\n',
        style: fluentMono(
          size: FluentFontSizes.bodyXs,
          weight: FontWeight.w600,
          color: textPrimary,
        ),
      ),
      if (showRx)
        TextSpan(
          text:
              'RX ${formatTrafficRate(item.rxBps)} (${formatTrafficBytes(item.rxBytes)}, ${formatFrames?.call(item.rxPackets) ?? '${item.rxPackets} 帧'})${showTx ? '\n' : ''}',
          style: fluentMono(size: FluentFontSizes.bodyXs, color: rxColor),
        ),
      if (showTx)
        TextSpan(
          text:
              'TX ${formatTrafficRate(item.txBps)} (${formatTrafficBytes(item.txBytes)}, ${formatFrames?.call(item.txPackets) ?? '${item.txPackets} 帧'})',
          style: fluentMono(size: FluentFontSizes.bodyXs, color: txColor),
        ),
    ];

    final tp = TextPainter(
      text: TextSpan(children: lines),
      textDirection: TextDirection.ltr,
    )..layout();

    const cardPad = EdgeInsets.symmetric(horizontal: 8, vertical: 6);
    final cardW = tp.width + cardPad.horizontal;
    final cardH = tp.height + cardPad.vertical;
    final left = x + 12 + cardW <= plotRect.right
        ? x + 12
        : math.max(plotRect.left + 4, x - 12 - cardW);
    final top = (pos.dy - cardH / 2)
        .clamp(
          plotRect.top + 4,
          math.max(plotRect.top + 4, plotRect.bottom - cardH - 4),
        )
        .toDouble();
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, cardW, cardH),
      const Radius.circular(6),
    );
    canvas.drawRRect(rrect, Paint()..color = cardBg.withValues(alpha: 0.96));
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = cardBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
    tp.paint(canvas, Offset(left + cardPad.left, top + cardPad.top));
    tp.dispose();
  }

  @override
  bool shouldRepaint(covariant TrafficCrosshairPainter oldDelegate) =>
      samples != oldDelegate.samples ||
      viewStartSec != oldDelegate.viewStartSec ||
      viewEndSec != oldDelegate.viewEndSec ||
      yMax != oldDelegate.yMax ||
      showRx != oldDelegate.showRx ||
      showTx != oldDelegate.showTx ||
      cardBg != oldDelegate.cardBg;
}

/// 计算整洁的横轴时间刻度步长（秒）。
int niceTrafficTimeStepSec(double spanSec, int maxTicks) {
  const steps = <int>[
    1,
    2,
    5,
    10,
    15,
    30,
    60,
    120,
    300,
    600,
    900,
    1800,
    3600,
    7200,
    14400,
    28800,
    43200,
    86400,
  ];
  final raw = spanSec / math.max(1, maxTicks);
  for (final s in steps) {
    if (s >= raw) return s;
  }
  return steps.last;
}

/// 将 Unix 秒时间戳格式化为本地 `HH:mm:ss`。
String formatTrafficClock(int epochSec) {
  final dt = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000).toLocal();
  String p(int v) => v.toString().padLeft(2, '0');
  return '${p(dt.hour)}:${p(dt.minute)}:${p(dt.second)}';
}

Rect _computePlotRect(Size size, EdgeInsets padding) => Rect.fromLTRB(
  padding.left,
  padding.top,
  math.max(padding.left + 10, size.width - padding.right),
  math.max(padding.top + 10, size.height - padding.bottom),
);

double _sampleCenterSec(TrafficPlotSample sample) =>
    (sample.startSec + sample.endSec) * 0.5;

double _timeToX(
  double sec,
  Rect plotRect,
  double viewStartSec,
  double viewEndSec,
) {
  final span = math.max(1e-6, viewEndSec - viewStartSec);
  return plotRect.left + ((sec - viewStartSec) / span) * plotRect.width;
}

TrafficPlotSample _nearestSample(
  List<TrafficPlotSample> samples,
  double targetSec,
) {
  var lo = 0;
  var hi = samples.length - 1;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (_sampleCenterSec(samples[mid]) < targetSec) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  if (lo > 0) {
    final prevDist = (targetSec - _sampleCenterSec(samples[lo - 1])).abs();
    final curDist = (_sampleCenterSec(samples[lo]) - targetSec).abs();
    if (prevDist < curDist) return samples[lo - 1];
  }
  return samples[lo];
}
