import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/application/communication_transport.dart'
    show InterfaceRegistry;

import '../../../shared/fluent/fluent.dart';
import '../../../shared/workbench/window_chrome_insets.dart';
import '../application/communication_sessions.dart';
import '../application/quick_command_catalog.dart';
import '../application/quick_command_runner.dart';
import '../application/session_layout.dart';
import 'communication_session_list.dart'
    show showSessionConfigureDialog, showSessionContextMenu;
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
    final chrome = WindowChromeInsets.of(context);
    final hasRightTopHeader = !_focusMode && chrome.trailingInset > 0;
    final hasFullRightDockHeader = docked && chrome.trailingInset > 0;
    final sidebarTopInset = hasRightTopHeader ? chrome.topBarHeight : 0.0;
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
          child: _buildNode(
            sessions.layout,
            isTopEdge: true,
            isLeftEdge: true,
            isRightEdge: !hasFullRightDockHeader,
          ),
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
                  Padding(
                    padding: EdgeInsets.only(top: sidebarTopInset),
                    child: ResizableDivider(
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
                    child: Padding(
                      padding: EdgeInsets.only(top: sidebarTopInset),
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
                  ),
              ],
            ),
            if (hasRightTopHeader)
              Positioned(
                top: 0,
                right: 0,
                width: docked ? width + 6 : 36,
                height: chrome.topBarHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.bgSidebar,
                    border: Border(
                      bottom: BorderSide(color: tokens.borderSubtle),
                    ),
                  ),
                  child: const WindowDragArea(),
                ),
              ),
            Positioned(
              key: const ValueKey('session-workspace-sidebar-slot'),
              width: width,
              top: sidebarTopInset,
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
                right: 4 + chrome.trailingInset,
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

  Widget _buildNode(
    SessionLayout node, {
    required bool isTopEdge,
    required bool isLeftEdge,
    required bool isRightEdge,
  }) => switch (node) {
    final SessionGroup group => FocusTraversalGroup(
      key: ObjectKey(group),
      child: _GroupView(
        group: group,
        sessions: sessions,
        content: widget.content,
        focusMode: _focusMode,
        onToggleFocusMode: _toggleFocusMode,
        isTopEdge: isTopEdge,
        isLeftEdge: isLeftEdge,
        isRightEdge: isRightEdge,
      ),
    ),
    final SessionSplit split => _SessionSplitPane(
      key: ObjectKey(split),
      split: split,
      sessions: sessions,
      first: _buildNode(
        split.first,
        isTopEdge: isTopEdge,
        isLeftEdge: isLeftEdge,
        isRightEdge: split.horizontal ? false : isRightEdge,
      ),
      second: _buildNode(
        split.second,
        isTopEdge: split.horizontal ? isTopEdge : false,
        isLeftEdge: split.horizontal ? false : isLeftEdge,
        isRightEdge: isRightEdge,
      ),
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

SessionGroup? _findSessionGroup(
  CommunicationSessions sessions,
  String draggedId,
) {
  for (final group in sessions.layout.groups) {
    if (group.tabs.contains(draggedId)) return group;
  }
  return null;
}

/// 判断被拖拽的会话是否允许在目标会话组上产生任意有效落点。
bool canAcceptSessionDropOnGroup({
  required CommunicationSessions sessions,
  required String draggedId,
  required SessionGroup target,
}) {
  if (sessions[draggedId] == null || !sessions.layout.groups.contains(target)) {
    return false;
  }
  final source = _findSessionGroup(sessions, draggedId);
  if (source == null) return false;
  if (identical(source, target) && source.tabs.length <= 1) return false;
  return true;
}

/// 判断被拖拽的会话是否允许在目标会话组执行指定的拆分或合并操作。
bool canAcceptSessionDrop({
  required CommunicationSessions sessions,
  required String draggedId,
  required SessionGroup target,
  required SessionDrop drop,
}) {
  if (!canAcceptSessionDropOnGroup(
    sessions: sessions,
    draggedId: draggedId,
    target: target,
  )) {
    return false;
  }
  final source = _findSessionGroup(sessions, draggedId)!;
  if (drop == SessionDrop.tabs && identical(source, target)) {
    return false;
  }
  if (source.tabs.length == 1 &&
      sessions.layout.isAdjacentInDirection(source, target, drop)) {
    return false;
  }
  return true;
}

/// 根据指针在目标内容区的相对位置计算落点方向（四边各占 25%，中心为合并区）。
///
/// 若最近的边缘被 [isAllowed] 拒绝，将依次尝试 25% 阈值内的其他有效边缘；
/// 若均无效，则回退为 [SessionDrop.tabs]（若允许），否则返回 `null`。
SessionDrop? resolveSessionDropZone(
  Offset localPosition,
  Size size, {
  double edgeRatio = 0.25,
  bool Function(SessionDrop zone)? isAllowed,
}) {
  if (size.width <= 0 || size.height <= 0) return null;
  final nx = (localPosition.dx / size.width).clamp(0.0, 1.0);
  final ny = (localPosition.dy / size.height).clamp(0.0, 1.0);
  final edges = <(SessionDrop, double)>[
    (SessionDrop.left, nx),
    (SessionDrop.top, ny),
    (SessionDrop.right, 1.0 - nx),
    (SessionDrop.bottom, 1.0 - ny),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  for (final (drop, distance) in edges) {
    if (distance >= edgeRatio) break;
    if (isAllowed == null || isAllowed(drop)) return drop;
  }
  if (isAllowed == null || isAllowed(SessionDrop.tabs)) {
    return SessionDrop.tabs;
  }
  return null;
}

/// 计算指定落点方向在整组尺寸内的预测框矩形（含边缘内缩与极小尺寸保护）。
Rect resolveSessionDropPreviewRect(SessionDrop drop, Size paneSize) {
  if (paneSize.width <= 0 || paneSize.height <= 0) return Rect.zero;
  final w = paneSize.width;
  final h = paneSize.height;
  final raw = switch (drop) {
    SessionDrop.tabs => Rect.fromLTWH(0, 0, w, h),
    SessionDrop.left => Rect.fromLTWH(0, 0, w * 0.5, h),
    SessionDrop.right => Rect.fromLTWH(w * 0.5, 0, w * 0.5, h),
    SessionDrop.top => Rect.fromLTWH(0, 0, w, h * 0.5),
    SessionDrop.bottom => Rect.fromLTWH(0, h * 0.5, w, h * 0.5),
  };
  final inset = math.min(4.0, math.min(raw.width, raw.height) * 0.15);
  return raw.deflate(inset);
}

class _GroupView extends StatefulWidget {
  const _GroupView({
    required this.group,
    required this.sessions,
    required this.content,
    required this.focusMode,
    required this.onToggleFocusMode,
    this.isTopEdge = false,
    this.isLeftEdge = false,
    this.isRightEdge = false,
  });

  final SessionGroup group;
  final CommunicationSessions sessions;
  final SessionContentBuilder content;
  final bool focusMode;
  final VoidCallback onToggleFocusMode;
  final bool isTopEdge;
  final bool isLeftEdge;
  final bool isRightEdge;

  @override
  State<_GroupView> createState() => _GroupViewState();
}

class _GroupViewState extends State<_GroupView> {
  final ValueNotifier<bool> _tabBarHover = ValueNotifier(false);
  final ValueNotifier<SessionDrop?> _bodyHoverDrop = ValueNotifier(null);
  late final Listenable _hoverListenable = Listenable.merge([
    _tabBarHover,
    _bodyHoverDrop,
  ]);

  SessionGroup get group => widget.group;
  CommunicationSessions get sessions => widget.sessions;
  SessionDrop? get _activeDrop =>
      _tabBarHover.value ? SessionDrop.tabs : _bodyHoverDrop.value;

  @override
  void didUpdateWidget(covariant _GroupView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.group, widget.group) ||
        !identical(oldWidget.sessions, widget.sessions)) {
      _tabBarHover.value = false;
      _bodyHoverDrop.value = null;
    }
  }

  @override
  void dispose() {
    _tabBarHover.dispose();
    _bodyHoverDrop.dispose();
    super.dispose();
  }

  SessionDrop? _resolveBodyDrop(
    BuildContext dropContext,
    DragTargetDetails<String> details,
  ) {
    final renderObject = dropContext.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    final local = renderObject.globalToLocal(details.offset);
    return resolveSessionDropZone(
      local,
      renderObject.size,
      isAllowed: (drop) => canAcceptSessionDrop(
        sessions: sessions,
        draggedId: details.data,
        target: group,
        drop: drop,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final chrome = WindowChromeInsets.of(context);
    final active = group.active;
    final session = active == null ? null : sessions[active];
    final connection = sessions.connections[active];
    final isMultiSplit = sessions.layout.groups.length > 1;
    final isFocusedPane =
        isMultiSplit && active != null && sessions.activeSession?.id == active;
    final topLeading = widget.isTopEdge && widget.isLeftEdge
        ? chrome.leadingInset
        : 0.0;
    final topTrailing = widget.isTopEdge && widget.isRightEdge
        ? chrome.trailingInset
        : 0.0;
    final tabBarHeight = widget.isTopEdge && chrome.topBarHeight > 0
        ? chrome.topBarHeight
        : 34.0;
    final flushFirstLeft = topLeading == 0;
    final tabItems = <Widget>[];
    for (var i = 0; i < group.tabs.length; i++) {
      final id = group.tabs[i];
      final isActive = group.active == id;
      final nextActive = i + 1 < group.tabs.length &&
          group.active == group.tabs[i + 1];
      tabItems.add(
        Flexible(
          fit: FlexFit.loose,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: _tab(
              context,
              id,
              flushLeft: i == 0 && flushFirstLeft,
              showTrailingDivider:
                  !isActive && !nextActive && i + 1 < group.tabs.length,
            ),
          ),
        ),
      );
    }
    tabItems.add(
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
        child: Center(
          child: FluentButton.icon(
            key: const ValueKey('session-tab-new'),
            icon: FluentAppIcons.add,
            tooltip: '新建会话',
            size: FluentButtonSize.sm,
            onPressed: () => unawaited(
              showSessionConfigureDialog(
                context: context,
                sessions: sessions,
                targetGroup: group,
              ),
            ),
          ),
        ),
      ),
    );
    final tabRow = Padding(
      padding: EdgeInsets.only(
        left: flushFirstLeft ? 0 : 2,
        right: 6,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: tabItems,
      ),
    );
    final tabStripChild = SizedBox(
      height: tabBarHeight,
      child: widget.isTopEdge && chrome.topBarHeight > 0
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (topLeading > 0) SizedBox(width: topLeading),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const Positioned.fill(child: WindowDragArea()),
                      tabRow,
                    ],
                  ),
                ),
                if (topTrailing > 0) SizedBox(width: topTrailing),
              ],
            )
          : tabRow,
    );
    final hideSinglePaneFrameBorder =
        !isMultiSplit && widget.isTopEdge && chrome.topBarHeight > 0;
    return DecoratedBox(
      decoration: hideSinglePaneFrameBorder
          ? const BoxDecoration()
          : BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: isFocusedPane
                      ? tokens.accentPrimary
                      : tokens.borderSubtle,
                  width: isFocusedPane ? 2 : 1,
                ),
                left: BorderSide(
                  color: isFocusedPane
                      ? tokens.accentBorder
                      : tokens.borderSubtle,
                ),
                right: BorderSide(
                  color: isFocusedPane
                      ? tokens.accentBorder
                      : tokens.borderSubtle,
                ),
                bottom: BorderSide(
                  color: isFocusedPane
                      ? tokens.accentBorder
                      : tokens.borderSubtle,
                ),
              ),
            ),
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          fit: StackFit.expand,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Offstage(
                  offstage: widget.focusMode || constraints.maxHeight < 32,
                  child: ExcludeFocus(
                    excluding: widget.focusMode || constraints.maxHeight < 32,
                    child: RepaintBoundary(
                      child: DragTarget<String>(
                        onWillAcceptWithDetails: (details) {
                          final accept = canAcceptSessionDrop(
                            sessions: sessions,
                            draggedId: details.data,
                            target: group,
                            drop: SessionDrop.tabs,
                          );
                          if (accept) _tabBarHover.value = true;
                          return accept;
                        },
                        onLeave: (_) => _tabBarHover.value = false,
                        onAcceptWithDetails: (details) {
                          _tabBarHover.value = false;
                          if (canAcceptSessionDrop(
                            sessions: sessions,
                            draggedId: details.data,
                            target: group,
                            drop: SessionDrop.tabs,
                          )) {
                            sessions.move(
                              details.data,
                              group,
                              SessionDrop.tabs,
                            );
                          }
                        },
                        builder: (context, _, _) => GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onSecondaryTapUp: (details) => unawaited(
                            showSessionContextMenu(
                              context: context,
                              sessions: sessions,
                              globalPosition: details.globalPosition,
                              targetGroup: group,
                            ),
                          ),
                          child: ValueListenableBuilder<bool>(
                            valueListenable: _tabBarHover,
                            child: tabStripChild,
                            builder: (context, hovered, child) => CustomPaint(
                              painter: _TabBarBottomLinePainter(
                                backgroundColor: hovered
                                    ? tokens.accentSubtle
                                    : tokens.bgSidebar,
                                borderColor: tokens.borderSubtle,
                              ),
                              child: child,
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
                      onWillAcceptWithDetails: (details) {
                        final accept = canAcceptSessionDropOnGroup(
                          sessions: sessions,
                          draggedId: details.data,
                          target: group,
                        );
                        if (!accept) return false;
                        _bodyHoverDrop.value = _resolveBodyDrop(
                          dropContext,
                          details,
                        );
                        return true;
                      },
                      onMove: (details) {
                        _bodyHoverDrop.value = _resolveBodyDrop(
                          dropContext,
                          details,
                        );
                      },
                      onLeave: (_) => _bodyHoverDrop.value = null,
                      onAcceptWithDetails: (details) {
                        final drop = _resolveBodyDrop(dropContext, details);
                        _bodyHoverDrop.value = null;
                        if (drop != null) {
                          sessions.move(details.data, group, drop);
                        }
                      },
                      builder: (context, _, _) => Stack(
                        fit: StackFit.expand,
                        children: [
                          if (session != null && connection != null)
                            KeyedSubtree(
                              key: PageStorageKey('session-${session.id}'),
                              child: widget.content(
                                context,
                                session,
                                connection,
                                [
                                  FluentMenuItem<void>(
                                    label: widget.focusMode
                                        ? '退出专注模式 (F11)'
                                        : '专注模式 (F11)',
                                    onTap: widget.onToggleFocusMode,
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
                                    enabled:
                                        sessions.layout.neighbor(group) != null,
                                    onTap:
                                        sessions.layout.neighbor(group) != null
                                        ? () => sessions.merge(group)
                                        : null,
                                  ),
                                ],
                              ),
                            )
                          else
                            const FluentEmptyState(
                              icon: FluentAppIcons.cable,
                              title: '未打开通信会话',
                              description: '双击右侧会话列表中的会话以打开',
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            ListenableBuilder(
              listenable: _hoverListenable,
              builder: (context, _) {
                final drop = _activeDrop;
                if (drop == null) return const SizedBox.shrink();
                return _SessionDropPreviewOverlay(
                  drop: drop,
                  paneSize: constraints.biggest,
                );
              },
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
    final detail = InterfaceRegistry.standard.describe(def);
    if (def.isSerial && def.serial != null) {
      final port = def.serial!.serialPort.trim().toUpperCase();
      return '${port.isEmpty ? connection.name : port} · $detail';
    }
    return detail;
  }

  Widget _tab(
    BuildContext context,
    String id, {
    required bool flushLeft,
    required bool showTrailingDivider,
  }) {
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
        flushLeft: flushLeft,
        showTrailingDivider: showTrailingDivider,
        onTap: () => sessions.activate(group, id),
        onSecondaryTapUp: (details) => unawaited(
          showSessionContextMenu(
            context: context,
            sessions: sessions,
            globalPosition: details.globalPosition,
            connection: connection,
            targetGroup: group,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              sessionTagIconData(sessions.tagIcon(id)),
              key: ValueKey('session-tab-label-$id'),
              color: labelColor,
              size: sessions.tagIcon(id) == 'square' ? 9 : 13,
            ),
            const SizedBox(width: 7),
            Flexible(
              fit: FlexFit.loose,
              child: FluentTooltip(
                message: tooltipMessage,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    // 用粗体透明文本锁定占位宽度，避免切换激活态时因字重变化引发水平抖动。
                    ExcludeSemantics(
                      child: Opacity(
                        opacity: 0,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: fluentText(
                            size: FluentFontSizes.bodyMd,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      title,
                      key: ValueKey('session-tab-$id'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentText(
                        size: FluentFontSizes.bodyMd,
                        weight: active ? FontWeight.w600 : FontWeight.w400,
                        color: connection?.connected == true
                            ? (active
                                  ? tokens.textPrimary
                                  : tokens.textSecondary)
                            : tokens.statusError,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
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

class _TabBarBottomLinePainter extends CustomPainter {
  const _TabBarBottomLinePainter({
    required this.backgroundColor,
    required this.borderColor,
  });

  final Color backgroundColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = backgroundColor,
    );
    final linePaint = Paint()
      ..color = borderColor
      ..strokeWidth = 1;
    final y = size.height - 0.5;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
  }

  @override
  bool shouldRepaint(_TabBarBottomLinePainter oldDelegate) =>
      backgroundColor != oldDelegate.backgroundColor ||
      borderColor != oldDelegate.borderColor;
}

class _Win11ActiveTabPainter extends CustomPainter {
  const _Win11ActiveTabPainter({
    required this.fillColor,
    required this.borderColor,
    required this.topGap,
    required this.leftTopRadius,
    required this.rightTopRadius,
    required this.leftFootRadius,
    required this.rightFootRadius,
  });

  final Color fillColor;
  final Color borderColor;
  final double topGap;
  final double leftTopRadius;
  final double rightTopRadius;
  final double leftFootRadius;
  final double rightFootRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final lf = leftFootRadius;
    final rf = rightFootRadius;
    final lr = leftTopRadius;
    final rr = rightTopRadius;
    final top = topGap;
    final bottom = h;

    // 完整填充路径（贴紧底边以自然遮盖顶栏底部的 1px 分割线）
    final fillPath = Path()
      ..moveTo(0, bottom)
      ..quadraticBezierTo(lf, bottom, lf, bottom - lf)
      ..lineTo(lf, top + lr)
      ..quadraticBezierTo(lf, top, lf + lr, top)
      ..lineTo(w - rf - rr, top)
      ..quadraticBezierTo(w - rf, top, w - rf, top + rr)
      ..lineTo(w - rf, bottom - rf)
      ..quadraticBezierTo(w - rf, bottom, w, bottom)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );

    // 开放底边的 1px 外轮廓描边（对齐底栏 0.5px 水平分割线）
    final strokeBottom = bottom - 0.5;
    final strokePath = Path()
      ..moveTo(0, strokeBottom)
      ..quadraticBezierTo(lf - 0.5, strokeBottom, lf - 0.5, strokeBottom - lf)
      ..lineTo(lf - 0.5, top + lr)
      ..quadraticBezierTo(lf - 0.5, top + 0.5, lf + lr, top + 0.5)
      ..lineTo(w - rf - rr, top + 0.5)
      ..quadraticBezierTo(w - rf + 0.5, top + 0.5, w - rf + 0.5, top + rr)
      ..lineTo(w - rf + 0.5, strokeBottom - rf)
      ..quadraticBezierTo(w - rf + 0.5, strokeBottom, w, strokeBottom);

    canvas.drawPath(
      strokePath,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_Win11ActiveTabPainter oldDelegate) =>
      fillColor != oldDelegate.fillColor ||
      borderColor != oldDelegate.borderColor ||
      topGap != oldDelegate.topGap ||
      leftTopRadius != oldDelegate.leftTopRadius ||
      rightTopRadius != oldDelegate.rightTopRadius ||
      leftFootRadius != oldDelegate.leftFootRadius ||
      rightFootRadius != oldDelegate.rightFootRadius;
}

class _SessionTabStripItem extends StatefulWidget {
  const _SessionTabStripItem({
    required this.stripeKey,
    required this.active,
    required this.flushLeft,
    required this.showTrailingDivider,
    required this.onTap,
    this.onSecondaryTapUp,
    required this.child,
  });

  final Key stripeKey;
  final bool active;
  final bool flushLeft;
  final bool showTrailingDivider;
  final VoidCallback onTap;
  final GestureTapUpCallback? onSecondaryTapUp;
  final Widget child;

  @override
  State<_SessionTabStripItem> createState() => _SessionTabStripItemState();
}

class _SessionTabStripItemState extends State<_SessionTabStripItem> {
  static const double _kTopGap = 4;
  static const double _kTopRadius = 7;
  static const double _kFirstLeftTopRadius = 6;
  static const double _kFootRadius = 6;
  static const double _kFirstLeftFootRadius = 4;

  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final leftFoot = widget.flushLeft ? _kFirstLeftFootRadius : _kFootRadius;
    const rightFoot = _kFootRadius;
    final inactiveBg = _pressed
        ? tokens.bgActive
        : _hovered
        ? tokens.bgHover
        : _kTransparent;

    // 激活态与未激活态使用完全一致的内容内边距，切换时图标与文本零移位。
    final paddedChild = Padding(
      padding: EdgeInsets.fromLTRB(
        leftFoot + 10,
        _kTopGap,
        rightFoot + 4,
        0,
      ),
      child: Center(widthFactor: 1.0, child: widget.child),
    );

    final content = Stack(
      alignment: Alignment.center,
      children: [
        if (widget.active)
          Positioned.fill(
            child: CustomPaint(
              key: widget.stripeKey,
              painter: _Win11ActiveTabPainter(
                fillColor: tokens.bgPanel,
                borderColor: tokens.borderSubtle,
                topGap: _kTopGap,
                leftTopRadius: widget.flushLeft
                    ? _kFirstLeftTopRadius
                    : _kTopRadius,
                rightTopRadius: _kTopRadius,
                leftFootRadius: leftFoot,
                rightFootRadius: rightFoot,
              ),
            ),
          )
        else ...[
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.fromLTRB(leftFoot, _kTopGap, rightFoot, 4),
              child: DecoratedBox(
                key: widget.stripeKey,
                decoration: BoxDecoration(
                  color: inactiveBg,
                  borderRadius: FluentRadius.mdBorder,
                ),
              ),
            ),
          ),
          if (widget.showTrailingDivider)
            Positioned(
              right: 0,
              top: _kTopGap + 8,
              bottom: 10,
              width: 1,
              child: ColoredBox(color: tokens.borderSubtle),
            ),
        ],
        paddedChild,
      ],
    );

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
        onSecondaryTapUp: widget.onSecondaryTapUp,
        child: content,
      ),
    );
  }
}

class _SessionDropPreviewOverlay extends StatelessWidget {
  const _SessionDropPreviewOverlay({
    required this.drop,
    required this.paneSize,
  });

  final SessionDrop drop;
  final Size paneSize;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final rect = resolveSessionDropPreviewRect(drop, paneSize);
    final (icon, label) = switch (drop) {
      SessionDrop.left => (FluentAppIcons.arrowLeft, '拆分到左侧'),
      SessionDrop.right => (FluentAppIcons.arrowRight, '拆分到右侧'),
      SessionDrop.top => (FluentAppIcons.arrowUp, '拆分到上方'),
      SessionDrop.bottom => (FluentAppIcons.arrowDown, '拆分到下方'),
      SessionDrop.tabs => (FluentAppIcons.layers, '合并到标签页'),
    };
    final showBadge = rect.width >= 104 && rect.height >= 44;

    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedPositioned(
            key: const ValueKey('session-drop-preview-frame'),
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOutCubic,
            left: rect.left,
            top: rect.top,
            width: rect.width,
            height: rect.height,
            child: DecoratedBox(
              key: ValueKey('session-drop-preview-${drop.name}'),
              decoration: BoxDecoration(
                color: tokens.accentPrimary.withValues(
                  alpha: tokens.isDark ? 0.18 : 0.12,
                ),
                borderRadius: FluentRadius.mdBorder,
                border: Border.all(
                  color: tokens.accentPrimary,
                  width: 2,
                ),
              ),
              child: showBadge
                  ? Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: tokens.bgElevated.withValues(alpha: 0.94),
                          borderRadius: FluentRadius.controlBorder,
                          border: Border.all(color: tokens.accentBorder),
                          boxShadow: [
                            BoxShadow(
                              color: tokens.shadowColor,
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                icon,
                                size: 14,
                                color: tokens.accentPrimary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                label,
                                style: fluentText(
                                  size: FluentFontSizes.bodySm,
                                  weight: FontWeight.w600,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}
