import 'dart:async';

import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/shared/transport/rtt_params.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../../../shared/workbench/workspace_surface.dart';
import '../../application/communication_sessions.dart';
import '../../application/session_traffic_stats.dart';
import 'rtt_toolbar_flyout.dart';

/// 通信会话顶部精简共享工具栏（双模式共用）。
///
/// 左侧固定连接/断开按钮，右侧固定 `RX / TX` 字节与实时速率。
class SessionToolbar extends StatefulWidget {
  const SessionToolbar({
    super.key,
    required this.session,
    required this.connection,
    required this.onToggleConnection,
    this.onModeChanged,
    this.trafficChartOpen = false,
    this.onToggleTrafficChart,
  });

  final OpenCommunicationSession session;
  final ConnectionSnapshot connection;
  final VoidCallback? onToggleConnection;
  final ValueChanged<SessionViewMode>? onModeChanged;
  final bool trafficChartOpen;
  final VoidCallback? onToggleTrafficChart;

  @override
  State<SessionToolbar> createState() => _SessionToolbarState();
}

class _SessionToolbarState extends State<SessionToolbar> {
  static const _statsThrottleInterval = Duration(milliseconds: 100);

  Timer? _rateTimer;
  Timer? _statsThrottleTimer;
  bool _active = false;
  bool _pendingStatsUpdate = false;
  SessionViewMode? _lastMode;
  int _lastSampleRx = 0;
  int _lastSampleTx = 0;
  int _prevHalfRx = 0;
  int _prevHalfTx = 0;
  double _rxRateBps = 0;
  double _txRateBps = 0;

  OpenCommunicationSession get session => widget.session;

  @override
  void initState() {
    super.initState();
    _resetSampler();
    session.addListener(_onSessionChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.valuesOf(context).enabled;
    if (active == _active) return;
    _active = active;
    _rateTimer?.cancel();
    _resetSampler();
    _rateTimer = active
        ? Timer.periodic(const Duration(milliseconds: 500), _sampleRate)
        : null;
  }

  @override
  void didUpdateWidget(covariant SessionToolbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session == session) return;
    oldWidget.session.removeListener(_onSessionChanged);
    session.addListener(_onSessionChanged);
    _resetSampler();
  }

  @override
  void dispose() {
    session.removeListener(_onSessionChanged);
    _rateTimer?.cancel();
    _statsThrottleTimer?.cancel();
    super.dispose();
  }

  void _resetSampler() {
    _statsThrottleTimer?.cancel();
    _statsThrottleTimer = null;
    _pendingStatsUpdate = false;
    _lastMode = session.display.mode;
    _lastSampleRx = session.receivedBytes;
    _lastSampleTx = session.sentBytes;
    _prevHalfRx = 0;
    _prevHalfTx = 0;
    _rxRateBps = 0;
    _txRateBps = 0;
  }

  void _onSessionChanged() {
    if (!mounted || !_active) return;
    final countersReset =
        session.receivedBytes < _lastSampleRx ||
        session.sentBytes < _lastSampleTx;
    // 模式切换或收发计数复位立即响应，高频字节统计按 100ms 前后沿节流合并，避免每包重绘工具栏
    if (session.display.mode != _lastMode || countersReset) {
      _lastMode = session.display.mode;
      if (countersReset) {
        _lastSampleRx = session.receivedBytes;
        _lastSampleTx = session.sentBytes;
        _prevHalfRx = 0;
        _prevHalfTx = 0;
        _rxRateBps = 0;
        _txRateBps = 0;
      }
      _statsThrottleTimer?.cancel();
      _statsThrottleTimer = null;
      _pendingStatsUpdate = false;
      setState(() {});
      return;
    }
    if (_statsThrottleTimer == null) {
      setState(() {});
      _statsThrottleTimer = Timer(_statsThrottleInterval, _flushPendingStats);
    } else {
      _pendingStatsUpdate = true;
    }
  }

  void _flushPendingStats() {
    _statsThrottleTimer = null;
    if (!mounted || !_pendingStatsUpdate) return;
    _pendingStatsUpdate = false;
    setState(() {});
    _statsThrottleTimer = Timer(_statsThrottleInterval, _flushPendingStats);
  }

  void _sampleRate(Timer _) {
    if (!mounted) return;
    final rxDelta = (session.receivedBytes - _lastSampleRx).clamp(0, 1 << 60);
    final txDelta = (session.sentBytes - _lastSampleTx).clamp(0, 1 << 60);
    _lastSampleRx = session.receivedBytes;
    _lastSampleTx = session.sentBytes;
    // 1 秒滑动窗口（累加相邻两个 500ms 槽），消除 1Hz 周期发包在 500ms 采样下翻倍抖动的问题
    final nextRx = (_prevHalfRx + rxDelta).toDouble();
    final nextTx = (_prevHalfTx + txDelta).toDouble();
    _prevHalfRx = rxDelta;
    _prevHalfTx = txDelta;
    if (nextRx != _rxRateBps || nextTx != _txRateBps) {
      setState(() {
        _rxRateBps = nextRx;
        _txRateBps = nextTx;
      });
    }
  }

  static String _formatRate(double bps) =>
      bps <= 0 ? '' : ' (${formatTrafficRate(bps)})';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final toolbarBg = WorkspaceSurface.fill(context, tokens.bgPanel);
    final toolbarFg = tokens.textSecondary;
    final connection = widget.connection;
    final connected = connection.connected;
    final linkTooltip = switch (connection.phase) {
      ConnectionPhase.open => l10n.commToolbarConnectedTooltip,
      ConnectionPhase.reconnecting => l10n.commToolbarReconnectingTooltip(
        connection.detail ?? l10n.commPhaseReconnecting,
      ),
      ConnectionPhase.opening => l10n.commToolbarConnectingTooltip,
      ConnectionPhase.listening => l10n.commToolbarListeningTooltip,
      _ => l10n.commToolbarDisconnectedTooltip,
    };

    return SizedBox(
      key: ValueKey('session-toolbar-${session.id}'),
      height: 28,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: toolbarBg,
          border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
        ),
        child: IconTheme(
          data: IconThemeData(color: toolbarFg, size: 14),
          child: Row(
            children: [
              const SizedBox(width: 8),
              FluentTooltip(
                message: linkTooltip,
                child: SizedBox(
                  width: 24,
                  height: 20,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: connected
                          ? tokens.statusSuccessBg
                          : tokens.bgElevated,
                      borderRadius: FluentRadius.smBorder,
                      border: Border.all(
                        color: connected
                            ? tokens.statusSuccess.withValues(alpha: 0.4)
                            : tokens.borderDefault,
                      ),
                    ),
                    child: FluentInteraction(
                      key: ValueKey('session-link-${session.id}'),
                      semanticsButton: true,
                      semanticsLabel: linkTooltip,
                      onTap: widget.onToggleConnection,
                      borderRadius: FluentRadius.smBorder,
                      child: Center(
                        child: Icon(
                          connected
                              ? FluentAppIcons.link
                              : FluentAppIcons.linkOff,
                          size: 13,
                          color: connected
                              ? tokens.statusSuccess
                              : tokens.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (connection.definition.isRtt) ...[
                const SizedBox(width: 6),
                RttToolbarFlyoutButton(
                  session: session,
                  connection: connection,
                ),
                if (connection.definition.rtt!.backend !=
                    RttBackendKind.tcpServer) ...[
                  const SizedBox(width: 6),
                  RttFlashToolbarButton(
                    session: session,
                    connection: connection,
                  ),
                ],
              ],
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 8, right: 2),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FluentTooltip(
                      message: l10n.commToolbarTrafficTooltip(
                        session.receivedBytes,
                        session.receivedPackets,
                        session.sentBytes,
                        session.sentPackets,
                        widget.onToggleTrafficChart != null
                            ? (widget.trafficChartOpen
                                  ? l10n.commToolbarTrafficCloseHint
                                  : l10n.commToolbarTrafficOpenHint)
                            : '',
                      ),
                      child: FluentInteraction(
                        key: ValueKey('session-statistics-trigger-${session.id}'),
                        semanticsButton: widget.onToggleTrafficChart != null,
                        semanticsLabel: widget.trafficChartOpen
                            ? l10n.commToolbarCloseChartSemantics
                            : l10n.commToolbarOpenChartSemantics,
                        onTap: widget.onToggleTrafficChart,
                        borderRadius: FluentRadius.smBorder,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: widget.trafficChartOpen
                                ? tokens.accentSubtle
                                : null,
                            borderRadius: FluentRadius.smBorder,
                            border: widget.trafficChartOpen
                                ? Border.all(color: tokens.accentBorder)
                                : null,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Text(
                              'RX ${formatTrafficBytes(session.receivedBytes)}${_formatRate(_rxRateBps)} · '
                              'TX ${formatTrafficBytes(session.sentBytes)}${_formatRate(_txRateBps)}',
                              key: ValueKey('session-statistics-${session.id}'),
                              overflow: TextOverflow.ellipsis,
                              style: fluentMono(
                                size: FluentFontSizes.bodySm,
                                color: widget.trafficChartOpen
                                    ? tokens.accentPrimary
                                    : tokens.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
