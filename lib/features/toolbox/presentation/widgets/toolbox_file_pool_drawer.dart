import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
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
    final tokens = context.fluentTokens;
    final q = _query.trim().toLowerCase();
    final filtered = [
      for (final entry in pool.entries)
        if (q.isEmpty ||
            entry.name.toLowerCase().contains(q) ||
            entry.path.toLowerCase().contains(q))
          entry,
    ];

    return Container(
      key: const ValueKey('toolbox-file-pool-drawer'),
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        borderRadius: FluentRadius.overlayBorder,
        border: Border.all(color: tokens.borderSubtle),
        boxShadow: [
          BoxShadow(
            color: tokens.shadowColor,
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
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
                  FluentAppIcons.folder,
                  size: 15,
                  color: tokens.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.l10n.toolboxFilePoolCount(pool.length),
                    overflow: TextOverflow.ellipsis,
                    style: fluentText(
                      size: FluentFontSizes.bodyMd,
                      weight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                FluentButton.icon(
                  key: const ValueKey('toolbox-file-pool-add'),
                  tooltip: context.l10n.toolboxFilePoolAddTooltip,
                  size: FluentButtonSize.sm,
                  onPressed: () => _pickFiles(pool),
                  icon: FluentAppIcons.add,
                ),
                FluentButton.icon(
                  key: const ValueKey('toolbox-file-pool-clear'),
                  tooltip: context.l10n.toolboxFilePoolClearTooltip,
                  size: FluentButtonSize.sm,
                  onPressed: pool.isEmpty ? null : pool.clear,
                  icon: FluentAppIcons.deleteSweep,
                ),
                FluentButton.icon(
                  key: const ValueKey('toolbox-file-pool-close'),
                  tooltip: context.l10n.toolboxFilePoolCollapseTooltip,
                  size: FluentButtonSize.sm,
                  onPressed: widget.onClose,
                  icon: FluentAppIcons.close,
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
              context.l10n.toolboxFilePoolHint(widget.activeToolTitle),
              style: fluentText(
                size: FluentFontSizes.bodyXs,
                color: tokens.textMuted,
              ),
            ),
          ),

          // 筛选框
          if (pool.length > 4)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: FluentTextBox(
                controller: _filterController,
                onChanged: (v) => setState(() => _query = v),
                height: 28,
                fontSize: FluentFontSizes.bodySm,
                placeholder: context.l10n.toolboxFilePoolFilterPlaceholder,
                prefix: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(
                    FluentAppIcons.search,
                    size: 14,
                    color: tokens.textSecondary,
                  ),
                ),
                suffix: _query.isEmpty
                    ? null
                    : FluentButton.icon(
                        size: FluentButtonSize.sm,
                        icon: FluentAppIcons.close,
                        onPressed: () {
                          _filterController.clear();
                          setState(() => _query = '');
                        },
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
                            FluentAppIcons.folderOpen,
                            size: 32,
                            color: tokens.textMuted.withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            pool.isEmpty
                                ? context.l10n.toolboxFilePoolEmpty
                                : context.l10n.toolboxFilePoolNoMatch,
                            textAlign: TextAlign.center,
                            style: fluentText(
                              size: FluentFontSizes.bodySm,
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
    final tokens = context.fluentTokens;
    final extLabel = entry.extension.isEmpty
        ? 'FILE'
        : entry.extension.substring(1).toUpperCase();

    return FluentTooltip(
      message: supported
          ? context.l10n.toolboxFileEntryLoadTooltip(
              entry.path,
              activeToolTitle,
            )
          : context.l10n.toolboxFileEntryUnsupportedTooltip(
              entry.path,
              activeToolTitle,
            ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: supported
              ? tokens.bgPanel
              : tokens.bgPanel.withValues(alpha: 0.45),
          borderRadius: FluentRadius.mdBorder,
          border: Border.all(
            color: supported
                ? tokens.borderSubtle
                : tokens.borderSubtle.withValues(alpha: 0.5),
          ),
        ),
        child: GestureDetector(
          key: ValueKey('toolbox-file-pool-item-${entry.name}'),
          behavior: HitTestBehavior.opaque,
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
                    color: supported ? tokens.accentSubtle : tokens.bgHover,
                    borderRadius: FluentRadius.smBorder,
                  ),
                  child: Text(
                    extLabel,
                    style: fluentMono(
                      size: FluentFontSizes.bodyXs,
                      weight: FontWeight.w600,
                      color: supported
                          ? tokens.accentPrimary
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
                        style: fluentText(
                          size: FluentFontSizes.bodySm,
                          weight: FontWeight.w500,
                          color: supported
                              ? tokens.textPrimary
                              : tokens.textMuted,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        supported
                            ? entry.formattedSize
                            : context.l10n.toolboxFileEntryNotApplicable(
                                entry.formattedSize,
                              ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fluentText(
                          size: FluentFontSizes.bodyXs,
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                FluentButton.icon(
                  tooltip: context.l10n.toolboxFileEntryLoadAction(
                    activeToolTitle,
                  ),
                  size: FluentButtonSize.sm,
                  onPressed: onOpen,
                  icon: FluentAppIcons.input,
                ),
                FluentButton.icon(
                  tooltip: context.l10n.toolboxFileEntryRemoveTooltip,
                  size: FluentButtonSize.sm,
                  onPressed: onRemove,
                  icon: FluentAppIcons.close,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
