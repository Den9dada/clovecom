import 'package:material_ui/material_ui.dart';

import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../shared/design_system/widgets/ds_widgets.dart';
import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import '../protocol_editor.dart';
import '../../../shared/design_system/widgets/ds_toast.dart';
import 'protocol_binary_preview.dart';
import 'protocol_field_properties.dart';
import 'protocol_frame_structure.dart';

/// 当前消息的编辑区：帧结构/二进制 + 属性面板。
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
    return Column(
      children: [
        _MessageTypeBar(draft: draft),
        if (draft.messageCount == 0)
          const Expanded(
            child: DsEmptyState(
              icon: Icons.layers_outlined,
              title: '暂无消息类型',
              subtitle: '请点击上方“新增消息”后编辑协议字段结构',
            ),
          )
        else
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      _PanelTabs(active: panelTab, onChanged: onPanelTab),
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
                          padding: const EdgeInsets.all(AppSpacing.s12),
                          decoration: BoxDecoration(
                            color: context.tokens.bgSidebar,
                            border: Border(
                              top: BorderSide(
                                color: context.tokens.borderSubtle,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '二进制预览',
                                style: traeworkText(
                                  size: TraeWorkFontSizes.bodyMd,
                                  color: context.tokens.textSecondary,
                                  weight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.s8),
                              Expanded(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: SelectableText(
                                    draft.sampleHex,
                                    style: traeworkMono(
                                      size: TraeWorkFontSizes.bodyMd,
                                      color: context.tokens.code.plain,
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

/// 消息类型切换不保存草稿；所有消息随整份协议统一保存。
class _MessageTypeBar extends StatelessWidget {
  const _MessageTypeBar({required this.draft});
  final ProtocolDraft draft;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.tokens.borderSubtle)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            '消息类型：${draft.selectedMessageName}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        DsButton(
          label: '新增消息',
          size: DsButtonSize.sm,
          variant: DsButtonVariant.secondary,
          onPressed: draft.addMessage,
        ),
        const SizedBox(width: 8),
        DsButton(
          label: '复制消息',
          size: DsButtonSize.sm,
          variant: DsButtonVariant.secondary,
          onPressed: draft.messageCount == 0
              ? null
              : () => draft.addMessage(copySelected: true),
        ),
        DsButton.icon(
          icon: Icons.edit_outlined,
          tooltip: '重命名消息类型',
          onPressed: draft.messageCount == 0
              ? null
              : () => showDialog<void>(
                  context: context,
                  builder: (_) => DsNameDialog(
                    title: '重命名消息类型',
                    emptyMessage: '请输入消息类型名称',
                    initialName: draft.selectedMessageName,
                    onConfirm: draft.renameMessage,
                  ),
                ),
        ),
        DsButton.icon(
          icon: Icons.delete_outline,
          tooltip: '删除消息类型',
          onPressed: draft.messageCount == 0
              ? null
              : () => showDialog<void>(
                  context: context,
                  builder: (dialogContext) => DsDialog(
                    title: const Text('删除消息类型'),
                    content: Text(
                      '确认删除“${draft.selectedMessageName}”？此修改将在保存整份协议后生效。',
                    ),
                    actions: [
                      DsButton(
                        label: '取消',
                        onPressed: () => Navigator.pop(dialogContext),
                      ),
                      DsButton(
                        label: '删除',
                        variant: DsButtonVariant.danger,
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

/// 帧结构与二进制预览二级导航，复用全应用统一 [DsSubTabBar]。
class _PanelTabs extends StatelessWidget {
  const _PanelTabs({required this.active, required this.onChanged});
  final int active;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return DsSubTabBar(
      selectedIndex: active,
      onSelected: onChanged,
      backgroundColor: context.tokens.bgSidebar,
      tabs: const [
        DsSubTabItem(label: '帧结构', icon: Icons.view_list_outlined),
        DsSubTabItem(label: '二进制预览', icon: Icons.data_array_outlined),
      ],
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
    final busy = library.operation != null;
    final validation = draft.validate().firstOrNull;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(
        horizontal: TraeWorkSpacers.s12,
        vertical: TraeWorkSpacers.s8,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          DsTag(
            label: draft.isDirty ? '未保存' : '已保存',
            variant: draft.isDirty
                ? DsTagVariant.warning
                : DsTagVariant.success,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                lastError ?? validation ?? '',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: traeworkText(
                  size: TraeWorkFontSizes.bodyMd,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ),
          DsButton(
            label: '复制为副本',
            icon: Icons.copy,
            variant: DsButtonVariant.secondary,
            onPressed: busy
                ? null
                : () {
                    final newDraft = library.duplicateProtocol(
                      draft.id,
                      '${draft.values['name']} 副本',
                    );
                    onSelectProtocol(newDraft.id);
                  },
          ),
          const SizedBox(width: TraeWorkSpacers.s8),
          DsButton(
            label: '丢弃修改',
            variant: DsButtonVariant.secondary,
            onPressed: draft.isDirty && !busy ? () => draft.discard() : null,
          ),
          const SizedBox(width: TraeWorkSpacers.s8),
          DsButton(
            label: busy ? '保存中…' : '保存协议',
            icon: Icons.save,
            variant: DsButtonVariant.brand,
            onPressed: busy || validation != null
                ? null
                : () => onSaveProtocol(draft.id),
          ),
          const SizedBox(width: 8),
          DsButton(
            label: '测试解析',
            icon: Icons.play_arrow_outlined,
            variant: DsButtonVariant.brand,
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
                      showDsToast(error.toString());
                    }
                  },
          ),
          if (draft.preview != null) ...[
            const SizedBox(width: 12),
            DsTag(
              label: draft.preview!.succeeded ? '解析成功' : '解析失败',
              variant: draft.preview!.succeeded
                  ? DsTagVariant.success
                  : DsTagVariant.error,
            ),
          ],
        ],
      ),
    );
  }
}
