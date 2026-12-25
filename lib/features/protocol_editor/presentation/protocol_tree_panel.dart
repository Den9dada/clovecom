import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import 'package:clovecom_core/features/protocol_editor/application/project_defaults.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';
import '../protocol_editor.dart';

/// 左侧协议树：协议为一级节点，消息类型为二级节点（纯 Fluent 2）。
class ProtocolTreePanel extends StatelessWidget {
  const ProtocolTreePanel({
    super.key,
    required this.library,
    required this.selectedProtocolId,
    required this.onSelectProtocol,
    required this.onDeleteProtocol,
    required this.collapsedProtocols,
    required this.onToggle,
    required this.onImport,
    required this.onExport,
  });

  final ProtocolLibrary library;
  final String? selectedProtocolId;
  final ValueChanged<String> onSelectProtocol;
  final Future<void> Function(ProtocolDraft) onDeleteProtocol;
  final Set<String> collapsedProtocols;
  final ValueChanged<String> onToggle;
  final VoidCallback? onImport;
  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) {
    final drafts = library.protocolDrafts;
    final width = Responsive.densityOf(context) == AppLayoutDensity.compact
        ? 220.0
        : 260.0;
    final tokens = context.tokens;
    return Container(
      key: const ValueKey('protocol-tree-panel'),
      width: width,
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(right: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '协议列表',
                    style: fluentText(
                      size: FluentFontSizes.bodyCompact,
                      weight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                FluentButton(
                  label: '新建协议',
                  icon: FluentAppIcons.add,
                  size: FluentButtonSize.sm,
                  onPressed: () => _showCreateDialog(context),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: FluentButton(
                    key: const ValueKey('protocol-import'),
                    label: '导入协议',
                    icon: FluentAppIcons.upload,
                    size: FluentButtonSize.sm,
                    onPressed: onImport,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FluentButton(
                    key: const ValueKey('protocol-export'),
                    label: '导出协议',
                    icon: FluentAppIcons.download,
                    size: FluentButtonSize.sm,
                    onPressed: onExport,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                if (drafts.isEmpty)
                  const FluentEmptyState(
                    icon: FluentAppIcons.schema,
                    title: '暂无协议',
                    description: '点击上方“新建协议”或“导入协议”开始编辑',
                  ),
                for (final draft in drafts) ...[
                  _ProtocolListItem(
                    draft: draft,
                    active: selectedProtocolId == draft.id,
                    referenced: library.isReferenced(draft.id),
                    expanded: !collapsedProtocols.contains(draft.id),
                    onToggle: () => onToggle(draft.id),
                    onTap: () => onSelectProtocol(draft.id),
                    onDelete: () => onDeleteProtocol(draft),
                    onRename: () => _showRenameDialog(context, draft),
                  ),
                  if (!collapsedProtocols.contains(draft.id))
                    for (var i = 0; i < draft.messageCount; i++)
                      FluentListItem(
                        key: ValueKey('protocol-message-${draft.id}-$i'),
                        selected:
                            selectedProtocolId == draft.id &&
                            draft.selectedMessageIndex == i,
                        onTap: () {
                          draft.selectMessage(i);
                          onSelectProtocol(draft.id);
                        },
                        margin: const EdgeInsets.only(
                          left: 20,
                          top: 1,
                          bottom: 1,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            const Icon(FluentAppIcons.childArrow, size: 13),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                draft.messageName(i),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: 4),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showCreateDialog(BuildContext context) {
    final initialName = nextDraftName(
      '新建协议',
      library.protocolDrafts.map((d) => d.values['name'] as String),
    );
    showFluentDialog<void>(
      context: context,
      builder: (_) => FluentNameDialog(
        emptyMessage: '请输入协议名称',
        title: '新建协议',
        initialName: initialName,
        onConfirm: (name) {
          final draft = library.createProtocol(name);
          onSelectProtocol(draft.id);
        },
      ),
    );
  }

  void _showRenameDialog(BuildContext context, ProtocolDraft draft) {
    showFluentDialog<void>(
      context: context,
      builder: (_) => FluentNameDialog(
        emptyMessage: '请输入协议名称',
        title: '重命名协议',
        initialName: draft.values['name'] as String? ?? '',
        onConfirm: (name) => draft.set('name', name),
      ),
    );
  }
}

class _ProtocolListItem extends StatelessWidget {
  const _ProtocolListItem({
    required this.draft,
    required this.active,
    required this.referenced,
    required this.expanded,
    required this.onToggle,
    required this.onTap,
    required this.onDelete,
    required this.onRename,
  });

  final ProtocolDraft draft;
  final bool active;
  final bool referenced;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return FluentListDeleteMenu(
      onDelete: onDelete,
      child: FluentListItem(
        key: ValueKey('protocol-node-${draft.id}'),
        selected: active,
        onTap: onTap,
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: [
            FluentButton.icon(
              key: ValueKey('protocol-node-toggle-${draft.id}'),
              icon: expanded
                  ? FluentAppIcons.chevronDown
                  : FluentAppIcons.chevronRight,
              tooltip: expanded ? '折叠消息列表' : '展开消息列表',
              size: FluentButtonSize.sm,
              onPressed: onToggle,
            ),
            Icon(
              draft.isDirty ? FluentAppIcons.circle : FluentAppIcons.fileText,
              size: draft.isDirty ? 8 : 15,
              color: draft.isDirty
                  ? tokens.statusWarning
                  : active
                  ? tokens.accentPrimary
                  : tokens.textSecondary,
            ),
            const SizedBox(width: FluentSpacing.s8),
            Expanded(
              child: Text(
                draft.values['name'] as String? ?? draft.id,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: fluentText(
                  size: FluentFontSizes.bodyMd,
                  color: tokens.textPrimary,
                  weight: active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            if (referenced)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: FluentTag(
                  label: '已引用',
                  variant: FluentTagVariant.warning,
                ),
              ),
            FluentButton.icon(
              icon: FluentAppIcons.edit,
              tooltip: '重命名',
              size: FluentButtonSize.sm,
              onPressed: onRename,
            ),
          ],
        ),
      ),
    );
  }
}
