import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';
import 'package:clovecom_core/features/communication/application/communication_configuration_store.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../../../shared/workbench/page_module_id.dart';
import '../../../shared/workbench/status_bar_service.dart';
import '../../protocol_editor/protocol_editor.dart' show ProtocolLibrary;
import '../application/communication_sessions.dart';
import '../application/quick_command_catalog.dart';
import '../application/quick_command_runner.dart';
import '../application/rtt_blur_release_coordinator.dart';
import '../application/session_history_search.dart';
import 'communication_session_data_view.dart';
import 'communication_session_workspace.dart';
import 'session/session_pane_metrics.dart';
import 'session/session_pane_scope.dart';
import 'session/session_pane_shell.dart';
import 'session/session_protocol_log_overlay.dart';
import 'session/session_send_bar.dart';
import 'session/session_traffic_chart_overlay.dart';
import 'terminal/terminal_session_controller.dart';
import 'terminal/terminal_session_view.dart';

class SerialPortView extends StatefulWidget {
  const SerialPortView({super.key, this.runtime});

  final CommunicationRuntime? runtime;

  @override
  State<SerialPortView> createState() => _SerialPortViewState();
}

class _SerialPortViewState extends State<SerialPortView> with WindowListener {
  late final CommunicationRuntime _runtime;
  late final bool _ownsRuntime;
  late final CommunicationSessions _sessions;
  late final QuickCommandCatalog _quickCommands;
  late final bool _ownsQuickCommands;
  late final QuickCommandRunner _quickCommandRunner;
  late final _rttBlurRelease = RttBlurReleaseCoordinator(
    readWindowFocus: windowManager.isFocused,
    onError: (restoring, error) {
      if (!mounted) return;
      final l10n = context.l10n;
      showFluentToast(
        restoring ? l10n.rttResumeFailed('$error') : l10n.rttReleaseFailed('$error'),
        kind: FluentToastKind.error,
      );
    },
  );
  StreamSubscription<CommunicationNotice>? _noticesSub;
  bool _windowListenerAttached = false;

  static bool get _isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  @override
  void initState() {
    super.initState();
    final external = widget.runtime ?? context.read<CommunicationRuntime?>();
    _ownsRuntime = external == null;
    final runtime = _runtime = external ?? CommunicationRuntime();
    final protocolLibrary = context.read<ProtocolLibrary?>();
    _sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
      protocolLibrary: protocolLibrary,
      store: runtime.configurationStore == null
          ? null
          : FileCommunicationConfigurationStore(
              filename: 'interface_communication_sessions.json',
            ),
    );
    final externalCatalog = context.read<QuickCommandCatalog?>();
    _ownsQuickCommands = externalCatalog == null;
    _quickCommands =
        externalCatalog ?? QuickCommandCatalog(protocolLibrary: protocolLibrary);
    _quickCommands.setNoticeSink(_sessions.emitNotice);
    _quickCommandRunner = QuickCommandRunner(
      catalog: _quickCommands,
      sessions: _sessions,
      terminalInputWriter: (session, bytes) =>
          TerminalSessionController.of(session).sendInput(bytes),
    );
    _sessions.addListener(_updateStatus);
    _noticesSub = _sessions.notices.listen(_showNotice);
    if (_isDesktop) {
      try {
        windowManager.addListener(this);
        _windowListenerAttached = true;
      } catch (_) {}
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateStatus();
    });
  }

  void _showNotice(CommunicationNotice notice) {
    if (!mounted) return;
    final kind = switch (notice.kind) {
      CommunicationNoticeKind.success => FluentToastKind.success,
      CommunicationNoticeKind.warning => FluentToastKind.warning,
      CommunicationNoticeKind.error => FluentToastKind.error,
    };
    showFluentToast(notice.message, kind: kind);
  }

  void _updateStatus() {
    if (!mounted) return;
    final connected = _sessions.connections.values
        .where((connection) => connection.connected)
        .length;
    final open = _sessions.layout.groups.fold<int>(
      0,
      (count, group) => count + group.tabs.length,
    );
    context.read<StatusBarService?>()?.update(
      PageModuleId.communication,
      StatusBarInfo(
        text: context.l10n.commStatusSummary(open, connected),
        icon: connected > 0
            ? FluentAppIcons.checkCircleFilled
            : FluentAppIcons.circleOutlined,
        color: connected > 0 && mounted
            ? context.fluentTokens.statusSuccess
            : null,
      ),
    );
  }

  @override
  void onWindowBlur() {
    unawaited(_rttBlurRelease.onWindowBlur(_runtime));
  }

  @override
  void onWindowFocus() {
    unawaited(_rttBlurRelease.onWindowFocus(_runtime));
  }

  @override
  void dispose() {
    if (_windowListenerAttached) {
      try {
        windowManager.removeListener(this);
      } catch (_) {}
      _windowListenerAttached = false;
    }
    _rttBlurRelease.dispose();
    unawaited(_noticesSub?.cancel());
    _noticesSub = null;
    _quickCommandRunner.dispose();
    _quickCommands.setNoticeSink(null);
    if (_ownsQuickCommands) _quickCommands.dispose();
    _sessions.removeListener(_updateStatus);
    _sessions.dispose();
    if (_ownsRuntime) unawaited(_runtime.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListenableBuilder(
          listenable: _sessions,
          builder: (context, _) => _sessions.outputError == null
              ? const SizedBox.shrink()
              : Text(
                  _sessions.outputError!,
                  style: fluentText(
                    size: FluentFontSizes.bodyMd,
                    color: tokens.statusError,
                  ),
                ),
        ),
        Expanded(
          child: CommunicationSessionWorkspace(
            sessions: _sessions,
            quickCommands: _quickCommands,
            quickCommandRunner: _quickCommandRunner,
            content: (context, session, connection) => _InterfaceSessionPane(
              key: ObjectKey(session),
              session: session,
              connection: connection,
              saveDisplay: _sessions.saveDisplay,
            ),
          ),
        ),
      ],
    );
  }
}

class _InterfaceSessionPane extends StatefulWidget {
  const _InterfaceSessionPane({
    super.key,
    required this.session,
    required this.connection,
    required this.saveDisplay,
  });

  final OpenCommunicationSession session;
  final ConnectionSnapshot connection;
  final VoidCallback saveDisplay;

  @override
  State<_InterfaceSessionPane> createState() => _InterfaceSessionPaneState();
}

class _InterfaceSessionPaneState extends State<_InterfaceSessionPane> {
  final _sendBar = GlobalKey<SessionSendBarState>();
  final ValueNotifier<double?> _sendBarDragHeight = ValueNotifier(null);
  bool _protocolLogOpen = false;
  bool _trafficChartOpen = false;
  OpenCommunicationSession get session => widget.session;
  ConnectionSnapshot get connection => widget.connection;

  @override
  void didUpdateWidget(covariant _InterfaceSessionPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session.id != widget.session.id) {
      _sendBarDragHeight.value = null;
      _trafficChartOpen = false;
    }
  }

  @override
  void dispose() {
    _sendBarDragHeight.dispose();
    super.dispose();
  }

  Future<void> _jumpToTimestamp(
    SessionPaneCommandBus commands,
    DateTime timestamp,
  ) async {
    final target = await findSessionSequenceAtTimestamp(
      session,
      timestamp,
      hideReceive: session.display.hideReceive,
    );
    if (!mounted) return;
    if (target == null) {
      showFluentToast(
      context.l10n.commNoRecordsToLocate,
      kind: FluentToastKind.warning,
    );
      return;
    }
    final wasTerminal = session.display.mode == SessionViewMode.terminal;
    setState(() => _protocolLogOpen = false);
    if (wasTerminal) {
      commands.requestMode(SessionViewMode.debug);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) commands.triggerSeekToSequence(target);
      });
    } else {
      commands.triggerSeekToSequence(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SessionPaneShell(
      session: session,
      connection: connection,
      saveDisplay: widget.saveDisplay,
      trafficChartOpen: _trafficChartOpen,
      onToggleTrafficChart: () =>
          setState(() => _trafficChartOpen = !_trafficChartOpen),
      onSend: () {
        final sendBar = _sendBar.currentState;
        if (sendBar != null && sendBar.widget.visible) {
          unawaited(sendBar.sendNow());
        }
      },
      bodyBuilder: (context, commands, onZoomDelta, onSwitchToDebug) {
        final isTerminal = session.display.mode == SessionViewMode.terminal;
        return LayoutBuilder(
          builder: (context, constraints) {
            final collapsed = isTerminal
                ? session.display.terminalSendBarCollapsed
                : session.display.sendBarCollapsed;
            final metrics = SessionPaneMetrics.resolve(
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              focusMode: SessionPaneScope.isFocusMode(context),
              sendMode: session.display.sendMode,
              sendBarCollapsed: collapsed,
              preferredSendHeight: session.display.sendBarHeight,
            );
            final hideSend = !metrics.showSendBar;
            final isFileTransfer =
                session.display.sendMode == SessionSendMode.fileTransfer;
            final showProtocolLog =
                _protocolLogOpen && !hideSend && !collapsed && isFileTransfer;
            final minSendHeight = metrics.minSendHeight;
            final maxSendHeight = metrics.maxSendHeight;
            final sendHeight = metrics.sendBarHeight;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      isTerminal
                          ? TerminalSessionView(
                              session: session,
                              connection: connection,
                              saveDisplay: widget.saveDisplay,
                              commands: commands,
                              onZoomDelta: onZoomDelta,
                              onSwitchToDebug: onSwitchToDebug,
                            )
                          : CommunicationSessionDataView(
                              session: session,
                              saveDisplay: widget.saveDisplay,
                              commands: commands,
                              onZoomDelta: onZoomDelta,
                            ),
                      if (showProtocolLog)
                        Positioned.fill(
                          child: SessionProtocolLogOverlay(
                            session: session,
                            onClose: () =>
                                setState(() => _protocolLogOpen = false),
                            onJumpToTimestamp: (timestamp) => unawaited(
                              _jumpToTimestamp(commands, timestamp),
                            ),
                          ),
                        ),
                      if (_trafficChartOpen)
                        Positioned.fill(
                          child: SessionTrafficChartOverlay(
                            session: session,
                            sessionLabel: connection.name,
                            onClose: () =>
                                setState(() => _trafficChartOpen = false),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!hideSend && !collapsed)
                  ResizableDivider(
                    key: ValueKey('session-send-resize-${session.id}'),
                    axis: Axis.vertical,
                    label: context.l10n.commResizeSendBarSemantics,
                    thickness: 4,
                    onResize: (delta) {
                      final base = _sendBarDragHeight.value ?? sendHeight;
                      _sendBarDragHeight.value = (base - delta)
                          .clamp(minSendHeight, maxSendHeight)
                          .toDouble();
                    },
                    onResizeEnd: () {
                      final committed = _sendBarDragHeight.value;
                      _sendBarDragHeight.value = null;
                      if (committed != null &&
                          committed != session.display.sendBarHeight) {
                        session.display.sendBarHeight = committed;
                        widget.saveDisplay();
                      }
                    },
                    onResizeCancel: () {
                      _sendBarDragHeight.value = null;
                    },
                    onReset: () {
                      _sendBarDragHeight.value = null;
                      final resetHeight =
                          SessionPaneMetrics.defaultSendBarHeight(
                            session.display.sendMode,
                          ).clamp(minSendHeight, maxSendHeight).toDouble();
                      session.display.sendBarHeight = resetHeight;
                      widget.saveDisplay();
                      setState(() {});
                    },
                  ),
                Offstage(
                  key: const ValueKey('session-send-panel'),
                  offstage: hideSend,
                  child: ExcludeFocus(
                    excluding: hideSend,
                    child: FocusTraversalGroup(
                      child: ValueListenableBuilder<double?>(
                        valueListenable: _sendBarDragHeight,
                        child: SessionSendBar(
                          key: _sendBar,
                          session: session,
                          connection: connection,
                          saveDisplay: () {
                            if (mounted) setState(() {});
                            widget.saveDisplay();
                          },
                          compact: metrics.compactSendBar,
                          visible: !hideSend,
                          collapsed: collapsed,
                          protocolLogOpen: showProtocolLog,
                          onToggleProtocolLog: () => setState(
                            () => _protocolLogOpen = !_protocolLogOpen,
                          ),
                          onToggleCollapse: () {
                            setState(() {
                              if (isTerminal) {
                                session.display.terminalSendBarCollapsed =
                                    !session.display.terminalSendBarCollapsed;
                              } else {
                                session.display.sendBarCollapsed =
                                    !session.display.sendBarCollapsed;
                              }
                            });
                            widget.saveDisplay();
                          },
                        ),
                        builder: (context, dragHeight, child) => SizedBox(
                          height: collapsed
                              ? SessionPaneMetrics.collapsedSendBarHeight
                              : (dragHeight ?? sendHeight).clamp(
                                  minSendHeight,
                                  maxSendHeight,
                                ),
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
