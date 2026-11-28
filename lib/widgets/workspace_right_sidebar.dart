import 'package:material_ui/material_ui.dart';

import '../services/protocol_library.dart';
import '../src/application/communication_sessions.dart';
import 'communication_session_list.dart';
import 'quick_command_panel.dart';

/// 右侧边栏支持的面板标签类型（后续可扩展历史命令、传输、文件等）。
enum RightSidebarPanel {
  sessions('会话', Color(0xFF3B82F6)),
  quickCommands('快捷指令', Color(0xFF8B5CF6));

  const RightSidebarPanel(this.label, this.dotColor);

  final String label;
  final Color dotColor;
}

/// 升级后的多标签右侧边栏（参考 WindTerm 侧边栏风格）：
/// - 顶部支持多标签切换（「会话」、「快捷指令」）；
/// - 每个面板右上角提供齿轮菜单，支持切换当前面板内容及纵向「拆分 / 取消拆分」；
/// - 拆分后支持拖拽中间分隔条调整上下两栏比例。
class WorkspaceRightSidebar extends StatefulWidget {
  const WorkspaceRightSidebar({
    super.key,
    required this.sessions,
    required this.onCollapse,
    required this.selectedSessionId,
    required this.onSelectSession,
    this.protocolLibrary,
  });

  final CommunicationSessions sessions;
  final VoidCallback onCollapse;
  final String? selectedSessionId;
  final ValueChanged<String> onSelectSession;
  final ProtocolLibrary? protocolLibrary;

  @override
  State<WorkspaceRightSidebar> createState() => _WorkspaceRightSidebarState();
}

class _WorkspaceRightSidebarState extends State<WorkspaceRightSidebar> {
  RightSidebarPanel _primaryPanel = RightSidebarPanel.sessions;
  RightSidebarPanel? _secondaryPanel;
  double _splitRatio = 0.52;

  final GlobalKey<CommunicationSessionListState> _sessionListKey =
      GlobalKey<CommunicationSessionListState>();
  final GlobalKey<QuickCommandPanelState> _primaryQuickCmdKey =
      GlobalKey<QuickCommandPanelState>();
  final GlobalKey<QuickCommandPanelState> _secondaryQuickCmdKey =
      GlobalKey<QuickCommandPanelState>();

  void _toggleSplit() {
    setState(() {
      if (_secondaryPanel != null) {
        _secondaryPanel = null;
      } else {
        _secondaryPanel = _primaryPanel == RightSidebarPanel.sessions
            ? RightSidebarPanel.quickCommands
            : RightSidebarPanel.sessions;
      }
    });
  }

  Widget _buildPanelBody(RightSidebarPanel panel, {required bool isPrimary}) {
    return switch (panel) {
      RightSidebarPanel.sessions => CommunicationSessionList(
        key: _sessionListKey,
        sessions: widget.sessions,
        onCollapse: widget.onCollapse,
        selectedId: widget.selectedSessionId,
        onSelect: widget.onSelectSession,
        showHeader: false,
      ),
      RightSidebarPanel.quickCommands => QuickCommandPanel(
        key: isPrimary ? _primaryQuickCmdKey : _secondaryQuickCmdKey,
        sessions: widget.sessions,
        protocolLibrary: widget.protocolLibrary,
      ),
    };
  }

  Widget _buildPane({
    required RightSidebarPanel panel,
    required bool isPrimary,
    required ValueChanged<RightSidebarPanel> onSwitchPanel,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isSplit = _secondaryPanel != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 面板标题栏（彩色方块 + 标题 + 新建 + 齿轮菜单）
        Container(
          height: 30,
          color: colors.surfaceContainer,
          padding: const EdgeInsets.only(left: 10, right: 2),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 7,
                child: ColoredBox(color: panel.dotColor),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  panel.label,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (panel == RightSidebarPanel.sessions)
                IconButton(
                  tooltip: '新建会话',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 26,
                    minHeight: 26,
                  ),
                  onPressed: () =>
                      _sessionListKey.currentState?.openCreateDialog(),
                  icon: const Icon(Icons.add, size: 16),
                )
              else
                IconButton(
                  key: ValueKey('quick-command-add-${isPrimary ? 'top' : 'bot'}'),
                  tooltip: '新建快捷指令',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 26,
                    minHeight: 26,
                  ),
                  onPressed: () {
                    final target = isPrimary
                        ? _primaryQuickCmdKey.currentState
                        : _secondaryQuickCmdKey.currentState;
                    target?.openEditor();
                  },
                  icon: const Icon(Icons.add, size: 16),
                ),
              PopupMenuButton<Object>(
                key: ValueKey('right-sidebar-gear-${isPrimary ? 'top' : 'bot'}'),
                tooltip: '面板选项',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                icon: const Icon(Icons.settings_outlined, size: 15),
                onSelected: (value) {
                  if (value == 'split') {
                    _toggleSplit();
                  } else if (value is RightSidebarPanel) {
                    onSwitchPanel(value);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem<Object>(
                    value: 'split',
                    child: Row(
                      children: [
                        Icon(
                          isSplit
                              ? Icons.view_stream_outlined
                              : Icons.splitscreen_outlined,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Text(isSplit ? '取消拆分' : '拆分'),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  for (final item in RightSidebarPanel.values)
                    PopupMenuItem<Object>(
                      value: item,
                      child: Row(
                        children: [
                          Container(
                            width: 16,
                            height: 16,
                            alignment: Alignment.center,
                            decoration: item == panel
                                ? BoxDecoration(
                                    color: colors.secondaryContainer,
                                    borderRadius: BorderRadius.circular(3),
                                  )
                                : null,
                            child: SizedBox.square(
                              dimension: 7,
                              child: ColoredBox(color: item.dotColor),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(item.label),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: _buildPanelBody(panel, isPrimary: isPrimary)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final secondary = _secondaryPanel;

    return Material(
      key: const ValueKey('workspace-right-sidebar'),
      color: colors.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部多标签切换栏 + 折叠按钮
          Container(
            height: 32,
            color: colors.surfaceContainerLow,
            padding: const EdgeInsets.only(left: 4, right: 2),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final tab in RightSidebarPanel.values)
                          _SidebarTabChip(
                            key: ValueKey('right-sidebar-tab-${tab.name}'),
                            panel: tab,
                            active: _primaryPanel == tab,
                            onTap: () => setState(() => _primaryPanel = tab),
                          ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '折叠会话列表',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 26,
                    minHeight: 26,
                  ),
                  onPressed: widget.onCollapse,
                  icon: const Icon(Icons.chevron_right, size: 18),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // 单栏或上下拆分双栏
          Expanded(
            child: secondary == null
                ? _buildPane(
                    panel: _primaryPanel,
                    isPrimary: true,
                    onSwitchPanel: (p) => setState(() => _primaryPanel = p),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      const handleH = 6.0;
                      final avail = (constraints.maxHeight - handleH).clamp(
                        120.0,
                        double.infinity,
                      );
                      final ratio = _splitRatio.clamp(0.2, 0.8);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: avail * ratio,
                            child: _buildPane(
                              panel: _primaryPanel,
                              isPrimary: true,
                              onSwitchPanel: (p) =>
                                  setState(() => _primaryPanel = p),
                            ),
                          ),
                          MouseRegion(
                            cursor: SystemMouseCursors.resizeUpDown,
                            child: GestureDetector(
                              key: const ValueKey('right-sidebar-split-resize'),
                              behavior: HitTestBehavior.opaque,
                              onVerticalDragUpdate: (d) => setState(() {
                                _splitRatio = (ratio + d.delta.dy / avail)
                                    .clamp(0.2, 0.8);
                              }),
                              child: SizedBox(
                                height: handleH,
                                child: Center(
                                  child: Divider(
                                    height: 1,
                                    color: colors.outlineVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: _buildPane(
                              panel: secondary,
                              isPrimary: false,
                              onSwitchPanel: (p) =>
                                  setState(() => _secondaryPanel = p),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SidebarTabChip extends StatelessWidget {
  const _SidebarTabChip({
    super.key,
    required this.panel,
    required this.active,
    required this.onTap,
  });

  final RightSidebarPanel panel;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        height: 26,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: active ? colors.secondaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 6.5,
              child: ColoredBox(color: panel.dotColor),
            ),
            const SizedBox(width: 5),
            Text(
              panel.label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: active
                    ? colors.onSecondaryContainer
                    : colors.onSurfaceVariant,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
