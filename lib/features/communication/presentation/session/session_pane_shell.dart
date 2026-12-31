import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter/widgets.dart';

import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../application/communication_sessions.dart';
import 'session_pane_metrics.dart';
import 'session_pane_scope.dart';
import 'session_shortcuts.dart';
import 'session_toolbar.dart';

/// 共享会话壳层向当前激活模式视图广播的工作区命令通道。
class SessionPaneCommandBus extends ChangeNotifier {
  int _searchTrigger = 0;
  int _fontSizeTrigger = 0;
  int _clearTrigger = 0;
  int _seekSequenceTrigger = 0;
  int? _seekSequenceTarget;
  ValueChanged<SessionViewMode>? _onModeRequested;
  ValueChanged<double>? _onZoomRequested;

  int get searchTrigger => _searchTrigger;
  int get fontSizeTrigger => _fontSizeTrigger;
  int get clearTrigger => _clearTrigger;
  int get seekSequenceTrigger => _seekSequenceTrigger;
  int? get seekSequenceTarget => _seekSequenceTarget;

  void bindModeHandler(ValueChanged<SessionViewMode>? handler) {
    _onModeRequested = handler;
  }

  void bindZoomHandler(ValueChanged<double>? handler) {
    _onZoomRequested = handler;
  }

  void requestMode(SessionViewMode mode) {
    _onModeRequested?.call(mode);
  }

  void zoomBy(double delta) {
    _onZoomRequested?.call(delta);
  }

  void triggerToggleSearch() {
    _searchTrigger++;
    notifyListeners();
  }

  void notifyFontSizeChanged() {
    _fontSizeTrigger++;
    notifyListeners();
  }

  void triggerClearHistory() {
    _clearTrigger++;
    notifyListeners();
  }

  void triggerSeekToSequence(int sequence) {
    _seekSequenceTarget = sequence;
    _seekSequenceTrigger++;
    notifyListeners();
  }
}

/// 通信会话共享壳层：统一渲染 32px 精简工具栏、共享快捷键、
/// 协议任务状态条与历史/溢出异常 Toast 通知。
class SessionPaneShell extends StatefulWidget {
  const SessionPaneShell({
    super.key,
    required this.session,
    required this.connection,
    required this.saveDisplay,
    required this.bodyBuilder,
    this.onSend,
    this.trafficChartOpen = false,
    this.onToggleTrafficChart,
  });

  final OpenCommunicationSession session;
  final ConnectionSnapshot connection;
  final VoidCallback saveDisplay;
  final VoidCallback? onSend;
  final bool trafficChartOpen;
  final VoidCallback? onToggleTrafficChart;
  final Widget Function(
    BuildContext context,
    SessionPaneCommandBus commands,
    ValueChanged<double> onZoomDelta,
    VoidCallback onSwitchToDebug,
  )
  bodyBuilder;

  @override
  State<SessionPaneShell> createState() => _SessionPaneShellState();
}

class _SessionPaneShellState extends State<SessionPaneShell> {
  final _commands = SessionPaneCommandBus();
  String? _lastHistoryError;
  int _lastMissedPackets = 0;
  int _lastOverruns = 0;

  OpenCommunicationSession get session => widget.session;
  ConnectionSnapshot get connection => widget.connection;

  @override
  void initState() {
    super.initState();
    _commands.bindModeHandler(_setMode);
    _commands.bindZoomHandler(_zoomBy);
    _syncIssueBaseline();
    session.addListener(_checkSessionIssues);
  }

  @override
  void didUpdateWidget(covariant SessionPaneShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session == session) return;
    oldWidget.session.removeListener(_checkSessionIssues);
    _syncIssueBaseline();
    session.addListener(_checkSessionIssues);
  }

  @override
  void dispose() {
    session.removeListener(_checkSessionIssues);
    _commands.dispose();
    super.dispose();
  }

  void _syncIssueBaseline() {
    _lastHistoryError = session.history.error;
    _lastMissedPackets = session.missedInputPackets;
    _lastOverruns = session.serialReceiveOverruns;
  }

  void _checkSessionIssues() {
    if (!mounted) return;
    final l10n = context.l10n;
    final error = session.history.error;
    if (error != null && error != _lastHistoryError) {
      _lastHistoryError = error;
      showFluentToast(
        l10n.commHistoryWriteErrorToast(error),
        kind: FluentToastKind.error,
      );
    } else if (error == null) {
      _lastHistoryError = null;
    }

    final missed = session.missedInputPackets;
    if (missed > _lastMissedPackets) {
      _lastMissedPackets = missed;
      showFluentToast(
        l10n.commHistoryGapMissedToast(missed),
        kind: FluentToastKind.error,
      );
    }

    final overruns = session.serialReceiveOverruns;
    if (overruns > _lastOverruns) {
      _lastOverruns = overruns;
      showFluentToast(
        l10n.commHistoryGapOverrunToast(overruns),
        kind: FluentToastKind.error,
      );
    }
  }

  Future<void> _toggleConnection() async {
    try {
      if (connection.completelyClosed) {
        await session.runtime.openConnection(session.id);
      } else {
        await session.runtime.closeConnection(session.id);
      }
    } catch (error) {
      if (mounted) showFluentToast(error.toString(), kind: FluentToastKind.error);
    }
  }

  void _setMode(SessionViewMode mode) {
    if (session.display.mode == mode) return;
    session.display.mode = mode;
    widget.saveDisplay();
    setState(() {});
  }

  void _toggleMode() {
    _setMode(
      session.display.mode == SessionViewMode.debug
          ? SessionViewMode.terminal
          : SessionViewMode.debug,
    );
  }

  void _zoomBy(double delta) {
    final next = (session.display.fontSize + delta).clamp(8.0, 32.0);
    if (next == session.display.fontSize) return;
    session.display.fontSize = next;
    widget.saveDisplay();
    _commands.notifyFontSizeChanged();
    setState(() {});
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent &&
        HardwareKeyboard.instance.isControlPressed) {
      GestureBinding.instance.pointerSignalResolver.register(
        event,
        (_) => _zoomBy(event.scrollDelta.dy > 0 ? -1 : 1),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final focused = SessionPaneScope.isFocusMode(context);
    final canToggleLink =
        !(connection.disconnecting ||
            (connection.phase == ConnectionPhase.closed &&
                !connection.operationsSettled));

    return CallbackShortcuts(
      bindings: {
        SessionShortcuts.mode: _toggleMode,
        SessionShortcuts.search: _commands.triggerToggleSearch,
        SessionShortcuts.clear: _commands.triggerClearHistory,
        SessionShortcuts.connection: () {
          if (canToggleLink) unawaited(_toggleConnection());
        },
        if (widget.onSend case final send?
            when !focused && session.display.mode == SessionViewMode.debug)
          SessionShortcuts.send: send,
        for (final shortcut in SessionShortcuts.zoomIn)
          shortcut: () => _zoomBy(1),
        for (final shortcut in SessionShortcuts.zoomOut)
          shortcut: () => _zoomBy(-1),
        SessionShortcuts.resetZoom: () =>
            _zoomBy(13 - session.display.fontSize),
      },
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerSignal: _handlePointerSignal,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showToolbar = SessionPaneMetrics.shouldShowToolbar(
              maxHeight: constraints.maxHeight,
              focusMode: focused,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Offstage(
                  offstage: !showToolbar,
                  child: ExcludeFocus(
                    excluding: !showToolbar,
                    child: TickerMode(
                      enabled: showToolbar,
                      child: RepaintBoundary(
                        child: SessionToolbar(
                          session: session,
                          connection: connection,
                          onToggleConnection: canToggleLink
                              ? _toggleConnection
                              : null,
                          onModeChanged: _setMode,
                          trafficChartOpen: widget.trafficChartOpen,
                          onToggleTrafficChart: widget.onToggleTrafficChart,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  key: const ValueKey('session-pane-body'),
                  child: widget.bodyBuilder(
                    context,
                    _commands,
                    _zoomBy,
                    () => _setMode(SessionViewMode.debug),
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
