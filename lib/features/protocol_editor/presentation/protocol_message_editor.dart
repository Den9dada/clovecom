import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';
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
    final tokens = context.tokens;
    return Column(
      children: [
        _MessageTypeBar(draft: draft),
        if (draft.messageCount == 0)
          const Expanded(
            child: FluentEmptyState(
              icon: FluentAppIcons.layers,
              title: '暂无消息类型',
              description: '请点击上方“新增消息”后编辑协议字段结构',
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
                        items: const [
                          FluentSubTabItem(
                            id: 'frame',
                            label: '帧结构',
                            icon: FluentAppIcons.list,
                          ),
                          FluentSubTabItem(
                            id: 'binary',
                            label: '二进制预览',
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
                                '二进制预览',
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
                                    draft.sampleHex,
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
        FluentButton(
          label: '新增消息',
          size: FluentButtonSize.sm,
          onPressed: draft.addMessage,
        ),
        const SizedBox(width: 8),
        FluentButton(
          label: '复制消息',
          size: FluentButtonSize.sm,
          onPressed: draft.messageCount == 0
              ? null
              : () => draft.addMessage(copySelected: true),
        ),
        const SizedBox(width: 4),
        FluentButton.icon(
          icon: FluentAppIcons.edit,
          tooltip: '重命名消息类型',
          onPressed: draft.messageCount == 0
              ? null
              : () => showFluentDialog<void>(
                  context: context,
                  builder: (_) => FluentNameDialog(
                    title: '重命名消息类型',
                    emptyMessage: '请输入消息类型名称',
                    initialName: draft.selectedMessageName,
                    onConfirm: draft.renameMessage,
                  ),
                ),
        ),
        FluentButton.icon(
          icon: FluentAppIcons.delete,
          tooltip: '删除消息类型',
          onPressed: draft.messageCount == 0
              ? null
              : () => showFluentDialog<void>(
                  context: context,
                  builder: (dialogContext) => FluentDialog(
                    title: const Text('删除消息类型'),
                    content: Text(
                      '确认删除“${draft.selectedMessageName}”？此修改将在保存整份协议后生效。',
                    ),
                    actions: [
                      FluentButton(
                        label: '取消',
                        onPressed: () => Navigator.pop(dialogContext),
                      ),
                      FluentButton(
                        label: '删除',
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
            label: draft.isDirty ? '未保存' : '已保存',
            variant: draft.isDirty
                ? FluentTagVariant.warning
                : FluentTagVariant.success,
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                lastError ?? validation ?? '',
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
            label: '复制为副本',
            icon: FluentAppIcons.copy,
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
          const SizedBox(width: FluentSpacing.s8),
          FluentButton(
            label: '丢弃修改',
            onPressed: draft.isDirty && !busy ? () => draft.discard() : null,
          ),
          const SizedBox(width: FluentSpacing.s8),
          FluentButton(
            label: busy ? '保存中…' : '保存协议',
            icon: FluentAppIcons.save,
            variant: FluentButtonVariant.accent,
            onPressed: busy || validation != null
                ? null
                : () => onSaveProtocol(draft.id),
          ),
          const SizedBox(width: 8),
          FluentButton(
            label: '测试解析',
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
                        error.toString(),
                        kind: FluentToastKind.error,
                      );
                    }
                  },
          ),
          if (draft.preview != null) ...[
            const SizedBox(width: 12),
            FluentTag(
              label: draft.preview!.succeeded ? '解析成功' : '解析失败',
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
