import 'dart:async';

import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../application/communication_sessions.dart';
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
  });

  final OpenCommunicationSession session;
  final ConnectionSnapshot connection;
  final VoidCallback? onToggleConnection;
  final ValueChanged<SessionViewMode>? onModeChanged;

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
    final nextRx = rxDelta * 2.0;
    final nextTx = txDelta * 2.0;
    if (nextRx != _rxRateBps || nextTx != _txRateBps) {
      setState(() {
        _rxRateBps = nextRx;
        _txRateBps = nextTx;
      });
    }
  }

  static String _formatRate(double bps) {
    if (bps <= 0) return '';
    if (bps >= 1024 * 1024) {
      return ' (${(bps / (1024 * 1024)).toStringAsFixed(1)} MB/s)';
    }
    if (bps >= 1024) {
      return ' (${(bps / 1024).toStringAsFixed(1)} KB/s)';
    }
    return ' (${bps.round()} B/s)';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final toolbarBg = tokens.bgPanel;
    final toolbarFg = tokens.textSecondary;
    final connection = widget.connection;
    final connected = connection.connected;
    final linkTooltip = switch (connection.phase) {
      ConnectionPhase.open => '已连接 · 点击断开',
      ConnectionPhase.reconnecting =>
        '已断开（${connection.detail ?? '正在重新连接'}）· 点击停止',
      ConnectionPhase.opening => '正在连接 · 点击取消',
      ConnectionPhase.listening => '正在监听 · 点击停止',
      _ => '未连接 · 点击连接',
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
              ],
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FluentTooltip(
                      message:
                          '接收 ${session.receivedPackets} 次 · 发送 ${session.sentPackets} 次',
                      child: Text(
                        'RX ${session.receivedBytes} B${_formatRate(_rxRateBps)} · '
                        'TX ${session.sentBytes} B${_formatRate(_txRateBps)}',
                        key: ValueKey('session-statistics-${session.id}'),
                        overflow: TextOverflow.ellipsis,
                        style: fluentMono(
                          size: FluentFontSizes.bodySm,
                          color: tokens.textSecondary,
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
