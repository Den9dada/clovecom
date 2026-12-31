import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../protocol_editor.dart';

/// 帧结构字段列表（纯 `Draggable` + `DragTarget` 拖拽重排，零 `ReorderableListView` 依赖）。
class ProtocolFrameStructure extends StatefulWidget {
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
  State<ProtocolFrameStructure> createState() => _ProtocolFrameStructureState();
}

class _ProtocolFrameStructureState extends State<ProtocolFrameStructure> {
  int? _draggingIndex;
  int? _hoverTargetIndex;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final draft = widget.draft;
    final tokens = context.tokens;
    if (draft.fieldCount == 0) {
      return FluentEmptyState(
        icon: FluentAppIcons.inbox,
        title: l10n.protocolStructureEmptyTitle,
      );
    }
    return ColoredBox(
      color: tokens.bgPanel,
      isAntiAlias: false,
      child: Padding(
        padding: const EdgeInsets.all(FluentSpacing.s12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  l10n.protocolStructureHeader(draft.fieldCount),
                  style: fluentText(
                    size: FluentFontSizes.bodySm,
                    weight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                FluentButton(
                  label: l10n.protocolAddFieldButton,
                  icon: FluentAppIcons.add,
                  size: FluentButtonSize.sm,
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
            const SizedBox(height: FluentSpacing.s8),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(right: 16),
                itemCount: draft.fieldCount,
                itemBuilder: (context, index) {
                  final field = draft.field(index);
                  final offset = draft.tryByteOffset(index);
                  final active = index == widget.selectedIndex;
                  final coverage = draft.coverageOf(index);
                  final highlighted =
                      coverage != null &&
                      widget.selectedIndex != null &&
                      draft.field(widget.selectedIndex!)['name'] ==
                          coverage.lengthField;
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

                  final dragHandle = Draggable<int>(
                    data: index,
                    axis: Axis.vertical,
                    onDragStarted: () => setState(() => _draggingIndex = index),
                    onDragEnd: (_) => setState(() {
                      _draggingIndex = null;
                      _hoverTargetIndex = null;
                    }),
                    onDraggableCanceled: (_, _) => setState(() {
                      _draggingIndex = null;
                      _hoverTargetIndex = null;
                    }),
                    feedback: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tokens.accentSubtle,
                        borderRadius: FluentRadius.overlayBorder,
                        border: Border.all(color: tokens.accentBorder),
                        boxShadow: [
                          BoxShadow(
                            color: tokens.shadowColor,
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: SizedBox(
                        width: 280,
                        height: 46,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            children: [
                              Icon(
                                FluentAppIcons.dragHandle,
                                size: 16,
                                color: tokens.accentPrimary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${field['name']}',
                                  overflow: TextOverflow.ellipsis,
                                  style: fluentText(
                                    size: FluentFontSizes.bodyMd,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    child: FluentTooltip(
                      message: l10n.protocolDragReorderTooltip,
                      child: const MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        child: SizedBox(
                          width: 30,
                          height: 30,
                          child: Icon(FluentAppIcons.dragHandle, size: 16),
                        ),
                      ),
                    ),
                  );

                  final row = _FieldRow(
                    key: ObjectKey(draft.fieldIdentity(index)),
                    dragHandle: dragHandle,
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
                    onTap: () => widget.onSelect(active ? null : index),
                    onMoveUp: () {
                      draft.moveField(index, index - 1);
                      widget.onSelect(index - 1);
                    },
                    onMoveDown: () {
                      draft.moveField(index, index + 1);
                      widget.onSelect(index + 1);
                    },
                    onDelete: () {
                      draft.removeField(index);
                      if (index == widget.selectedIndex) {
                        widget.onSelect(null);
                      } else if (widget.selectedIndex != null &&
                          index < widget.selectedIndex!) {
                        widget.onSelect(widget.selectedIndex! - 1);
                      }
                    },
                  );

                  return DragTarget<int>(
                    onWillAcceptWithDetails: (details) =>
                        details.data != index,
                    onMove: (_) {
                      if (_hoverTargetIndex != index) {
                        setState(() => _hoverTargetIndex = index);
                      }
                    },
                    onLeave: (_) {
                      if (_hoverTargetIndex == index) {
                        setState(() => _hoverTargetIndex = null);
                      }
                    },
                    onAcceptWithDetails: (details) {
                      final oldIndex = details.data;
                      draft.moveField(oldIndex, index);
                      widget.onSelect(index);
                      setState(() {
                        _draggingIndex = null;
                        _hoverTargetIndex = null;
                      });
                    },
                    builder: (context, _, _) {
                      final showDropLine =
                          _draggingIndex != null &&
                          _hoverTargetIndex == index &&
                          _draggingIndex != index;
                      return Stack(
                        children: [
                          Opacity(
                            opacity: _draggingIndex == index ? 0.45 : 1.0,
                            child: row,
                          ),
                          if (showDropLine)
                            Positioned(
                              left: 0,
                              right: 0,
                              top: 0,
                              height: 2,
                              child: ColoredBox(color: tokens.accentPrimary),
                            ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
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
    final tokens = context.tokens;
    final name = field['name'] as String;
    final size = int.tryParse('${field['size']}');
    final sample = field['sampleValue'] as String? ?? '';
    final type = field['type'] == 'bytes'
        ? 'bytes'
        : field['type'] == 'float'
        ? (size == 8 ? 'double' : 'float')
        : '${field['type'] == 'sint' ? 'i' : 'u'}${size == null ? '?' : size * 8}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FluentInteraction(
        selected: active,
        selectionBorderOnly: true,
        padding: const EdgeInsets.symmetric(
          horizontal: FluentSpacing.s10,
          vertical: FluentSpacing.s8,
        ),
        onTap: onTap,
        child: SizedBox(
          height: coverageFormula == null ? 34 : 54,
          child: Row(
            children: [
              dragHandle,
              SizedBox(
                width: 50,
                child: Text(
                  offset == null
                      ? '—'
                      : '0x${offset!.toRadixString(16).padLeft(2, '0').toUpperCase()}',
                  style: fluentMono(
                    size: FluentFontSizes.bodySm,
                    color: tokens.textMuted,
                  ),
                ),
              ),
              const SizedBox(width: FluentSpacing.s12),
              SizedBox(
                width: 72,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FluentTag(
                    label: type,
                    variant: FluentTagVariant.neutral,
                  ),
                ),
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
                              borderRadius: FluentRadius.smBorder,
                            ),
                      child: Text(
                        name,
                        style: fluentText(
                          size: FluentFontSizes.bodyMd,
                          weight: FontWeight.w500,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                    if (coverageFormula != null)
                      FluentTooltip(
                        message: coverageFormula!,
                        child: Text(
                          coverageFormula!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: fluentText(
                            size: FluentFontSizes.bodyXs,
                            color: coverageColor,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: FluentSpacing.s12),
              SizedBox(
                width: 100,
                child: Text(
                  sample.isEmpty ? '—' : sample,
                  style: fluentMono(
                    size: FluentFontSizes.bodySm,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
              FluentButton.icon(
                icon: FluentAppIcons.arrowUp,
                tooltip: context.l10n.protocolMoveUpTooltip,
                size: FluentButtonSize.sm,
                onPressed: canMoveUp ? onMoveUp : null,
              ),
              FluentButton.icon(
                icon: FluentAppIcons.arrowDown,
                tooltip: context.l10n.protocolMoveDownTooltip,
                size: FluentButtonSize.sm,
                onPressed: canMoveDown ? onMoveDown : null,
              ),
              FluentButton.icon(
                icon: FluentAppIcons.delete,
                tooltip: context.l10n.commonDelete,
                size: FluentButtonSize.sm,
                variant: FluentButtonVariant.danger,
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
