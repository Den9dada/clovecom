import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/platform/file_dialogs.dart';
import '../../application/communication_sessions.dart';
import '../../application/session_traffic_export.dart';
import '../../application/session_traffic_stats.dart';
import 'session_traffic_chart_painter.dart';

/// 预设时间跨度选项（`null` 表示全量范围）。
enum _TrafficRangePreset {
  oneMinute('1m', 60),
  fiveMinutes('5m', 300),
  fifteenMinutes('15m', 900),
  all('全部', null);

  const _TrafficRangePreset(this.label, this.seconds);
  final String label;
  final int? seconds;
}

/// 覆盖在通信会话数据区上层的实时流量统计图表视图。
///
/// 性能架构：
/// - 底层曲线层包裹独立 [RepaintBoundary]，仅在采样刷新、视口平移/缩放或图例切换时重绘；
/// - 悬停十字准星与数值浮窗由独立 [CustomPainter] 直接监听 [ValueNotifier]，
///   鼠标移动零 `setState`、零 Widget 重建、零曲线重绘；
/// - 刷新定时器受 [TickerMode] 控制，切离标签页立即停止空转。
class SessionTrafficChartOverlay extends StatefulWidget {
  const SessionTrafficChartOverlay({
    super.key,
    required this.session,
    required this.sessionLabel,
    required this.onClose,
  });

  final OpenCommunicationSession session;
  final String sessionLabel;
  final VoidCallback onClose;

  @override
  State<SessionTrafficChartOverlay> createState() =>
      _SessionTrafficChartOverlayState();
}

class _SessionTrafficChartOverlayState
    extends State<SessionTrafficChartOverlay> {
  static const _refreshInterval = Duration(milliseconds: 500);
  static const _plotPadding = EdgeInsets.fromLTRB(74, 16, 18, 28);

  final GlobalKey _exportBoundaryKey = GlobalKey();
  final FocusNode _focusNode = FocusNode(debugLabel: 'traffic-chart-overlay');
  final ValueNotifier<Offset?> _hoverPos = ValueNotifier<Offset?>(null);

  Timer? _refreshTimer;
  bool _tickerActive = false;
  bool _exporting = false;

  _TrafficRangePreset? _preset = _TrafficRangePreset.fiveMinutes;
  double? _customSpanSec;
  bool _followLatest = true;
  bool _autoScaleY = true;
  bool _showRx = true;
  bool _showTx = true;

  // 当前视口窗口（浮点秒）
  double _viewStartSec = 0;
  double _viewEndSec = 60;
  double _lastPlotWidth = 300;

  // 缓存当前帧采样结果供底层曲线与顶层十字准星共享，避免双倍计算
  List<TrafficPlotSample> _cachedSamples = const [];
  double _cachedYMax = 10;
  int _lastStatsVersion = -1;
  int _lastTickSec = -1;
  int _renderEpoch = 0;

  SessionTrafficView get _stats => widget.session.trafficStats;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSessionChanged);
    _syncClockAndWindow(force: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.valuesOf(context).enabled;
    if (active == _tickerActive) return;
    _tickerActive = active;
    _refreshTimer?.cancel();
    _refreshTimer = active
        ? Timer.periodic(_refreshInterval, (_) => _onTick())
        : null;
  }

  @override
  void didUpdateWidget(covariant SessionTrafficChartOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_onSessionChanged);
      widget.session.addListener(_onSessionChanged);
      _resetViewState();
      _syncClockAndWindow(force: true);
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSessionChanged);
    _refreshTimer?.cancel();
    _hoverPos.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _resetViewState() {
    _followLatest = true;
    _customSpanSec = null;
    _preset = _TrafficRangePreset.fiveMinutes;
    _hoverPos.value = null;
  }

  void _onSessionChanged() {
    if (!mounted || !_tickerActive) return;
    // 清空历史/复位统计或首笔数据到达时立即响应，高频收发仍由 500ms 定时器节流合并
    if (!_stats.hasData && _lastStatsVersion != _stats.version) {
      setState(() {
        _resetViewState();
        _syncClockAndWindow(force: true);
      });
      return;
    }
    if (_stats.hasData && _cachedSamples.isEmpty) {
      setState(() => _syncClockAndWindow(force: true));
    }
  }

  void _onTick() {
    if (!mounted || !_tickerActive) return;
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final versionChanged = _stats.version != _lastStatsVersion;
    final clockAdvanced =
        _followLatest && _stats.hasData && nowSec != _lastTickSec;
    if (!versionChanged && !clockAdvanced) return;
    setState(() => _syncClockAndWindow(force: false, nowSec: nowSec));
  }

  /// 返回最近一个已完整结算的整秒时间戳。
  ///
  /// 排除当前正在累加中的未完成秒，避免稳态曲线最右端每秒出现“垂头暴跌”假象；
  /// 仅在首笔数据刚落入当前秒时临时回退到 `firstEpochSec`。
  int _latestSettledSec([int? nowSec]) {
    final currentSec = nowSec ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (_stats.lastEpochSec > currentSec) return _stats.lastEpochSec;
    return math.max(_stats.firstEpochSec, currentSec - 1);
  }

  void _syncClockAndWindow({required bool force, int? nowSec}) {
    final currentSec = nowSec ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    _lastStatsVersion = _stats.version;
    _lastTickSec = currentSec;
    if (!_stats.hasData) {
      _cachedSamples = const [];
      _cachedYMax = 10;
      _renderEpoch++;
      return;
    }

    final firstSec = _stats.firstEpochSec;
    final latestSec = _latestSettledSec(currentSec);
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
    _recomputeSamples();
  }

  void _recomputeSamples() {
    if (!_stats.hasData) {
      _cachedSamples = const [];
      _cachedYMax = 10;
      _renderEpoch++;
      return;
    }
    // 左右各多采样 1 秒覆盖浮点视口边缘，配合 Canvas clipRect 实现亚像素级平滑缩放与平移；
    // 右边界不超过最近完整结算秒，避免把正在累加中的未完成当前秒画成断崖跌落尾巴。
    final settledSec = _latestSettledSec();
    final sampleStart = math.max(
      _stats.firstEpochSec,
      _viewStartSec.floor() - 1,
    );
    final sampleEnd = math.max(
      sampleStart,
      math.min(settledSec, _viewEndSec.ceil() + 1),
    );
    final maxPoints = (_lastPlotWidth / 2).round().clamp(80, 480);
    final samples = _stats.sampleViewport(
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

  void _selectPreset(_TrafficRangePreset preset) {
    setState(() {
      _preset = preset;
      _customSpanSec = null;
      _followLatest = true;
      _syncClockAndWindow(force: true);
    });
  }

  void _returnToLatest() {
    setState(() {
      _followLatest = true;
      _syncClockAndWindow(force: true);
    });
  }

  void _handleHorizontalDragUpdate(DragUpdateDetails details) {
    if (!_stats.hasData || _lastPlotWidth <= 0) return;
    final firstSec = _stats.firstEpochSec.toDouble();
    final latestSec = _latestSettledSec().toDouble();
    final maxEnd = math.max(firstSec + 1, latestSec);
    final totalSpan = maxEnd - firstSec;
    final span = (_viewEndSec - _viewStartSec).clamp(1.0, totalSpan);
    if (span >= totalSpan - 1e-6) return;

    final deltaSec = -(details.delta.dx) / _lastPlotWidth * span;
    final nextStart = (_viewStartSec + deltaSec).clamp(firstSec, maxEnd - span);
    final nextEnd = nextStart + span;
    setState(() {
      _viewStartSec = nextStart;
      _viewEndSec = nextEnd;
      _followLatest = (maxEnd - nextEnd) <= 0.5;
      _recomputeSamples();
    });
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_stats.hasData) return;
    if (event.scrollDelta.dy == 0) return;
    final ctrlPressed = HardwareKeyboard.instance.isControlPressed;
    // 最内层先注册 PointerSignalResolver，确保 Ctrl+滚轮 在图表区仅缩放纵轴而不触发父级字号缩放
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!mounted) return;
      final clampedDy = event.scrollDelta.dy.clamp(-240.0, 240.0);
      final factor = math.pow(1.0018, clampedDy).toDouble();

      if (ctrlPressed) {
        final currentYMax = _cachedYMax <= 0 ? 10.0 : _cachedYMax;
        final nextYMax = (currentYMax * factor).clamp(10.0, 1e11);
        if ((nextYMax - currentYMax).abs() < 1e-4 && !_autoScaleY) return;
        setState(() {
          _autoScaleY = false;
          _cachedYMax = nextYMax;
          _renderEpoch++;
        });
        _hoverPos.value = event.localPosition;
        return;
      }

      if (_lastPlotWidth <= 0) return;
      final firstSec = _stats.firstEpochSec.toDouble();
      final latestSec = _latestSettledSec().toDouble();
      final maxEnd = math.max(firstSec + 1, latestSec);
      final totalSpan = math.max(1.0, maxEnd - firstSec);
      final minSpan = math.min(10.0, totalSpan);
      final currentSpan = (_viewEndSec - _viewStartSec).clamp(
        minSpan,
        totalSpan,
      );

      final nextSpan = (currentSpan * factor).clamp(minSpan, totalSpan);
      if ((nextSpan - currentSpan).abs() < 1e-4) return;

      final ratio =
          ((event.localPosition.dx - _plotPadding.left) / _lastPlotWidth).clamp(
            0.0,
            1.0,
          );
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
      setState(() {
        _viewStartSec = nextStart;
        _viewEndSec = nextEnd;
        if (atFullRange) {
          _preset = _TrafficRangePreset.all;
          _customSpanSec = null;
          _followLatest = true;
        } else {
          // 局部缩放时锁定当前观察窗口，避免实时时钟推进把刚放大的波形滚出视野
          _preset = null;
          _customSpanSec = nextSpan;
          _followLatest = false;
        }
        _recomputeSamples();
      });
      _hoverPos.value = event.localPosition;
    });
  }

  Future<void> _export(TrafficExportFormat format) async {
    if (_exporting || !_stats.hasData) return;
    final path = await FileDialogs.savePath(
      suggestedName: suggestedTrafficExportFileName(
        widget.sessionLabel,
        format,
      ),
      filter: FileDialogFilter(format.filterLabel, [format.extension]),
      confirmButtonText: '导出',
    );
    if (path == null || path.isEmpty || !mounted) return;

    setState(() => _exporting = true);
    try {
      final file = File(path);
      final isDark = context.fluentTokens.isDark;
      final int bytes;
      switch (format) {
        case TrafficExportFormat.html:
          bytes = await exportTrafficHtmlFile(
            _stats.takeSnapshot(),
            file,
            sessionLabel: widget.sessionLabel,
            darkTheme: isDark,
          );
        case TrafficExportFormat.csv:
          bytes = await exportTrafficCsvFile(_stats.takeSnapshot(), file);
        case TrafficExportFormat.png:
          // 导出前临时清除鼠标悬停线，输出干净的 2x 高清图
          final prevHover = _hoverPos.value;
          _hoverPos.value = null;
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) return;
          final boundary =
              _exportBoundaryKey.currentContext?.findRenderObject()
                  as RenderRepaintBoundary?;
          if (boundary == null) {
            throw StateError('图表画布尚未就绪，请稍后重试');
          }
          final image = await boundary.toImage(pixelRatio: 2.0);
          try {
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            if (data == null) {
              throw StateError('PNG 图像编码失败');
            }
            bytes = await exportTrafficPngFile(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
              file,
            );
          } finally {
            image.dispose();
            if (mounted) _hoverPos.value = prevHover;
          }
      }
      if (mounted) {
        showFluentToast(
          '已导出 ${format.label}（${formatTrafficBytes(bytes)}）',
          kind: FluentToastKind.success,
        );
      }
    } catch (error) {
      if (mounted) {
        showFluentToast('导出失败：$error', kind: FluentToastKind.error);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final summary = _stats.summary();
    final rxColor = tokens.statusSuccess;
    final txColor = tokens.accentPrimary;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
      },
      child: Focus(
        focusNode: _focusNode,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) {
            if (!_focusNode.hasFocus) _focusNode.requestFocus();
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onSecondaryTapDown: (_) {},
            child: ColoredBox(
              key: ValueKey('session-traffic-overlay-${widget.session.id}'),
              color: tokens.bgCanvas,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(tokens, rxColor, txColor, summary.hasData),
                  Expanded(
                    child: RepaintBoundary(
                      key: _exportBoundaryKey,
                      child: ColoredBox(
                        color: tokens.bgCanvas,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildSummaryStrip(summary, rxColor, txColor),
                            Expanded(
                              child: summary.hasData
                                  ? _buildChartCanvas(tokens, rxColor, txColor)
                                  : _buildEmptyState(tokens),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    FluentDesignTokens tokens,
    Color rxColor,
    Color txColor,
    bool hasData,
  ) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgPanel,
        border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FluentTooltip(
                  message: '返回数据区 (Esc)',
                  child: FluentInteraction(
                    key: ValueKey('traffic-chart-close-${widget.session.id}'),
                    semanticsButton: true,
                    semanticsLabel: '返回数据区',
                    onTap: widget.onClose,
                    borderRadius: FluentRadius.smBorder,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            FluentAppIcons.arrowLeft,
                            size: 13,
                            color: tokens.textPrimary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '返回',
                            style: fluentText(
                              size: FluentFontSizes.bodySm,
                              weight: FontWeight.w500,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '流量统计',
                  style: fluentText(
                    size: FluentFontSizes.bodyMd,
                    weight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(width: 10),
                for (final preset in _TrafficRangePreset.values) ...[
                  _TrafficToggleChip(
                    label: preset.label,
                    semanticsLabel: '时间跨度 ${preset.label}',
                    selected:
                        _followLatest &&
                        _customSpanSec == null &&
                        _preset == preset,
                    mono: true,
                    onTap: () => _selectPreset(preset),
                  ),
                  const SizedBox(width: 4),
                ],
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _LegendToggle(
                  label: 'RX',
                  color: rxColor,
                  active: _showRx,
                  onTap: () => setState(() {
                    _showRx = !_showRx;
                    _recomputeSamples();
                  }),
                ),
                const SizedBox(width: 6),
                _LegendToggle(
                  label: 'TX',
                  color: txColor,
                  active: _showTx,
                  onTap: () => setState(() {
                    _showTx = !_showTx;
                    _recomputeSamples();
                  }),
                ),
                const SizedBox(width: 10),
                FluentTooltip(
                  message: '开启时纵轴随视口峰值自动缩放；关闭或按住 Ctrl+滚轮 可手动缩放纵轴量程',
                  child: _TrafficToggleChip(
                    key: ValueKey('traffic-auto-scale-${widget.session.id}'),
                    label: '自动缩放',
                    semanticsLabel: '自动缩放',
                    selected: _autoScaleY,
                    onTap: () => setState(() {
                      _autoScaleY = !_autoScaleY;
                      if (_autoScaleY) _recomputeSamples();
                    }),
                  ),
                ),
                const SizedBox(width: 10),
                FluentMenuButton<TrafficExportFormat>(
                  key: ValueKey('traffic-chart-export-${widget.session.id}'),
                  enabled: hasData && !_exporting,
                  alignEnd: true,
                  tooltip: hasData ? '导出流量统计图表' : '暂无流量数据可导出',
                  entries: const [
                    FluentMenuItem(
                      value: TrafficExportFormat.html,
                      icon: FluentAppIcons.network,
                      label: '交互式图表报告 (.html)',
                    ),
                    FluentMenuItem(
                      value: TrafficExportFormat.png,
                      icon: FluentAppIcons.exportFile,
                      label: '图表高清图片 (.png)',
                    ),
                    FluentMenuItem(
                      value: TrafficExportFormat.csv,
                      icon: FluentAppIcons.table,
                      label: '原始采样数据 (.csv)',
                    ),
                  ],
                  onSelected: (format) => unawaited(_export(format)),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: hasData
                          ? tokens.bgControl
                          : tokens.controlFillDisabled,
                      borderRadius: FluentRadius.smBorder,
                      border: Border.all(color: tokens.borderDefault),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            FluentAppIcons.exportFile,
                            size: 13,
                            color: hasData
                                ? tokens.textPrimary
                                : tokens.textDisabled,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _exporting ? '导出中...' : '导出',
                            style: fluentText(
                              size: FluentFontSizes.bodySm,
                              color: hasData
                                  ? tokens.textPrimary
                                  : tokens.textDisabled,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            FluentAppIcons.chevronDown,
                            size: 11,
                            color: hasData
                                ? tokens.textSecondary
                                : tokens.textDisabled,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryStrip(
    TrafficSummary summary,
    Color rxColor,
    Color txColor,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 560;
          final cards = [
            _SummaryCard(
              label: '累计接收 (RX)',
              value: formatTrafficBytes(summary.totalRxBytes),
              sub: '${summary.totalRxPackets} 帧',
              accent: rxColor,
            ),
            _SummaryCard(
              label: '累计发送 (TX)',
              value: formatTrafficBytes(summary.totalTxBytes),
              sub: '${summary.totalTxPackets} 帧',
              accent: txColor,
            ),
            _DualRateSummaryCard(
              label: '峰值速率',
              rxValue: formatTrafficRate(summary.peakRxBps.toDouble()),
              txValue: formatTrafficRate(summary.peakTxBps.toDouble()),
              rxColor: rxColor,
              txColor: txColor,
            ),
            _DualRateSummaryCard(
              label: summary.hasData
                  ? '平均速率 (${summary.durationSec}s)'
                  : '平均速率',
              rxValue: formatTrafficRate(summary.avgRxBps),
              txValue: formatTrafficRate(summary.avgTxBps),
              rxColor: rxColor,
              txColor: txColor,
            ),
          ];
          if (narrow) {
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final card in cards)
                  SizedBox(
                    width: math.max(140, (constraints.maxWidth - 8) / 2),
                    child: card,
                  ),
              ],
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: cards[i]),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState(FluentDesignTokens tokens) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(FluentAppIcons.radar, size: 28, color: tokens.textMuted),
          const SizedBox(height: 8),
          Text(
            '暂无流量数据',
            style: fluentText(
              size: FluentFontSizes.bodyMd,
              weight: FontWeight.w500,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '产生首笔收发数据后将自动绘制实时吞吐曲线',
            style: fluentText(
              size: FluentFontSizes.bodySm,
              color: tokens.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChartCanvas(
    FluentDesignTokens tokens,
    Color rxColor,
    Color txColor,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.bgPanel,
          borderRadius: FluentRadius.controlBorder,
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final plotW = math.max(
              20.0,
              constraints.maxWidth - _plotPadding.horizontal,
            );
            final widthChanged = (plotW - _lastPlotWidth).abs() > 0.5;
            _lastPlotWidth = plotW;
            if (widthChanged && _stats.hasData) {
              _recomputeSamples();
            }
            return Stack(
              fit: StackFit.expand,
              children: [
                Listener(
                  onPointerSignal: _handlePointerSignal,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.precise,
                    onHover: (event) => _hoverPos.value = event.localPosition,
                    onExit: (_) => _hoverPos.value = null,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: _handleHorizontalDragUpdate,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // 底层曲线独立 RepaintBoundary：鼠标移动时不触发重绘
                          RepaintBoundary(
                            child: CustomPaint(
                              painter: TrafficSeriesPainter(
                                samples: _cachedSamples,
                                viewStartSec: _viewStartSec,
                                viewEndSec: _viewEndSec,
                                yMax: _cachedYMax,
                                showRx: _showRx,
                                showTx: _showTx,
                                rxColor: rxColor,
                                txColor: txColor,
                                gridColor: tokens.borderSubtle,
                                labelColor: tokens.textMuted,
                                padding: _plotPadding,
                                renderEpoch: _renderEpoch,
                              ),
                            ),
                          ),
                          // 顶层十字准星与数值浮窗：仅监听 _hoverPos，零 setState
                          CustomPaint(
                            painter: TrafficCrosshairPainter(
                              hoverPos: _hoverPos,
                              samples: _cachedSamples,
                              viewStartSec: _viewStartSec,
                              viewEndSec: _viewEndSec,
                              yMax: _cachedYMax,
                              showRx: _showRx,
                              showTx: _showTx,
                              rxColor: rxColor,
                              txColor: txColor,
                              lineColor: tokens.textMuted,
                              cardBg: tokens.bgElevated,
                              cardBorder: tokens.borderDefault,
                              textPrimary: tokens.textPrimary,
                              padding: _plotPadding,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!_followLatest)
                  Positioned(
                    right: 16,
                    bottom: 36,
                    child: FluentInteraction(
                      key: ValueKey(
                        'traffic-follow-latest-${widget.session.id}',
                      ),
                      semanticsButton: true,
                      semanticsLabel: '回到最新',
                      onTap: _returnToLatest,
                      borderRadius: FluentRadius.fullBorder,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: tokens.accentFill,
                          borderRadius: FluentRadius.fullBorder,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                FluentAppIcons.lastPage,
                                size: 12,
                                color: tokens.accentFillFg,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '回到最新',
                                style: fluentText(
                                  size: FluentFontSizes.bodySm,
                                  weight: FontWeight.w500,
                                  color: tokens.accentFillFg,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 统一二值切换按键（用于时间跨度预设与「自动缩放」开关）。
class _TrafficToggleChip extends StatelessWidget {
  const _TrafficToggleChip({
    super.key,
    required this.label,
    required this.semanticsLabel,
    required this.selected,
    required this.onTap,
    this.mono = false,
  });

  final String label;
  final String semanticsLabel;
  final bool selected;
  final VoidCallback onTap;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final style = mono
        ? fluentMono(
            size: FluentFontSizes.bodyXs,
            weight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? tokens.accentPrimary : tokens.textSecondary,
          )
        : fluentText(
            size: FluentFontSizes.bodyXs,
            weight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? tokens.accentPrimary : tokens.textSecondary,
          );
    return Semantics(
      toggled: selected,
      child: FluentInteraction(
        semanticsButton: true,
        semanticsLabel: semanticsLabel,
        onTap: onTap,
        borderRadius: FluentRadius.smBorder,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: selected ? tokens.accentSubtle : tokens.bgControl,
            borderRadius: FluentRadius.smBorder,
            border: Border.all(
              color: selected ? tokens.accentBorder : tokens.borderSubtle,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            child: Text(label, style: style),
          ),
        ),
      ),
    );
  }
}

class _LegendToggle extends StatelessWidget {
  const _LegendToggle({
    required this.label,
    required this.color,
    required this.active,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return FluentInteraction(
      semanticsButton: true,
      semanticsLabel: '切换 $label 曲线',
      onTap: onTap,
      borderRadius: FluentRadius.smBorder,
      child: Opacity(
        opacity: active ? 1.0 : 0.45,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.bgControl,
            borderRadius: FluentRadius.smBorder,
            border: Border.all(color: tokens.borderSubtle),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 7,
                  height: 7,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: fluentMono(
                    size: FluentFontSizes.bodyXs,
                    weight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.accent,
  });

  final String label;
  final String value;
  final String sub;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgPanel,
        borderRadius: FluentRadius.controlBorder,
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: fluentText(
                size: FluentFontSizes.bodyXs,
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: fluentMono(
                size: FluentFontSizes.bodyCompact,
                weight: FontWeight.w600,
                color: accent,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: fluentMono(
                size: FluentFontSizes.bodyXs,
                color: tokens.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DualRateSummaryCard extends StatelessWidget {
  const _DualRateSummaryCard({
    required this.label,
    required this.rxValue,
    required this.txValue,
    required this.rxColor,
    required this.txColor,
  });

  final String label;
  final String rxValue;
  final String txValue;
  final Color rxColor;
  final Color txColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    Widget buildRow(String tag, String value, Color color) {
      return Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              tag,
              style: fluentMono(
                size: FluentFontSizes.bodySm,
                weight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: fluentMono(
                size: FluentFontSizes.bodyMd,
                weight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
          ),
        ],
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgPanel,
        borderRadius: FluentRadius.controlBorder,
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: fluentText(
                size: FluentFontSizes.bodyXs,
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            buildRow('RX', rxValue, rxColor),
            const SizedBox(height: 2),
            buildRow('TX', txValue, txColor),
          ],
        ),
      ),
    );
  }
}
