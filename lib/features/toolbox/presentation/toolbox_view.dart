import 'package:desktop_drop/desktop_drop.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../shared/design_system/widgets/ds_toast.dart';
import '../../../shared/design_system/widgets/ds_widgets.dart';
import '../../../shared/workbench/status_bar_service.dart';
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
      final count = result.rejectedPaths.length;
      showDsToast(
        result.importedCount > 0
            ? '已收入右侧文件列表；另有 $count 个文件不适用于「${active.title}」'
            : '已收入右侧文件列表；「${active.title}」不支持所拖入的文件格式',
        kind: DsToastKind.warning,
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
      showDsToast(
        '「${entry.name}」不适用于「${active.title}」',
        kind: DsToastKind.warning,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tools = ToolboxToolRegistry.tools;
    final active = _activeTool;
    final tokens = context.tokens;
    final colors = Theme.of(context).colorScheme;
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
          color: tokens.bgPanel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DsSubTabBar(
                selectedIndex: _selectedIndex,
                onSelected: _selectTool,
                tabs: [
                  for (final tool in tools)
                    DsSubTabItem(label: tool.title, icon: tool.icon),
                ],
                trailing: ListenableBuilder(
                  listenable: _filePool,
                  builder: (context, _) {
                    final count = _filePool.length;
                    return Tooltip(
                      message: _filePoolOpen ? '收起悬浮文件列表' : '打开悬浮文件列表',
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          key: const ValueKey('toolbox-file-pool-toggle'),
                          borderRadius: AppRadius.mdBorder,
                          onTap: () =>
                              setState(() => _filePoolOpen = !_filePoolOpen),
                          child: Container(
                            height: 26,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: _filePoolOpen
                                  ? colors.primaryContainer.withValues(
                                      alpha: 0.7,
                                    )
                                  : tokens.bgSidebar,
                              borderRadius: AppRadius.mdBorder,
                              border: Border.all(
                                color: _filePoolOpen
                                    ? colors.primary.withValues(alpha: 0.5)
                                    : tokens.borderSubtle,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.folder_copy_outlined,
                                  size: 14,
                                  color: _filePoolOpen
                                      ? colors.onPrimaryContainer
                                      : tokens.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  count > 0 ? '文件列表 ($count)' : '文件列表',
                                  style: TextStyle(
                                    fontSize: TraeWorkFontSizes.bodySm,
                                    fontWeight: FontWeight.w500,
                                    color: _filePoolOpen
                                        ? colors.onPrimaryContainer
                                        : tokens.textPrimary,
                                  ),
                                ),
                              ],
                            ),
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
                      child: IndexedStack(
                        index: _selectedIndex,
                        children: [
                          for (final tool in tools)
                            Padding(
                              padding: const EdgeInsets.all(AppSpacing.s12),
                              child: tool.builder(context),
                            ),
                        ],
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
                          activeToolTitle: active.title,
                          onOpenEntry: _handleOpenPoolEntry,
                          onClose: () => setState(() => _filePoolOpen = false),
                        ),
                      ),

                    // 工具箱全局拖拽蒙层
                    if (_dragging)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Container(
                            color: colors.primaryContainer.withValues(
                              alpha: 0.16,
                            ),
                            alignment: Alignment.center,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 32,
                                vertical: 18,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: [
                                  BoxShadow(
                                    color: colors.shadow.withValues(
                                      alpha: 0.18,
                                    ),
                                    blurRadius: 14,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.cloud_upload_outlined,
                                    size: 46,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    '松开以收入文件列表并载入「${active.title}」',
                                    style: const TextStyle(
                                      fontSize: TraeWorkFontSizes.headingSm,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '各工具工作区彼此隔离，可在右侧文件列表中双击复用',
                                    style: TextStyle(
                                      fontSize: TraeWorkFontSizes.bodySm,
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
