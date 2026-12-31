import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import 'package:clovecom_core/features/protocol_editor/application/project_defaults.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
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
    final l10n = context.l10n;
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
                    l10n.protocolListTitle,
                    style: fluentText(
                      size: FluentFontSizes.bodyCompact,
                      weight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                FluentButton(
                  label: l10n.protocolNewButton,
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
                    label: l10n.protocolImportButton,
                    icon: FluentAppIcons.upload,
                    size: FluentButtonSize.sm,
                    onPressed: onImport,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FluentButton(
                    key: const ValueKey('protocol-export'),
                    label: l10n.protocolExportButton,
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
                  FluentEmptyState(
                    icon: FluentAppIcons.schema,
                    title: l10n.protocolEmptyTitle,
                    description: l10n.protocolTreeEmptyDesc,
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
                                localizeProtocolMessageName(
                                  l10n,
                                  draft.messageName(i),
                                ),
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
    final l10n = context.l10n;
    final initialName = nextDraftName(
      l10n.protocolNewButton,
      library.protocolDrafts.map((d) => d.values['name'] as String),
    );
    showFluentDialog<void>(
      context: context,
      builder: (_) => FluentNameDialog(
        emptyMessage: l10n.protocolNameRequired,
        title: l10n.protocolNewButton,
        initialName: initialName,
        onConfirm: (name) {
          final draft = library.createProtocol(name);
          onSelectProtocol(draft.id);
        },
      ),
    );
  }

  void _showRenameDialog(BuildContext context, ProtocolDraft draft) {
    final l10n = context.l10n;
    showFluentDialog<void>(
      context: context,
      builder: (_) => FluentNameDialog(
        emptyMessage: l10n.protocolNameRequired,
        title: l10n.protocolRenameTitle,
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
    final l10n = context.l10n;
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
              tooltip: expanded
                  ? l10n.protocolCollapseMessages
                  : l10n.protocolExpandMessages,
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
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: FluentTag(
                  label: l10n.protocolTagReferenced,
                  variant: FluentTagVariant.warning,
                ),
              ),
            FluentButton.icon(
              icon: FluentAppIcons.edit,
              tooltip: l10n.luaRenameTooltip,
              size: FluentButtonSize.sm,
              onPressed: onRename,
            ),
          ],
        ),
      ),
    );
  }
}
