import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../protocol_editor.dart';
import 'protocol_binary_preview.dart';
import 'protocol_field_properties.dart';
import 'protocol_frame_structure.dart';

/// 当前消息的编辑区：帧结构/二进制 + 属性面板（纯 Fluent 2）。
class ProtocolMessageEditor extends StatelessWidget {
  const ProtocolMessageEditor({
    super.key,
    required this.library,
    required this.lastError,
    required this.onSaveProtocol,
    required this.onSelectProtocol,
    required this.draft,
    required this.panelTab,
    required this.selectedFieldIndex,
    required this.onPanelTab,
    required this.onSelectField,
  });

  final ProtocolLibrary library;
  final String? lastError;
  final Future<void> Function(String) onSaveProtocol;
  final ValueChanged<String> onSelectProtocol;
  final ProtocolDraft draft;
  final int panelTab;
  final int? selectedFieldIndex;
  final ValueChanged<int> onPanelTab;
  final ValueChanged<int?> onSelectField;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    return Column(
      children: [
        _MessageTypeBar(draft: draft),
        if (draft.messageCount == 0)
          Expanded(
            child: FluentEmptyState(
              icon: FluentAppIcons.layers,
              title: l10n.protocolNoMessageTitle,
              description: l10n.protocolNoMessageDesc,
            ),
          )
        else
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      FluentSubTabBar(
                        selectedId: panelTab == 0 ? 'frame' : 'binary',
                        onSelected: (id) => onPanelTab(id == 'frame' ? 0 : 1),
                        items: [
                          FluentSubTabItem(
                            id: 'frame',
                            label: l10n.protocolTabFrameStructure,
                            icon: FluentAppIcons.list,
                          ),
                          FluentSubTabItem(
                            id: 'binary',
                            label: l10n.protocolTabBinaryPreview,
                            icon: FluentAppIcons.dataArray,
                          ),
                        ],
                      ),
                      Expanded(
                        child: panelTab == 0
                            ? ProtocolFrameStructure(
                                draft: draft,
                                selectedIndex: selectedFieldIndex,
                                onSelect: onSelectField,
                              )
                            : ProtocolBinaryPreview(draft: draft),
                      ),
                      if (panelTab == 0)
                        Container(
                          width: double.infinity,
                          height: 78,
                          padding: const EdgeInsets.all(FluentSpacing.s12),
                          decoration: BoxDecoration(
                            color: tokens.bgSidebar,
                            border: Border(
                              top: BorderSide(color: tokens.borderSubtle),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.protocolTabBinaryPreview,
                                style: fluentText(
                                  size: FluentFontSizes.bodyMd,
                                  color: tokens.textSecondary,
                                  weight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: FluentSpacing.s8),
                              Expanded(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: FluentSelectableText(
                                    localizeCoreText(l10n, draft.sampleHex),
                                    style: fluentMono(
                                      size: FluentFontSizes.bodyMd,
                                      color: tokens.code.plain,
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
                ProtocolFieldProperties(
                  draft: draft,
                  selectedIndex: selectedFieldIndex,
                ),
              ],
            ),
          ),
        _EditorFooter(
          library: library,
          lastError: lastError,
          onSaveProtocol: onSaveProtocol,
          onSelectProtocol: onSelectProtocol,
          draft: draft,
        ),
      ],
    );
  }
}

class _MessageTypeBar extends StatelessWidget {
  const _MessageTypeBar({required this.draft});
  final ProtocolDraft draft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.tokens.borderSubtle)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.protocolMessageTypeLabel(
                localizeProtocolMessageName(l10n, draft.selectedMessageName),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          FluentButton(
            label: l10n.protocolAddMessage,
            size: FluentButtonSize.sm,
            onPressed: draft.addMessage,
          ),
          const SizedBox(width: 8),
          FluentButton(
            label: l10n.protocolCopyMessage,
            size: FluentButtonSize.sm,
            onPressed: draft.messageCount == 0
                ? null
                : () => draft.addMessage(copySelected: true),
          ),
          const SizedBox(width: 4),
          FluentButton.icon(
            icon: FluentAppIcons.edit,
            tooltip: l10n.protocolRenameMessageTitle,
            onPressed: draft.messageCount == 0
                ? null
                : () => showFluentDialog<void>(
                    context: context,
                    builder: (_) => FluentNameDialog(
                      title: l10n.protocolRenameMessageTitle,
                      emptyMessage: l10n.protocolMessageNameRequired,
                      initialName: draft.selectedMessageName,
                      onConfirm: draft.renameMessage,
                    ),
                  ),
          ),
          FluentButton.icon(
            icon: FluentAppIcons.delete,
            tooltip: l10n.protocolDeleteMessageTitle,
            onPressed: draft.messageCount == 0
                ? null
                : () => showFluentDialog<void>(
                    context: context,
                    builder: (dialogContext) => FluentDialog(
                      title: Text(l10n.protocolDeleteMessageTitle),
                      content: Text(
                        l10n.protocolDeleteMessageConfirm(
                          draft.selectedMessageName,
                        ),
                      ),
                      actions: [
                        FluentButton(
                          label: l10n.commonCancel,
                          onPressed: () => Navigator.pop(dialogContext),
                        ),
                        FluentButton(
                          label: l10n.commonDelete,
                          variant: FluentButtonVariant.danger,
                          onPressed: () {
                            Navigator.pop(dialogContext);
                            draft.removeMessage();
                          },
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _EditorFooter extends StatelessWidget {
  const _EditorFooter({
    required this.library,
    required this.lastError,
    required this.onSaveProtocol,
    required this.onSelectProtocol,
    required this.draft,
  });

  final ProtocolLibrary library;
  final String? lastError;
  final Future<void> Function(String) onSaveProtocol;
  final ValueChanged<String> onSelectProtocol;
  final ProtocolDraft draft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final busy = library.operation != null;
    final validation = draft.validate().firstOrNull;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(
        horizontal: FluentSpacing.s12,
        vertical: FluentSpacing.s8,
      ),
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(top: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Row(
        children: [
          FluentTag(
            label: draft.isDirty
                ? l10n.protocolStatusUnsaved
                : l10n.protocolStatusSaved,
            variant: draft.isDirty
                ? FluentTagVariant.warning
                : FluentTagVariant.success,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                localizeCoreText(l10n, lastError ?? validation ?? ''),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: fluentText(
                  size: FluentFontSizes.bodyMd,
                  color: tokens.statusError,
                ),
              ),
            ),
          ),
          FluentButton(
            label: l10n.protocolDuplicateButton,
            icon: FluentAppIcons.copy,
            onPressed: busy
                ? null
                : () {
                    final newDraft = library.duplicateProtocol(
                      draft.id,
                      l10n.protocolDuplicateSuffix('${draft.values['name']}'),
                    );
                    onSelectProtocol(newDraft.id);
                  },
          ),
          const SizedBox(width: FluentSpacing.s8),
          FluentButton(
            label: l10n.protocolDiscardChanges,
            onPressed: draft.isDirty && !busy ? () => draft.discard() : null,
          ),
          const SizedBox(width: FluentSpacing.s8),
          FluentButton(
            label: busy ? l10n.protocolSaving : l10n.protocolSaveButton,
            icon: FluentAppIcons.save,
            variant: FluentButtonVariant.accent,
            onPressed: busy || validation != null
                ? null
                : () => onSaveProtocol(draft.id),
          ),
          const SizedBox(width: 8),
          FluentButton(
            label: l10n.protocolTestParse,
            icon: FluentAppIcons.play,
            variant: FluentButtonVariant.accent,
            onPressed:
                (draft.testSelectedOnly
                    ? draft.validateSelected().isNotEmpty
                    : validation != null)
                ? null
                : () {
                    try {
                      draft.testHex(
                        draft.inputHex.isEmpty
                            ? draft.generateSampleHex()
                            : draft.inputHex,
                        selectedOnly: draft.testSelectedOnly,
                      );
                    } catch (error) {
                      showFluentToast(
                        localizeCoreError(context, error),
                        kind: FluentToastKind.error,
                      );
                    }
                  },
          ),
          if (draft.preview != null) ...[
            const SizedBox(width: 12),
            FluentTag(
              label: draft.preview!.succeeded
                  ? l10n.protocolParseSucceeded
                  : l10n.protocolParseFailed,
              variant: draft.preview!.succeeded
                  ? FluentTagVariant.success
                  : FluentTagVariant.error,
            ),
          ],
        ],
      ),
    );
  }
}
