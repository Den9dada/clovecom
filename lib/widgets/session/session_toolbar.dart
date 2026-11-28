import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../src/application/communication_runtime.dart';
import '../../src/application/communication_sessions.dart';
import '../../ui/desktop_theme.dart';
import '../../ui/theme/terminal_color_schemes.dart';
import 'session_mode_switcher.dart';

/// 通信会话顶部 32px 精简共享工具栏（双模式共用）。
///
/// 左侧固定连接/断开与 `调试 | 终端` 模式切换，右侧固定 `RX / TX` 字节与实时速率。
class SessionToolbar extends StatefulWidget {
  const SessionToolbar({
    super.key,
    required this.session,
    required this.connection,
    required this.onToggleConnection,
    required this.onModeChanged,
  });

  final OpenCommunicationSession session;
  final ConnectionSnapshot connection;
  final VoidCallback? onToggleConnection;
  final ValueChanged<SessionViewMode> onModeChanged;

  @override
  State<SessionToolbar> createState() => _SessionToolbarState();
}

class _SessionToolbarState extends State<SessionToolbar> {
  static const _statsThrottleInterval = Duration(milliseconds: 100);

  Timer? _rateTimer;
  Timer? _statsThrottleTimer;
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
    _rateTimer = Timer.periodic(const Duration(milliseconds: 500), _sampleRate);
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
    if (!mounted) return;
    // 模式切换立即响应，高频字节统计按 100ms 前后沿节流合并，避免每包重绘工具栏
    if (session.display.mode != _lastMode) {
      _lastMode = session.display.mode;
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final scheme =
        theme.extension<TerminalThemeExtension>()?.scheme ??
        defaultTerminalColorScheme;
    final toolbarBg = scheme.toolbarBackground ?? colors.surfaceContainerLow;
    final toolbarFg = scheme.toolbarForeground ?? colors.onSurfaceVariant;
    final connection = widget.connection;

    return SizedBox(
      key: ValueKey('session-toolbar-${session.id}'),
      height: 32,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: toolbarBg,
          border: Border(
            bottom: BorderSide(color: toolbarFg.withValues(alpha: 0.14)),
          ),
        ),
        child: IconTheme(
          data: IconThemeData(color: toolbarFg, size: 16),
          child: Row(
            children: [
              IconButton(
                key: ValueKey('session-link-${session.id}'),
                tooltip: connection.completelyClosed ? '连接' : '断开',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                onPressed: widget.onToggleConnection,
                icon: Icon(
                  connection.completelyClosed ? Icons.link : Icons.link_off,
                  size: 16,
                ),
              ),
              SessionModeSwitcher(
                sessionId: session.id,
                mode: session.display.mode,
                onChanged: widget.onModeChanged,
                foreground: toolbarFg,
                accent: colors.primary,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 6, right: 8),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Tooltip(
                      message:
                          '接收 ${session.receivedPackets} 次 · 发送 ${session.sentPackets} 次',
                      child: Text(
                        'RX ${session.receivedBytes} B${_formatRate(_rxRateBps)} · '
                        'TX ${session.sentBytes} B${_formatRate(_txRateBps)}',
                        key: ValueKey('session-statistics-${session.id}'),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: toolbarFg),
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
