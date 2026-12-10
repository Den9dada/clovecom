import 'package:material_ui/material_ui.dart';

import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../shared/design_system/widgets/ds_widgets.dart';
import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import '../protocol_editor.dart';

class ProtocolFrameStructure extends StatelessWidget {
  const ProtocolFrameStructure({
    super.key,
    required this.draft,
    required this.selectedIndex,
    required this.onSelect,
  });

  final ProtocolDraft draft;
  final int? selectedIndex;
  final ValueChanged<int?> onSelect;

  @override
  Widget build(BuildContext context) {
    if (draft.fieldCount == 0) {
      return _empty('从左侧字段库点击添加字段');
    }
    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.all(TraeWorkSpacers.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '字段结构（${draft.fieldCount}）',
                style: traeworkText(
                  size: TraeWorkFontSizes.bodySm,
                  weight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              DsButton(
                label: '添加字段',
                icon: Icons.add,
                size: DsButtonSize.sm,
                variant: DsButtonVariant.secondary,
                onPressed: () {
                  var i = 1;
                  while (true) {
                    final name = 'field_$i';
                    final exists = (draft.values['fields'] as List<dynamic>)
                        .any(
                          (f) => (f as Map<String, dynamic>)['name'] == name,
                        );
                    if (!exists) {
                      draft.addField(ProtocolField(name: name, size: 1));
                      return;
                    }
                    i++;
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: TraeWorkSpacers.s8),
          Expanded(
            child: ReorderableListView.builder(
              // 为滚动条预留独立空间，避免遮住字段行右侧的操作按钮。
              padding: const EdgeInsets.only(right: 16),
              // 拖动浮层只绘制快照，避免把带 Tooltip 的交互组件迁入 Overlay。
              proxyDecorator: (child, index, animation) => Material(
                elevation: 6,
                borderRadius: AppRadius.lgBorder,
                color: context.tokens.accentSubtle,
                child: SizedBox(
                  height: 50,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        const Icon(Icons.drag_indicator, size: 18),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            '${draft.field(index)['name']}',
                            style: traeworkText(size: TraeWorkFontSizes.bodyMd),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              buildDefaultDragHandles: false,
              onReorderItem: (oldIndex, newIndex) {
                draft.moveField(oldIndex, newIndex);
                onSelect(newIndex);
              },
              itemCount: draft.fieldCount,
              itemBuilder: (context, index) {
                final field = draft.field(index);
                final offset = draft.tryByteOffset(index);
                final active = index == selectedIndex;
                final coverage = draft.coverageOf(index);
                final highlighted =
                    coverage != null &&
                    selectedIndex != null &&
                    draft.field(selectedIndex!)['name'] == coverage.lengthField;
                final coverageError = coverage == null
                    ? null
                    : draft
                          .coverageEditor(coverage.lengthField)
                          .issues
                          .firstOrNull;
                final colorIndex = coverage == null
                    ? 0
                    : draft.lengthCoverages.indexWhere(
                        (r) => r.lengthField == coverage.lengthField,
                      );
                final tokens = context.tokens;
                return _FieldRow(
                  key: ObjectKey(draft.fieldIdentity(index)),
                  dragHandle: ReorderableDragStartListener(
                    index: index,
                    child: const Tooltip(
                      message: '拖拽调整字段顺序',
                      child: MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        child: ColoredBox(
                          color: Colors.transparent,
                          child: SizedBox(
                            width: 32,
                            height: 32,
                            child: Icon(Icons.drag_indicator, size: 18),
                          ),
                        ),
                      ),
                    ),
                  ),
                  offset: offset,
                  field: field,
                  active: active,
                  covered: coverage != null,
                  coverageFormula: coverage?.derivedField == field['name']
                      ? draft.lengthFormula(coverage!)
                      : null,
                  coverageColor: coverageError != null
                      ? tokens.statusError
                      : tokens.dataColorAt(colorIndex),
                  coverageHighlighted: highlighted,
                  canMoveUp: index > 0,
                  canMoveDown: index < draft.fieldCount - 1,
                  onTap: () => onSelect(active ? null : index),
                  onMoveUp: () {
                    draft.moveField(index, index - 1);
                    onSelect(index - 1);
                  },
                  onMoveDown: () {
                    draft.moveField(index, index + 1);
                    onSelect(index + 1);
                  },
                  onDelete: () {
                    draft.removeField(index);
                    if (index == selectedIndex) {
                      onSelect(null);
                    } else if (selectedIndex != null &&
                        index < selectedIndex!) {
                      onSelect(selectedIndex! - 1);
                    }
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    super.key,
    required this.dragHandle,
    required this.offset,
    required this.field,
    required this.active,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onTap,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onDelete,
    this.covered = false,
    this.coverageFormula,
    required this.coverageColor,
    this.coverageHighlighted = false,
  });

  final int? offset;
  final Widget dragHandle;
  final Map<String, dynamic> field;
  final bool active;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onTap;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onDelete;
  final bool covered;
  final String? coverageFormula;
  final Color coverageColor;
  final bool coverageHighlighted;

  @override
  Widget build(BuildContext context) {
    final name = field['name'] as String;
    final size = int.tryParse('${field['size']}');
    final sample = field['sampleValue'] as String? ?? '';
    final type = field['type'] == 'bytes'
        ? 'bytes'
        : field['type'] == 'float'
        ? (size == 8 ? 'double' : 'float')
        : '${field['type'] == 'sint' ? 'i' : 'u'}${size == null ? '?' : size * 8}';
    return DsInteraction(
      selected: active,
      selectionBorderOnly: true,
      onTap: onTap,
      child: Container(
        height: coverageFormula == null ? 50 : 70,
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(
          horizontal: TraeWorkSpacers.s10,
          vertical: TraeWorkSpacers.s8,
        ),

        child: Row(
          children: [
            dragHandle,
            SizedBox(
              width: 50,
              child: Text(
                offset == null
                    ? '—'
                    : '0x${offset!.toRadixString(16).padLeft(2, '0').toUpperCase()}',
                style: traeworkMono(
                  size: TraeWorkFontSizes.bodySm,
                  color: context.tokens.textMuted,
                ),
              ),
            ),
            const SizedBox(width: TraeWorkSpacers.s12),
            SizedBox(
              width: 72,
              child: DsTag(label: type, variant: DsTagVariant.neutral),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    key: const ValueKey('protocol-field-name-highlight'),
                    padding: !covered
                        ? EdgeInsets.zero
                        : const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                    decoration: !covered
                        ? null
                        : BoxDecoration(
                            color: coverageColor.withValues(
                              alpha: coverageHighlighted ? 0.16 : 0.07,
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                    child: Text(
                      name,
                      style: traeworkText(
                        size: TraeWorkFontSizes.bodyMd,
                        weight: FontWeight.w500,
                        color: context.tokens.textPrimary,
                      ),
                    ),
                  ),
                  if (coverageFormula != null)
                    Tooltip(
                      message: coverageFormula!,
                      child: Text(
                        coverageFormula!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: traeworkText(
                          size: TraeWorkFontSizes.bodyXs,
                          color: coverageColor,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: TraeWorkSpacers.s12),
            SizedBox(
              width: 100,
              child: Text(
                sample.isEmpty ? '—' : sample,
                style: traeworkMono(
                  size: TraeWorkFontSizes.bodySm,
                  color: context.tokens.textSecondary,
                ),
              ),
            ),
            _action(Icons.arrow_upward, '上移', canMoveUp ? onMoveUp : null),
            _action(
              Icons.arrow_downward,
              '下移',
              canMoveDown ? onMoveDown : null,
            ),
            _action(Icons.delete_outline, '删除', onDelete, danger: true),
          ],
        ),
      ),
    );
  }

  Widget _action(
    IconData icon,
    String tooltip,
    VoidCallback? onTap, {
    bool danger = false,
  }) {
    return DsButton.icon(
      icon: icon,
      tooltip: tooltip,
      size: DsButtonSize.sm,
      variant: danger ? DsButtonVariant.danger : DsButtonVariant.ghost,
      onPressed: onTap,
    );
  }
}

Widget _empty(String message) =>
    DsEmptyState(icon: Icons.inbox_outlined, title: message, compact: true);
