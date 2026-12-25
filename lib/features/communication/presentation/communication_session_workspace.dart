import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/domain/interface_params.dart';

import '../../../shared/fluent/fluent.dart';
import '../application/communication_sessions.dart';
import '../application/quick_command_catalog.dart';
import '../application/quick_command_runner.dart';
import '../application/session_layout.dart';
import 'session/session_focus_mode.dart';
import 'session/session_shortcuts.dart';
import 'session_tag_picker.dart';
import 'workspace_right_sidebar.dart';

const Color _kTransparent = Color(0x00000000);

typedef SessionContentBuilder = Widget Function(
  BuildContext context,
  OpenCommunicationSession session,
  ConnectionSnapshot connection,
  List<FluentMenuEntry<void>> layoutMenu,
);

/// 通用会话分组布局。业务页提供每个会话中的具体操作区。
class CommunicationSessionWorkspace extends StatefulWidget {
  const CommunicationSessionWorkspace({
    super.key,
    required this.sessions,
    this.quickCommands,
    this.quickCommandRunner,
    required this.content,
  });

  final CommunicationSessions sessions;
  final QuickCommandCatalog? quickCommands;
  final QuickCommandRunner? quickCommandRunner;
  final SessionContentBuilder content;

  @override
  State<CommunicationSessionWorkspace> createState() =>
      _CommunicationSessionWorkspaceState();
}

const _kMinPaneWidth = 360.0;
const _kMinPaneHeight = 180.0;

class _CommunicationSessionWorkspaceState
    extends State<CommunicationSessionWorkspace> {
  bool _focusMode = false;
  final _sidebarDragWidth = ValueNotifier<double?>(null);
  final _selectedSessionId = ValueNotifier<String?>(null);

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_handleShortcut);
  }

  @override
  void didUpdateWidget(covariant CommunicationSessionWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.sessions, sessions)) return;
    _sidebarDragWidth.value = null;
    _selectedSessionId.value = null;
    _focusMode = false;
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_handleShortcut);
    _sidebarDragWidth.dispose();
    _selectedSessionId.dispose();
    super.dispose();
  }

  CommunicationSessions get sessions => widget.sessions;

  KeyEventResult _handleShortcut(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final toggleFocus = SessionShortcuts.focusMode.accepts(event, keyboard);
    final next = SessionShortcuts.next.accepts(event, keyboard);
    final previous = SessionShortcuts.previous.accepts(event, keyboard);
    if (!(toggleFocus || next || previous) ||
        !sessions.initialized ||
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.of(context)?.isCurrent == false) {
      return KeyEventResult.ignored;
    }
    if (toggleFocus) {
      _toggleFocusMode();
    } else {
      _cycleSession(next ? 1 : -1);
    }
    return KeyEventResult.handled;
  }

  void _cycleSession(int step) {
    final focusedGroup = FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<_GroupView>()
        ?.group;
    final groups = sessions.layout.groups;
    final activeId = sessions.activeSession?.id;
    final group = groups.contains(focusedGroup)
        ? focusedGroup!
        : groups.firstWhere(
            (group) => group.tabs.contains(activeId),
            orElse: () => groups.first,
          );
    if (group.tabs.length < 2) return;
    final index = group.tabs.indexWhere((id) => id == group.active);
    final target = index < 0 ? 0 : (index + step) % group.tabs.length;
    sessions.activate(group, group.tabs[target]);
  }

  void _toggleFocusMode() => setState(() => _focusMode = !_focusMode);

  void _toggleSidebar() {
    sessions.saveSidebarLayout(
      expanded: !sessions.workspaceLayout.sidebarExpanded,
    );
  }

  void _saveSidebarWidth() {
    if (_sidebarDragWidth.value case final width?) {
      sessions.saveSidebarLayout(width: width);
      _sidebarDragWidth.value = null;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: sessions,
    builder: (context, _) => sessions.initialized
        ? LayoutBuilder(builder: _buildWorkspace)
        : const Center(child: FluentProgressRing()),
  );

  Widget _buildWorkspace(BuildContext context, BoxConstraints constraints) {
    const minWidth = SessionWorkspaceLayout.minSidebarWidth;
    const maxWidth = SessionWorkspaceLayout.maxSidebarWidth;
    final docked = !_focusMode && sessions.workspaceLayout.sidebarExpanded;
    final tokens = context.fluentTokens;
    final widthLimit = math
        .min(
          constraints.maxWidth * 0.38,
          constraints.maxWidth - _kMinPaneWidth - 6,
        )
        .clamp(minWidth, maxWidth);
    final sidebar = RepaintBoundary(
      child: FocusTraversalGroup(
        child: WorkspaceRightSidebar(
          sessions: sessions,
          quickCommands: widget.quickCommands,
          quickCommandRunner: widget.quickCommandRunner,
          onCollapse: _toggleSidebar,
          selectedSessionIdListenable: _selectedSessionId,
          onSelectSession: (id) => _selectedSessionId.value = id,
        ),
      ),
    );

    return ValueListenableBuilder<double?>(
      valueListenable: _sidebarDragWidth,
      child: RepaintBoundary(
        child: SessionFocusMode(
          enabled: _focusMode,
          child: _buildNode(sessions.layout),
        ),
      ),
      builder: (context, dragWidth, data) {
        final width = (dragWidth ?? sessions.workspaceLayout.sidebarWidth)
            .clamp(minWidth, widthLimit);
        return Stack(
          fit: StackFit.expand,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: data!),
                if (docked) ...[
                  ResizableDivider(
                    key: const ValueKey('session-list-resize'),
                    axis: Axis.horizontal,
                    label: '调整会话栏宽度，双击复位',
                    onResize: (delta) {
                      final current = _sidebarDragWidth.value ?? width;
                      _sidebarDragWidth.value = (current - delta).clamp(
                        minWidth,
                        widthLimit,
                      );
                    },
                    onResizeEnd: _saveSidebarWidth,
                    onReset: () => sessions.saveSidebarLayout(
                      width: SessionWorkspaceLayout.defaultSidebarWidth,
                    ),
                  ),
                  SizedBox(width: width),
                ] else if (!_focusMode)
                  DecoratedBox(
                    key: const ValueKey('session-workspace-collapsed-sidebar'),
                    decoration: BoxDecoration(
                      color: tokens.bgSidebar,
                      border: Border(
                        left: BorderSide(color: tokens.borderSubtle),
                      ),
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: FluentButton.icon(
                        key: const ValueKey('session-workspace-sidebar'),
                        icon: FluentAppIcons.sidebarRight,
                        tooltip: '展开会话列表',
                        onPressed: _toggleSidebar,
                      ),
                    ),
                  ),
              ],
            ),
            Positioned(
              key: const ValueKey('session-workspace-sidebar-slot'),
              width: width,
              top: 0,
              right: 0,
              bottom: 0,
              child: Offstage(
                offstage: !docked,
                child: ExcludeFocus(
                  excluding: !docked,
                  child: TickerMode(enabled: docked, child: sidebar),
                ),
              ),
            ),
            if (_focusMode && sessions.activeSession == null)
              Positioned(
                top: 4,
                right: 4,
                child: FluentButton.icon(
                  icon: FluentAppIcons.minimizePane,
                  tooltip: '退出专注模式 (F11)',
                  onPressed: _toggleFocusMode,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildNode(SessionLayout node) => switch (node) {
    final SessionGroup group => FocusTraversalGroup(
      key: ObjectKey(group),
      child: _GroupView(
        group: group,
        sessions: sessions,
        content: widget.content,
        focusMode: _focusMode,
        onToggleFocusMode: _toggleFocusMode,
      ),
    ),
    final SessionSplit split => _SessionSplitPane(
      key: ObjectKey(split),
      split: split,
      sessions: sessions,
      first: _buildNode(split.first),
      second: _buildNode(split.second),
    ),
  };
}

/// 局部持有分屏分隔条拖动预览比例，避免拖动期间每帧触发全局 `sessions.notifyListeners()` 与持久化定时器重置。
class _SessionSplitPane extends StatefulWidget {
  const _SessionSplitPane({
    super.key,
    required this.split,
    required this.sessions,
    required this.first,
    required this.second,
  });

  final SessionSplit split;
  final CommunicationSessions sessions;
  final Widget first;
  final Widget second;

  @override
  State<_SessionSplitPane> createState() => _SessionSplitPaneState();
}

class _SessionSplitPaneState extends State<_SessionSplitPane> {
  final ValueNotifier<double?> _dragRatio = ValueNotifier<double?>(null);

  @override
  void dispose() {
    _dragRatio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final split = widget.split;
    final horizontal = split.horizontal;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = horizontal ? constraints.maxWidth : constraints.maxHeight;
        final handle = size < 12 ? 0.0 : 6.0;
        final extent = size - handle;
        final minPaneExtent = horizontal ? _kMinPaneWidth : _kMinPaneHeight;
        final minFraction = extent > 0
            ? (minPaneExtent / extent).clamp(0.1, 0.5).toDouble()
            : 0.5;
        return ValueListenableBuilder<double?>(
          valueListenable: _dragRatio,
          builder: (context, dragRatio, _) {
            final ratio = (dragRatio ?? split.ratio)
                .clamp(minFraction, 1 - minFraction)
                .toDouble();
            return Flex(
              direction: horizontal ? Axis.horizontal : Axis.vertical,
              children: [
                SizedBox(
                  width: horizontal ? extent * ratio : constraints.maxWidth,
                  height: horizontal ? constraints.maxHeight : extent * ratio,
                  child: widget.first,
                ),
                if (handle > 0)
                  ResizableDivider(
                    key: const ValueKey('session-group-resize'),
                    axis: horizontal ? Axis.horizontal : Axis.vertical,
                    label: '调整会话组比例，双击复位',
                    thickness: handle,
                    onResize: (delta) {
                      if (extent <= 0) return;
                      final base = _dragRatio.value ?? split.ratio;
                      _dragRatio.value = (base.clamp(
                                minFraction,
                                1 - minFraction,
                              ) +
                              delta / extent)
                          .clamp(minFraction, 1 - minFraction)
                          .toDouble();
                    },
                    onResizeEnd: () {
                      final committed = _dragRatio.value;
                      _dragRatio.value = null;
                      if (committed != null) {
                        widget.sessions.resize(split, committed);
                      }
                    },
                    onReset: () {
                      _dragRatio.value = null;
                      widget.sessions.resize(split, 0.5);
                    },
                  ),
                Expanded(child: widget.second),
              ],
            );
          },
        );
      },
    );
  }
}

class _GroupView extends StatelessWidget {
  const _GroupView({
    required this.group,
    required this.sessions,
    required this.content,
    required this.focusMode,
    required this.onToggleFocusMode,
  });

  final SessionGroup group;
  final CommunicationSessions sessions;
  final SessionContentBuilder content;
  final bool focusMode;
  final VoidCallback onToggleFocusMode;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final active = group.active;
    final session = active == null ? null : sessions[active];
    final connection = sessions.connections[active];
    final isMultiSplit = sessions.layout.groups.length > 1;
    final isFocusedPane =
        isMultiSplit && active != null && sessions.activeSession?.id == active;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: isFocusedPane ? tokens.accentPrimary : tokens.borderSubtle,
            width: isFocusedPane ? 2 : 1,
          ),
          left: BorderSide(
            color: isFocusedPane ? tokens.accentBorder : tokens.borderSubtle,
          ),
          right: BorderSide(
            color: isFocusedPane ? tokens.accentBorder : tokens.borderSubtle,
          ),
          bottom: BorderSide(
            color: isFocusedPane ? tokens.accentBorder : tokens.borderSubtle,
          ),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Offstage(
              offstage: focusMode || constraints.maxHeight < 32,
              child: ExcludeFocus(
                excluding: focusMode || constraints.maxHeight < 32,
                child: RepaintBoundary(
                  child: DragTarget<String>(
                    onAcceptWithDetails: (details) =>
                        sessions.move(details.data, group, SessionDrop.tabs),
                    builder: (context, candidates, _) => DecoratedBox(
                      decoration: BoxDecoration(
                        color: candidates.isEmpty
                            ? tokens.bgSidebar
                            : tokens.accentSubtle,
                        border: Border(
                          bottom: BorderSide(color: tokens.borderSubtle),
                        ),
                      ),
                      child: SizedBox(
                        height: 34,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final id in group.tabs) _tab(context, id),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Builder(
                builder: (dropContext) => DragTarget<String>(
                  onAcceptWithDetails: (details) {
                    final box = dropContext.findRenderObject()! as RenderBox;
                    final point = box.globalToLocal(details.offset);
                    final x = point.dx / box.size.width;
                    final y = point.dy / box.size.height;
                    final edges = {
                      SessionDrop.left: x,
                      SessionDrop.top: y,
                      SessionDrop.right: 1 - x,
                      SessionDrop.bottom: 1 - y,
                    };
                    final edge = edges.entries.reduce(
                      (a, b) => a.value < b.value ? a : b,
                    );
                    sessions.move(
                      details.data,
                      group,
                      edge.value < 0.28 ? edge.key : SessionDrop.tabs,
                    );
                  },
                  builder: (context, candidates, _) => Stack(
                    fit: StackFit.expand,
                    children: [
                      if (session != null && connection != null)
                        KeyedSubtree(
                          key: PageStorageKey('session-${session.id}'),
                          child: content(context, session, connection, [
                            FluentMenuItem<void>(
                              label: focusMode ? '退出专注模式 (F11)' : '专注模式 (F11)',
                              onTap: onToggleFocusMode,
                            ),
                            FluentMenuItem<void>(
                              label: '向右拆分',
                              enabled: group.tabs.length > 1,
                              onTap: group.tabs.length > 1
                                  ? () => sessions.move(
                                      session.id,
                                      group,
                                      SessionDrop.right,
                                    )
                                  : null,
                            ),
                            FluentMenuItem<void>(
                              label: '向下拆分',
                              enabled: group.tabs.length > 1,
                              onTap: group.tabs.length > 1
                                  ? () => sessions.move(
                                      session.id,
                                      group,
                                      SessionDrop.bottom,
                                    )
                                  : null,
                            ),
                            FluentMenuItem<void>(
                              label: '合并会话组',
                              enabled: sessions.layout.neighbor(group) != null,
                              onTap: sessions.layout.neighbor(group) != null
                                  ? () => sessions.merge(group)
                                  : null,
                            ),
                          ]),
                        )
                      else
                        const FluentEmptyState(
                          icon: FluentAppIcons.cable,
                          title: '未打开通信会话',
                          description: '双击右侧会话列表中的会话以打开',
                        ),
                      if (candidates.isNotEmpty)
                        IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: tokens.accentPrimary,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _close(BuildContext context, String id) async {
    try {
      await sessions.close(id);
    } catch (error) {
      if (context.mounted) {
        showFluentToast(error.toString(), kind: FluentToastKind.error);
      }
    }
  }

  static String _connectionSummary(ConnectionSnapshot connection) {
    final def = connection.definition;
    if (def.isSerial && def.serial != null) {
      final s = def.serial!;
      final parity = switch (s.parity) {
        1 => 'O',
        2 => 'E',
        3 => 'M',
        4 => 'S',
        _ => 'N',
      };
      final port = s.serialPort.trim().toUpperCase();
      return '${port.isEmpty ? connection.name : port} · ${s.baudRate} ${s.dataBits}$parity${s.stopBits}';
    }
    return switch (def.protocol) {
      InterfaceProtocol.tcpClient =>
        'TCP · ${def.tcpClient.remoteHost}:${def.tcpClient.remotePort}',
      InterfaceProtocol.tcpServer => 'TCP Server · :${def.tcpServer.localPort}',
      InterfaceProtocol.udp =>
        def.udp.mode == UdpMode.broadcast
            ? 'UDP 广播 · ${def.udp.broadcastHost}:${def.udp.broadcastPort}'
            : 'UDP · ${def.udp.unicastHost}:${def.udp.unicastPort}',
      _ => connection.name,
    };
  }

  Widget _tab(BuildContext context, String id) {
    final theme = FluentTheme.of(context);
    final tokens = theme.tokens;
    final connection = sessions.connections[id];
    final title = connection?.name ?? id;
    final active = group.active == id;

    final labelColor = Color(sessions.tagColor(id));
    final status = switch (connection?.phase) {
      ConnectionPhase.open => '已连接',
      ConnectionPhase.opening => '正在连接',
      ConnectionPhase.reconnecting => '正在重新连接',
      ConnectionPhase.listening => '等待 TCP 客户端连接',
      ConnectionPhase.closing when connection!.disconnecting => '正在断开',
      ConnectionPhase.closing => '断开失败',
      ConnectionPhase.failed => '连接失败',
      ConnectionPhase.closed when !connection!.operationsSettled => '正在释放连接资源',
      _ => '未连接',
    };
    final detail = connection?.detail ?? connection?.availabilityDetail;
    final statusLine = detail == null ? status : '$status · $detail';
    final tooltipMessage = connection == null
        ? statusLine
        : '${_connectionSummary(connection)}\n$statusLine';
    return Draggable<String>(
      data: id,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: FluentTheme(
        data: theme,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.accentSubtle,
            borderRadius: FluentRadius.controlBorder,
            border: Border.all(color: tokens.accentBorder),
            boxShadow: [
              BoxShadow(
                color: tokens.shadowColor,
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              title,
              style: fluentText(
                size: FluentFontSizes.bodyMd,
                weight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
          ),
        ),
      ),
      child: _SessionTabStripItem(
        stripeKey: ValueKey('session-tab-stripe-$id'),
        active: active,
        labelColor: labelColor,
        onTap: () => sessions.activate(group, id),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 8),
            Icon(
              sessionTagIconData(sessions.tagIcon(id)),
              key: ValueKey('session-tab-label-$id'),
              color: labelColor,
              size: sessions.tagIcon(id) == 'square' ? 9 : 13,
            ),
            const SizedBox(width: 5),
            FluentTooltip(
              message: tooltipMessage,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 146),
                child: Text(
                  title,
                  key: ValueKey('session-tab-$id'),
                  overflow: TextOverflow.ellipsis,
                  style: fluentText(
                    size: FluentFontSizes.bodyMd,
                    weight: active ? FontWeight.w600 : FontWeight.w400,
                    color: connection?.connected == true
                        ? tokens.textPrimary
                        : tokens.statusError,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            FluentButton.icon(
              key: ValueKey('session-close-$id'),
              icon: FluentAppIcons.close,
              tooltip: '关闭 $title',
              size: FluentButtonSize.sm,
              onPressed: () => _close(context, id),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionTabStripItem extends StatefulWidget {
  const _SessionTabStripItem({
    required this.stripeKey,
    required this.active,
    required this.labelColor,
    required this.onTap,
    required this.child,
  });

  final Key stripeKey;
  final bool active;
  final Color labelColor;
  final VoidCallback onTap;
  final Widget child;

  @override
  State<_SessionTabStripItem> createState() => _SessionTabStripItemState();
}

class _SessionTabStripItemState extends State<_SessionTabStripItem> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final bg = widget.active
        ? tokens.bgPanel
        : _pressed
        ? tokens.bgActive
        : _hovered
        ? tokens.bgHover
        : _kTransparent;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: DecoratedBox(
          key: widget.stripeKey,
          decoration: BoxDecoration(
            color: bg,
            border: Border(
              top: BorderSide(color: widget.labelColor, width: 2),
              right: BorderSide(color: tokens.borderSubtle),
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
