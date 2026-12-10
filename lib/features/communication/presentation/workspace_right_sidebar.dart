import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../application/communication_sessions.dart';
import '../application/quick_command_catalog.dart';
import '../application/quick_command_runner.dart';
import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/widgets/app_dropdown.dart';
import 'communication_session_list.dart';
import 'quick_command_panel.dart';
import '../../../shared/design_system/widgets/resizable_divider.dart';

/// 右侧边栏支持的面板标签类型（后续可扩展历史命令、传输、文件等）。
enum RightSidebarPanel {
  sessions('会话'),
  quickCommands('快捷指令');

  const RightSidebarPanel(this.label);

  final String label;

  Color dotColor(AppDesignTokens tokens) => switch (this) {
    RightSidebarPanel.sessions => tokens.accentPrimary,
    RightSidebarPanel.quickCommands => tokens.statusInfo,
  };
}

class _SidebarPaneState {
  _SidebarPaneState({
    required this.id,
    required Set<RightSidebarPanel> visibleTabs,
    required this.activeTab,
  }) : visibleTabs = Set<RightSidebarPanel>.from(visibleTabs);

  final int id;
  final Set<RightSidebarPanel> visibleTabs;
  RightSidebarPanel activeTab;

  List<RightSidebarPanel> get orderedVisibleTabs => [
    for (final p in RightSidebarPanel.values)
      if (visibleTabs.contains(p)) p,
  ];
}

/// 多窗口、多标签页右侧边栏（参考 WindTerm 侧边栏架构）：
/// - 每次「拆分」都会拆分出一个独立子窗口，窗口间支持拖拽分隔条调整高度比例；
/// - 每个窗口拥有独立的 32px 顶部标签栏，可承载多个标签页并自由切换；
/// - 每个窗口右上角的「面板选项」齿轮菜单用于勾选/取消勾选本窗口中显示的标签页，以及拆分/关闭窗口；
/// - 首个窗口右上角紧邻「面板选项」右侧提供整栏折叠按钮。
class WorkspaceRightSidebar extends StatefulWidget {
  const WorkspaceRightSidebar({
    super.key,
    required this.sessions,
    this.quickCommands,
    this.quickCommandRunner,
    required this.onCollapse,
    this.selectedSessionId,
    this.selectedSessionIdListenable,
    required this.onSelectSession,
  });

  final CommunicationSessions sessions;
  final QuickCommandCatalog? quickCommands;
  final QuickCommandRunner? quickCommandRunner;
  final VoidCallback onCollapse;
  final String? selectedSessionId;
  final ValueListenable<String?>? selectedSessionIdListenable;
  final ValueChanged<String> onSelectSession;

  @override
  State<WorkspaceRightSidebar> createState() => _WorkspaceRightSidebarState();
}

class _WorkspaceRightSidebarState extends State<WorkspaceRightSidebar> {
  int _nextPaneId = 1;
  late final List<_SidebarPaneState> _panes = [
    _SidebarPaneState(
      id: 0,
      visibleTabs: RightSidebarPanel.values.toSet(),
      activeTab: RightSidebarPanel.sessions,
    ),
  ];
  final ValueNotifier<List<double>> _weights = ValueNotifier<List<double>>([
    1.0,
  ]);

  @override
  void dispose() {
    _weights.dispose();
    super.dispose();
  }

  void _splitPane(int paneIndex) {
    final source = _panes[paneIndex];
    if (source.visibleTabs.length <= 1) return;
    setState(() {
      final movedTab = source.activeTab;
      source.visibleTabs.remove(movedTab);
      source.activeTab = source.orderedVisibleTabs.first;
      final nextWeights = List<double>.from(_weights.value);
      final halfWeight = nextWeights[paneIndex] * 0.5;
      nextWeights[paneIndex] = halfWeight;
      _panes.insert(
        paneIndex + 1,
        _SidebarPaneState(
          id: _nextPaneId++,
          visibleTabs: {movedTab},
          activeTab: movedTab,
        ),
      );
      nextWeights.insert(paneIndex + 1, halfWeight);
      _weights.value = nextWeights;
    });
  }

  void _closePane(int paneIndex) {
    if (_panes.length <= 1) return;
    setState(() {
      final removed = _panes.removeAt(paneIndex);
      final nextWeights = List<double>.from(_weights.value);
      final removedWeight = nextWeights.removeAt(paneIndex);
      final target = paneIndex > 0 ? paneIndex - 1 : 0;
      _panes[target].visibleTabs.addAll(removed.visibleTabs);
      nextWeights[target] += removedWeight;
      _weights.value = nextWeights;
    });
  }

  void _toggleTabVisibility(int paneIndex, RightSidebarPanel panel) {
    final pane = _panes[paneIndex];
    setState(() {
      if (pane.visibleTabs.contains(panel)) {
        // 每个窗口至少保留一个可见标签页
        if (pane.visibleTabs.length <= 1) return;
        pane.visibleTabs.remove(panel);
        if (pane.activeTab == panel) {
          pane.activeTab = pane.orderedVisibleTabs.first;
        }
      } else {
        // 每个窗口独立管理自己的标签页集合，不影响其他窗口
        pane.visibleTabs.add(panel);
        pane.activeTab = panel;
      }
    });
  }

  Widget _buildPanelBody(RightSidebarPanel panel) {
    return switch (panel) {
      RightSidebarPanel.sessions => CommunicationSessionList(
        sessions: widget.sessions,
        onCollapse: widget.onCollapse,
        selectedId: widget.selectedSessionId,
        selectedIdListenable: widget.selectedSessionIdListenable,
        onSelect: widget.onSelectSession,
        showHeader: false,
      ),
      RightSidebarPanel.quickCommands => QuickCommandPanel(
        sessions: widget.sessions,
        catalog: widget.quickCommands,
        runner: widget.quickCommandRunner,
      ),
    };
  }

  void _setPaneWeight(int index, double upper) {
    final weights = _weights.value;
    final pairWeight = weights[index] + weights[index + 1];
    final next = List<double>.from(weights);
    next[index] = upper;
    next[index + 1] = pairWeight - upper;
    _weights.value = next;
  }

  Widget _buildPanelOptionsMenu(int paneIndex) {
    final pane = _panes[paneIndex];
    final canClose = _panes.length > 1;
    final gearKey = paneIndex == 0
        ? const ValueKey('right-sidebar-gear-top')
        : ValueKey('right-sidebar-gear-$paneIndex');

    return AppPopupMenuButton<Object>(
      key: gearKey,
      tooltip: '面板选项',
      menuWidth: 148,
      anchorBuilder: (context, toggle, focusNode) => IconButton(
        focusNode: focusNode,
        tooltip: '面板选项',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
        icon: const Icon(Icons.settings_outlined, size: 15),
        onPressed: toggle,
      ),
      onSelected: (value) {
        if (value == 'split') {
          _splitPane(paneIndex);
        } else if (value == 'close') {
          _closePane(paneIndex);
        } else if (value is RightSidebarPanel) {
          _toggleTabVisibility(paneIndex, value);
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<Object>(
          value: 'split',
          height: 30,
          enabled: pane.visibleTabs.length > 1,
          child: const Row(
            children: [
              Icon(Icons.splitscreen_outlined, size: 15),
              SizedBox(width: 8),
              Text('拆分'),
            ],
          ),
        ),
        if (canClose)
          PopupMenuItem<Object>(
            value: 'close',
            height: 30,
            child: Row(
              children: [
                const Icon(Icons.view_stream_outlined, size: 15),
                const SizedBox(width: 8),
                Text(_panes.length == 2 ? '取消拆分' : '关闭当前窗口'),
              ],
            ),
          ),
        const PopupMenuDivider(),
        for (final item in RightSidebarPanel.values)
          PopupMenuItem<Object>(
            value: item,
            height: 30,
            enabled:
                !pane.visibleTabs.contains(item) || pane.visibleTabs.length > 1,
            child: Builder(
              builder: (context) {
                final tokens = context.tokens;
                final selected = pane.visibleTabs.contains(item);
                return Row(
                  children: [
                    SizedBox.square(
                      dimension: 7,
                      child: ColoredBox(color: item.dotColor(tokens)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.label,
                        style: TextStyle(
                          color: selected
                              ? tokens.accentPrimary
                              : tokens.textPrimary,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (selected)
                      Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: tokens.accentPrimary,
                      ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildPane(int paneIndex) {
    final colors = Theme.of(context).colorScheme;
    final pane = _panes[paneIndex];
    final tabs = pane.orderedVisibleTabs;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 32px 窗口标签栏：本窗口可见标签页 + 面板选项 +（首窗口）折叠按钮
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
                      for (final tab in tabs)
                        _SidebarTabChip(
                          key: paneIndex == 0
                              ? ValueKey('right-sidebar-tab-${tab.name}')
                              : ValueKey(
                                  'right-sidebar-pane-$paneIndex-tab-${tab.name}',
                                ),
                          panel: tab,
                          active: pane.activeTab == tab,
                          onTap: () => setState(() => pane.activeTab = tab),
                        ),
                    ],
                  ),
                ),
              ),
              _buildPanelOptionsMenu(paneIndex),
              if (paneIndex == 0)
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
        Expanded(
          child: IndexedStack(
            index: tabs.indexOf(pane.activeTab).clamp(0, tabs.length - 1),
            children: [
              for (final tab in tabs)
                TickerMode(
                  key: ValueKey('pane-${pane.id}-tab-${tab.name}'),
                  enabled: pane.activeTab == tab,
                  child: _buildPanelBody(tab),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    if (_panes.length == 1) {
      return Material(
        key: const ValueKey('workspace-right-sidebar'),
        color: colors.surfaceContainerLow,
        child: _buildPane(0),
      );
    }

    final paneWidgets = [
      for (var i = 0; i < _panes.length; i++)
        RepaintBoundary(
          key: ValueKey('right-sidebar-pane-${_panes[i].id}'),
          child: _buildPane(i),
        ),
    ];

    return Material(
      key: const ValueKey('workspace-right-sidebar'),
      color: colors.surfaceContainerLow,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const handleH = 6.0;
          final dividerCount = _panes.length - 1;
          final totalAvail = (constraints.maxHeight - handleH * dividerCount)
              .clamp(0.0, double.infinity);

          return ValueListenableBuilder<List<double>>(
            valueListenable: _weights,
            builder: (context, weights, _) {
              final totalWeight = weights.fold<double>(0, (sum, w) => sum + w);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < paneWidgets.length; i++) ...[
                    SizedBox(
                      height: totalAvail * (weights[i] / totalWeight),
                      child: paneWidgets[i],
                    ),
                    if (i < paneWidgets.length - 1)
                      ResizableDivider(
                        key: ValueKey('right-sidebar-split-resize-$i'),
                        axis: Axis.vertical,
                        thickness: handleH,
                        label: '调整工具区域高度，双击复位',
                        onResize: (delta) {
                          if (totalAvail <= 0) return;
                          final current = _weights.value;
                          final pair = current[i] + current[i + 1];
                          final limit = (totalWeight * 0.15).clamp(
                            0.0,
                            pair / 2,
                          );
                          final upper =
                              current[i] + delta / totalAvail * totalWeight;
                          _setPaneWeight(i, upper.clamp(limit, pair - limit));
                        },
                        onReset: () {
                          final current = _weights.value;
                          _setPaneWeight(i, (current[i] + current[i + 1]) / 2);
                        },
                      ),
                  ],
                ],
              );
            },
          );
        },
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
    final tokens = context.tokens;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.mdBorder,
      child: Container(
        height: 26,
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: active ? tokens.accentSubtle : Colors.transparent,
          borderRadius: AppRadius.mdBorder,
        ),
        alignment: Alignment.center,
        child: Text(
          panel.label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: active ? tokens.accentPrimary : tokens.textSecondary,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}
