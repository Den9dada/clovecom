import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../../../shared/workbench/page_module_host.dart';
import '../../../shared/workbench/status_bar_service.dart';
import '../../../shared/workbench/workspace_surface.dart';
import '../application/toolbox_file_pool.dart';
import 'toolbox_tool_registry.dart';
import 'widgets/toolbox_file_pool_drawer.dart';

class ToolboxView extends StatefulWidget {
  const ToolboxView({super.key, this.filePool});

  /// 可选外部注入（测试用）；默认由 `ToolboxView` 自行持有与释放。
  final ToolboxFilePool? filePool;

  @override
  State<ToolboxView> createState() => _ToolboxViewState();
}

class _ToolboxViewState extends State<ToolboxView> {
  late final ToolboxFilePool _filePool;
  late final bool _ownsFilePool;
  int _selectedIndex = 0;
  bool _filePoolOpen = false;
  bool _dragging = false;

  ToolboxToolDefinition get _activeTool =>
      ToolboxToolRegistry.tools[_selectedIndex];

  @override
  void initState() {
    super.initState();
    _ownsFilePool = widget.filePool == null;
    _filePool = widget.filePool ?? ToolboxFilePool();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncStatusBar();
    });
  }

  @override
  void dispose() {
    if (_ownsFilePool) _filePool.dispose();
    super.dispose();
  }

  void _syncStatusBar() {
    context.read<StatusBarService?>()?.setActiveToolboxTool(
      ToolboxToolRegistry.idAt(_selectedIndex),
    );
  }

  void _selectTool(int index) {
    if (index == _selectedIndex) return;
    setState(() => _selectedIndex = index);
    _syncStatusBar();
  }

  Future<void> _handleGlobalDrop(List<String> paths) async {
    if (paths.isEmpty) return;
    final active = _activeTool;
    final result = await _filePool.importDroppedPaths(
      activeToolId: active.id,
      paths: paths,
    );
    if (!mounted) return;
    if (result.rejectedPaths.isNotEmpty) {
      final l10n = context.l10n;
      final toolTitle = active.label(l10n);
      final count = result.rejectedPaths.length;
      showFluentToast(
        result.importedCount > 0
            ? l10n.toolboxFilePoolPartialUnsupported(count, toolTitle)
            : l10n.toolboxFilePoolAllUnsupported(toolTitle),
        kind: FluentToastKind.warning,
      );
    }
  }

  Future<void> _handleOpenPoolEntry(ToolboxFilePoolEntry entry) async {
    final active = _activeTool;
    final result = await _filePool.openInTool(
      activeToolId: active.id,
      paths: [entry.path],
    );
    if (!mounted) return;
    if (result.rejectedPaths.isNotEmpty) {
      final l10n = context.l10n;
      showFluentToast(
        l10n.toolboxFileEntryUnsupported(entry.name, active.label(l10n)),
        kind: FluentToastKind.warning,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tools = ToolboxToolRegistry.tools;
    final active = _activeTool;
    final activeTitle = active.label(l10n);
    final tokens = context.fluentTokens;
    final isVisiblePage = TickerMode.valuesOf(context).enabled;

    return ChangeNotifierProvider<ToolboxFilePool>.value(
      value: _filePool,
      child: DropTarget(
        onDragEntered: (_) {
          if (isVisiblePage) setState(() => _dragging = true);
        },
        onDragExited: (_) {
          if (_dragging) setState(() => _dragging = false);
        },
        onDragDone: (details) async {
          if (mounted) setState(() => _dragging = false);
          if (!isVisiblePage) return;
          final paths = [
            for (final f in details.files)
              if (f.path.isNotEmpty) f.path,
          ];
          await _handleGlobalDrop(paths);
        },
        child: ColoredBox(
          color: WorkspaceSurface.fill(context, tokens.bgPanel),
          isAntiAlias: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FluentSubTabBar(
                adaptWindowChrome: true,
                selectedId: active.id,
                onSelected: (id) {
                  final idx = ToolboxToolRegistry.slotOf(id);
                  if (idx >= 0) _selectTool(idx);
                },
                items: [
                  for (final tool in tools)
                    FluentSubTabItem(
                      id: tool.id,
                      label: tool.label(l10n),
                      icon: tool.icon,
                    ),
                ],
                trailing: ListenableBuilder(
                  listenable: _filePool,
                  builder: (context, _) {
                    final count = _filePool.length;
                    return FluentTooltip(
                      message: _filePoolOpen
                          ? l10n.toolboxFilePoolCloseTooltip
                          : l10n.toolboxFilePoolOpenTooltip,
                      child: SizedBox(
                        height: 26,
                        child: FluentInteraction(
                          key: const ValueKey('toolbox-file-pool-toggle'),
                          semanticsButton: true,
                          selected: _filePoolOpen,
                          variant: FluentInteractionVariant.standard,
                          borderRadius: FluentRadius.mdBorder,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          onTap: () =>
                              setState(() => _filePoolOpen = !_filePoolOpen),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                FluentAppIcons.folder,
                                size: 14,
                                color: _filePoolOpen
                                    ? tokens.accentPrimary
                                    : tokens.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                count > 0
                                    ? l10n.toolboxFilePoolCount(count)
                                    : l10n.toolboxFilePoolTitle,
                                style: fluentText(
                                  size: FluentFontSizes.bodySm,
                                  weight: FontWeight.w500,
                                  color: _filePoolOpen
                                      ? tokens.accentPrimary
                                      : tokens.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    // 主工具区：占满全部区域，悬浮文件面板开关不改变其尺寸
                    Positioned.fill(
                      child: PageModuleHost(
                        activeIndex: _selectedIndex,
                        itemCount: tools.length,
                        itemKeyBuilder: (index) => ValueKey(tools[index].id),
                        itemBuilder: (context, index) => Padding(
                          padding: const EdgeInsets.all(FluentSpacing.s12),
                          child: tools[index].builder(context),
                        ),
                      ),
                    ),

                    // 右侧悬浮文件列表面板（浮层覆盖，不挤压工具区）
                    if (_filePoolOpen)
                      Positioned(
                        top: 8,
                        right: 8,
                        bottom: 8,
                        width: 296,
                        child: ToolboxFilePoolDrawer(
                          activeToolId: active.id,
                          activeToolTitle: activeTitle,
                          onOpenEntry: _handleOpenPoolEntry,
                          onClose: () => setState(() => _filePoolOpen = false),
                        ),
                      ),

                    // 工具箱全局拖拽蒙层
                    if (_dragging)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Container(
                            color: tokens.accentSubtle,
                            alignment: Alignment.center,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 32,
                                vertical: 18,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.bgElevated,
                                borderRadius: FluentRadius.overlayBorder,
                                border: Border.all(
                                  color: tokens.accentPrimary,
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: tokens.shadowColor,
                                    blurRadius: 14,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    FluentAppIcons.cloudUpload,
                                    size: 46,
                                    color: tokens.accentPrimary,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    l10n.toolboxFilePoolDropBanner(activeTitle),
                                    style: fluentText(
                                      size: FluentFontSizes.headingSm,
                                      weight: FontWeight.w600,
                                      color: tokens.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    l10n.toolboxFilePoolIsolationHint,
                                    style: fluentText(
                                      size: FluentFontSizes.bodySm,
                                      color: tokens.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
