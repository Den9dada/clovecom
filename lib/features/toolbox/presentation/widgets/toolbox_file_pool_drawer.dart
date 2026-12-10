import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../shared/design_system/desktop_theme.dart';
import '../../../../shared/design_system/theme/app_design_tokens.dart';
import '../../application/toolbox_file_pool.dart';

/// 工具箱右侧悬浮文件列表面板（浮层展示，打开/关闭不改变下方工具区尺寸）。
///
/// 交互约定：
/// - 双击列表项（或点击载入图标）仅将兼容文件载入当前激活的工具页；
/// - 面板内「添加」仅将文件收入列表，不自动推入任何工具页。
class ToolboxFilePoolDrawer extends StatefulWidget {
  const ToolboxFilePoolDrawer({
    super.key,
    required this.activeToolId,
    required this.activeToolTitle,
    required this.onOpenEntry,
    required this.onClose,
  });

  final String activeToolId;
  final String activeToolTitle;
  final Future<void> Function(ToolboxFilePoolEntry entry) onOpenEntry;
  final VoidCallback onClose;

  @override
  State<ToolboxFilePoolDrawer> createState() => _ToolboxFilePoolDrawerState();
}

class _ToolboxFilePoolDrawerState extends State<ToolboxFilePoolDrawer> {
  final TextEditingController _filterController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  Future<void> _pickFiles(ToolboxFilePool pool) async {
    final paths = await FileDialogs.openPaths(allowMultiple: true);
    if (paths.isEmpty) return;
    pool.addPaths(paths);
  }

  @override
  Widget build(BuildContext context) {
    final pool = context.watch<ToolboxFilePool>();
    final tokens = context.tokens;
    final colors = Theme.of(context).colorScheme;
    final q = _query.trim().toLowerCase();
    final filtered = [
      for (final entry in pool.entries)
        if (q.isEmpty ||
            entry.name.toLowerCase().contains(q) ||
            entry.path.toLowerCase().contains(q))
          entry,
    ];

    return Material(
      key: const ValueKey('toolbox-file-pool-drawer'),
      color: tokens.bgSidebar,
      elevation: 10,
      shadowColor: colors.shadow.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lgBorder,
        side: BorderSide(color: tokens.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 标题栏
          Container(
            height: 36,
            padding: const EdgeInsets.only(left: 12, right: 6),
            decoration: BoxDecoration(
              color: tokens.bgPanel,
              border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.folder_copy_outlined,
                  size: 15,
                  color: tokens.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '文件列表 (${pool.length})',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: TraeWorkFontSizes.bodyMd,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('toolbox-file-pool-add'),
                  tooltip: '添加文件到列表',
                  iconSize: 16,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 26,
                    height: 26,
                  ),
                  onPressed: () => _pickFiles(pool),
                  icon: const Icon(Icons.add),
                ),
                IconButton(
                  key: const ValueKey('toolbox-file-pool-clear'),
                  tooltip: '清空文件列表',
                  iconSize: 15,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 26,
                    height: 26,
                  ),
                  onPressed: pool.isEmpty ? null : pool.clear,
                  icon: const Icon(Icons.delete_sweep_outlined),
                ),
                IconButton(
                  key: const ValueKey('toolbox-file-pool-close'),
                  tooltip: '收起文件列表',
                  iconSize: 16,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 26,
                    height: 26,
                  ),
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),

          // 当前目标工具提示条
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: tokens.bgPanel.withValues(alpha: 0.6),
              border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
            ),
            child: Text(
              '双击载入当前页：${widget.activeToolTitle}',
              style: TextStyle(
                fontSize: TraeWorkFontSizes.bodyXs,
                color: tokens.textMuted,
              ),
            ),
          ),

          // 筛选框
          if (pool.length > 4)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: TextField(
                controller: _filterController,
                onChanged: (v) => setState(() => _query = v),
                style: const TextStyle(fontSize: TraeWorkFontSizes.bodySm),
                decoration: InputDecoration(
                  hintText: '筛选文件名或路径...',
                  prefixIcon: const Icon(Icons.search, size: 15),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 30,
                    minHeight: 28,
                  ),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          iconSize: 14,
                          padding: EdgeInsets.zero,
                          onPressed: () {
                            _filterController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close),
                        ),
                ),
              ),
            ),

          // 文件条目列表
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.drive_file_move_outlined,
                            size: 32,
                            color: tokens.textMuted.withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            pool.isEmpty ? '拖入任意文件到此页，或点击右上角 + 添加' : '无匹配文件',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: TraeWorkFontSizes.bodySm,
                              color: tokens.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (context, index) {
                      final entry = filtered[index];
                      final supported = pool.supportsForTool(
                        widget.activeToolId,
                        entry.path,
                      );
                      return _FilePoolItemTile(
                        entry: entry,
                        supported: supported,
                        activeToolTitle: widget.activeToolTitle,
                        onOpen: () => widget.onOpenEntry(entry),
                        onRemove: () => pool.removePath(entry.path),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _FilePoolItemTile extends StatelessWidget {
  const _FilePoolItemTile({
    required this.entry,
    required this.supported,
    required this.activeToolTitle,
    required this.onOpen,
    required this.onRemove,
  });

  final ToolboxFilePoolEntry entry;
  final bool supported;
  final String activeToolTitle;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final colors = Theme.of(context).colorScheme;
    final extLabel = entry.extension.isEmpty
        ? 'FILE'
        : entry.extension.substring(1).toUpperCase();

    return Tooltip(
      message: supported
          ? '${entry.path}\n双击载入「$activeToolTitle」'
          : '${entry.path}\n当前页「$activeToolTitle」不支持此扩展名',
      waitDuration: const Duration(milliseconds: 500),
      child: Material(
        color: supported
            ? tokens.bgPanel
            : tokens.bgPanel.withValues(alpha: 0.45),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.mdBorder,
          side: BorderSide(
            color: supported
                ? tokens.borderSubtle
                : tokens.borderSubtle.withValues(alpha: 0.5),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('toolbox-file-pool-item-${entry.name}'),
          onTap: () {},
          onDoubleTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: supported
                        ? colors.primaryContainer.withValues(alpha: 0.55)
                        : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    extLabel,
                    style: TextStyle(
                      fontFamily: DesktopTokens.monoFamily,
                      fontSize: TraeWorkFontSizes.bodyXs,
                      fontWeight: FontWeight.w600,
                      color: supported
                          ? colors.onPrimaryContainer
                          : tokens.textMuted,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        entry.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: TraeWorkFontSizes.bodySm,
                          fontWeight: FontWeight.w500,
                          color: supported
                              ? tokens.textPrimary
                              : tokens.textMuted,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        supported ? entry.formattedSize : '${entry.formattedSize} · 不适用',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: TraeWorkFontSizes.bodyXs,
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '载入到「$activeToolTitle」',
                  iconSize: 15,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 24,
                    height: 24,
                  ),
                  onPressed: onOpen,
                  icon: Icon(
                    Icons.input_rounded,
                    color: supported ? colors.primary : tokens.textMuted,
                  ),
                ),
                IconButton(
                  tooltip: '从列表移除',
                  iconSize: 14,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 22,
                    height: 22,
                  ),
                  onPressed: onRemove,
                  icon: Icon(Icons.close, color: tokens.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
