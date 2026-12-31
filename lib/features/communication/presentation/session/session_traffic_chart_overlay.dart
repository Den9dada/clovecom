import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../../../shared/platform/file_dialogs.dart';
import '../../application/communication_sessions.dart';
import '../../application/session_traffic_export.dart';
import '../../application/session_traffic_stats.dart';
import '../../application/traffic_chart_viewport_controller.dart';
import 'session_traffic_chart_painter.dart';

extension _TrafficRangePresetL10n on TrafficRangePreset {
  String localizedLabel(AppLocalizations l10n) =>
      this == TrafficRangePreset.all ? l10n.rttAllLabel : label;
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
  final TrafficChartViewportController _viewport =
      TrafficChartViewportController();

  Timer? _refreshTimer;
  bool _tickerActive = false;
  bool _exporting = false;

  SessionTrafficView get _stats => widget.session.trafficStats;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSessionChanged);
    _viewport.sync(_stats, force: true);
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
      _viewport.reset();
      _hoverPos.value = null;
      _viewport.sync(_stats, force: true);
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

  void _onSessionChanged() {
    if (!mounted || !_tickerActive) return;
    if (_viewport.onSessionChanged(_stats)) {
      if (!_stats.hasData) _hoverPos.value = null;
      setState(() {});
    }
  }

  void _onTick() {
    if (!mounted || !_tickerActive) return;
    if (_viewport.tick(_stats)) {
      setState(() {});
    }
  }

  void _selectPreset(TrafficRangePreset preset) {
    setState(() => _viewport.selectPreset(preset, _stats));
  }

  void _returnToLatest() {
    setState(() => _viewport.returnToLatest(_stats));
  }

  void _handleHorizontalDragUpdate(DragUpdateDetails details) {
    if (_viewport.panByPixels(details.delta.dx, _stats)) {
      setState(() {});
    }
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_stats.hasData) return;
    if (event.scrollDelta.dy == 0) return;
    final ctrlPressed = HardwareKeyboard.instance.isControlPressed;
    // 最内层先注册 PointerSignalResolver，确保 Ctrl+滚轮 在图表区仅缩放纵轴而不触发父级字号缩放
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!mounted) return;
      final changed = ctrlPressed
          ? _viewport.zoomY(event.scrollDelta.dy)
          : _viewport.zoomX(
              event.scrollDelta.dy,
              anchorRatio:
                  (event.localPosition.dx - _plotPadding.left) /
                  _viewport.plotWidth,
              stats: _stats,
            );
      if (changed) {
        setState(() {});
        _hoverPos.value = event.localPosition;
      }
    });
  }

  Future<void> _export(TrafficExportFormat format) async {
    if (_exporting || !_stats.hasData) return;
    final l10n = context.l10n;
    final filterLabel = switch (format) {
      TrafficExportFormat.html => l10n.trafficExportFilterHtml,
      TrafficExportFormat.png => l10n.trafficExportFilterPng,
      TrafficExportFormat.csv => l10n.trafficExportFilterCsv,
    };
    final formatLabel = switch (format) {
      TrafficExportFormat.html => l10n.trafficExportHtml,
      TrafficExportFormat.png => l10n.trafficExportPng,
      TrafficExportFormat.csv => l10n.trafficExportCsv,
    };
    final path = await FileDialogs.savePath(
      suggestedName: suggestedTrafficExportFileName(
        widget.sessionLabel,
        format,
      ),
      filter: FileDialogFilter(filterLabel, [format.extension]),
      confirmButtonText: l10n.commonExport,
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
            throw StateError(l10n.trafficChartNotReady);
          }
          final image = await boundary.toImage(pixelRatio: 2.0);
          try {
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            if (data == null) {
              throw StateError(l10n.trafficPngEncodeFailed);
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
          l10n.trafficExportedToast(formatLabel, formatTrafficBytes(bytes)),
          kind: FluentToastKind.success,
        );
      }
    } catch (error) {
      if (mounted) {
        showFluentToast(
          l10n.commExportFailedToast('$error'),
          kind: FluentToastKind.error,
        );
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
    final l10n = context.l10n;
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
                  message: l10n.trafficBackTooltip,
                  child: FluentInteraction(
                    key: ValueKey('traffic-chart-close-${widget.session.id}'),
                    semanticsButton: true,
                    semanticsLabel: l10n.trafficBackSemantics,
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
                            l10n.trafficBackButton,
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
                  l10n.trafficTitle,
                  style: fluentText(
                    size: FluentFontSizes.bodyMd,
                    weight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(width: 10),
                for (final preset in TrafficRangePreset.values) ...[
                  _TrafficToggleChip(
                    label: preset.localizedLabel(l10n),
                    semanticsLabel: l10n.trafficRangeSemantics(
                      preset.localizedLabel(l10n),
                    ),
                    selected: _viewport.isPresetSelected(preset),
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
                  active: _viewport.showRx,
                  onTap: () => setState(() => _viewport.toggleRx(_stats)),
                ),
                const SizedBox(width: 6),
                _LegendToggle(
                  label: 'TX',
                  color: txColor,
                  active: _viewport.showTx,
                  onTap: () => setState(() => _viewport.toggleTx(_stats)),
                ),
                const SizedBox(width: 10),
                FluentTooltip(
                  message: l10n.trafficAutoScaleTooltip,
                  child: _TrafficToggleChip(
                    key: ValueKey('traffic-auto-scale-${widget.session.id}'),
                    label: l10n.trafficAutoScaleLabel,
                    semanticsLabel: l10n.trafficAutoScaleLabel,
                    selected: _viewport.autoScaleY,
                    onTap: () =>
                        setState(() => _viewport.toggleAutoScaleY(_stats)),
                  ),
                ),
                const SizedBox(width: 10),
                FluentMenuButton<TrafficExportFormat>(
                  key: ValueKey('traffic-chart-export-${widget.session.id}'),
                  enabled: hasData && !_exporting,
                  alignEnd: true,
                  tooltip: hasData
                      ? l10n.trafficExportTooltip
                      : l10n.trafficExportEmptyTooltip,
                  entries: [
                    FluentMenuItem(
                      value: TrafficExportFormat.html,
                      icon: FluentAppIcons.network,
                      label: l10n.trafficExportHtml,
                    ),
                    FluentMenuItem(
                      value: TrafficExportFormat.png,
                      icon: FluentAppIcons.exportFile,
                      label: l10n.trafficExportPng,
                    ),
                    FluentMenuItem(
                      value: TrafficExportFormat.csv,
                      icon: FluentAppIcons.table,
                      label: l10n.trafficExportCsv,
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
                            _exporting
                                ? l10n.trafficExporting
                                : l10n.commonExport,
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
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 560;
          final cards = [
            _SummaryCard(
              label: l10n.trafficTotalRx,
              value: formatTrafficBytes(summary.totalRxBytes),
              sub: l10n.trafficFramesCount(summary.totalRxPackets),
              accent: rxColor,
            ),
            _SummaryCard(
              label: l10n.trafficTotalTx,
              value: formatTrafficBytes(summary.totalTxBytes),
              sub: l10n.trafficFramesCount(summary.totalTxPackets),
              accent: txColor,
            ),
            _DualRateSummaryCard(
              label: l10n.trafficPeakRate,
              rxValue: formatTrafficRate(summary.peakRxBps.toDouble()),
              txValue: formatTrafficRate(summary.peakTxBps.toDouble()),
              rxColor: rxColor,
              txColor: txColor,
            ),
            _DualRateSummaryCard(
              label: summary.hasData
                  ? l10n.trafficAvgRateDuration(summary.durationSec)
                  : l10n.trafficAvgRate,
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
    final l10n = context.l10n;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(FluentAppIcons.radar, size: 28, color: tokens.textMuted),
          const SizedBox(height: 8),
          Text(
            l10n.trafficEmptyTitle,
            style: fluentText(
              size: FluentFontSizes.bodyMd,
              weight: FontWeight.w500,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.trafficEmptyDesc,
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
            _viewport.updatePlotWidth(plotW, _stats);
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
                              willChange: true,
                              painter: TrafficSeriesPainter(
                                samples: _viewport.cachedSamples,
                                viewStartSec: _viewport.viewStartSec,
                                viewEndSec: _viewport.viewEndSec,
                                yMax: _viewport.cachedYMax,
                                showRx: _viewport.showRx,
                                showTx: _viewport.showTx,
                                rxColor: rxColor,
                                txColor: txColor,
                                gridColor: tokens.borderSubtle,
                                labelColor: tokens.textMuted,
                                padding: _plotPadding,
                                renderEpoch: _viewport.renderEpoch,
                                softwareRendering: tokens.softwareRendering,
                              ),
                            ),
                          ),
                          // 顶层十字准星与数值浮窗：仅监听 _hoverPos，零 setState
                          CustomPaint(
                            painter: TrafficCrosshairPainter(
                              hoverPos: _hoverPos,
                              samples: _viewport.cachedSamples,
                              viewStartSec: _viewport.viewStartSec,
                              viewEndSec: _viewport.viewEndSec,
                              yMax: _viewport.cachedYMax,
                              showRx: _viewport.showRx,
                              showTx: _viewport.showTx,
                              rxColor: rxColor,
                              txColor: txColor,
                              lineColor: tokens.textMuted,
                              cardBg: tokens.bgElevated,
                              cardBorder: tokens.borderDefault,
                              textPrimary: tokens.textPrimary,
                              padding: _plotPadding,
                              formatFrames: context.l10n.trafficFramesCount,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!_viewport.followLatest)
                  Positioned(
                    right: 16,
                    bottom: 36,
                    child: FluentInteraction(
                      key: ValueKey(
                        'traffic-follow-latest-${widget.session.id}',
                      ),
                      semanticsButton: true,
                      semanticsLabel: context.l10n.commJumpToLatest,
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
                                context.l10n.commJumpToLatest,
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
      semanticsLabel: context.l10n.trafficToggleCurveSemantics(label),
      onTap: onTap,
      borderRadius: FluentRadius.smBorder,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: active
              ? tokens.bgControl
              : tokens.bgControl.withValues(alpha: 0.45),
          borderRadius: FluentRadius.smBorder,
          border: Border.all(
            color: active
                ? tokens.borderSubtle
                : tokens.borderSubtle.withValues(alpha: 0.45),
          ),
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
                    color: active ? color : color.withValues(alpha: 0.45),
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
                  color: active
                      ? tokens.textPrimary
                      : tokens.textPrimary.withValues(alpha: 0.45),
                ),
              ),
            ],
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
