import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../application/bin_link_viewmodel.dart';
import 'bin_link_segment_card.dart';
import 'bin_link_segment_colors.dart';

class BinLinkSegmentList extends StatefulWidget {
  const BinLinkSegmentList({super.key});

  @override
  State<BinLinkSegmentList> createState() => _BinLinkSegmentListState();
}

class _BinLinkSegmentListState extends State<BinLinkSegmentList> {
  /// 正在拖拽的原始片段索引。
  int? _draggingOriginalIndex;

  /// 实时预览中的目标落位槽（0 .. length-1），随指针移动即时重排列表卡片预览。
  int? _previewTargetIndex;

  void _clearDragState() {
    if (_draggingOriginalIndex != null || _previewTargetIndex != null) {
      setState(() {
        _draggingOriginalIndex = null;
        _previewTargetIndex = null;
      });
    }
  }

  void _commitReorder(BinLinkViewModel vm) {
    final from = _draggingOriginalIndex;
    final to = _previewTargetIndex;
    _clearDragState();
    if (from != null && to != null && from != to) {
      vm.reorderSegment(from, to);
    }
  }

  /// 生成当前渲染顺序的原始索引列表（拖拽过程中实时按 `_previewTargetIndex` 预览新排序）。
  List<int> _displayOrder(int count) {
    final order = List<int>.generate(count, (i) => i);
    final from = _draggingOriginalIndex;
    final to = _previewTargetIndex;
    if (from != null &&
        to != null &&
        from >= 0 &&
        from < count &&
        to >= 0 &&
        to < count &&
        from != to) {
      final moved = order.removeAt(from);
      order.insert(to, moved);
    }
    return order;
  }

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<BinLinkViewModel>();
    final theme = FluentTheme.of(context);
    final tokens = theme.tokens;
    final order = _displayOrder(viewModel.segments.length);

    return FluentCard(
      padding: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cardWidth = (constraints.maxWidth - 20).clamp(180.0, 460.0);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      FluentAppIcons.storage,
                      size: 18,
                      color: tokens.accentPrimary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'BIN Segments',
                      style: fluentText(
                        size: FluentFontSizes.headingXs,
                        weight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${viewModel.segments.length}',
                      style: fluentText(
                        size: FluentFontSizes.bodyXs,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (viewModel.segments.isEmpty)
                  FluentEmptyState(
                    icon: FluentAppIcons.storage,
                    title: context.l10n.binLinkEmptyListTitle,
                    description: context.l10n.binLinkEmptyListDesc,
                  )
                else ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: FluentDivider(),
                  ),
                  for (var visualIdx = 0; visualIdx < order.length; visualIdx++)
                    _buildDraggableCardSlot(
                      context,
                      theme,
                      viewModel,
                      originalIndex: order[visualIdx],
                      visualIndex: visualIdx,
                      cardWidth: cardWidth,
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildDraggableCardSlot(
    BuildContext context,
    FluentThemeData theme,
    BinLinkViewModel viewModel, {
    required int originalIndex,
    required int visualIndex,
    required double cardWidth,
  }) {
    final tokens = theme.tokens;
    final seg = viewModel.segments[originalIndex];
    final segColor = resolveBinLinkSegmentColor(
      seg,
      viewModel.segments,
      tokens: tokens,
    );
    final isBeingDragged = _draggingOriginalIndex == originalIndex;
    final canReorder = viewModel.segments.length > 1;

    Widget buildCard({
      required bool interactive,
      Widget Function(BuildContext, GlobalKey, Widget)? dragAreaBuilder,
    }) => BinLinkSegmentCard(
      key: interactive ? ValueKey(seg.colorIndex) : null,
      segment: seg,
      index: originalIndex,
      color: segColor,
      hasOverlap: viewModel.overlappingPairs.any(
        (p) => p.i == originalIndex || p.j == originalIndex,
      ),
      overlapName: _overlapName(viewModel, originalIndex),
      isDragging: interactive && isBeingDragged,
      dragAreaBuilder: dragAreaBuilder,
      onToggleEnabled: interactive
          ? () => context.read<BinLinkViewModel>().toggleSegmentEnabled(
              originalIndex,
            )
          : () {},
      onRemove: interactive
          ? () => context.read<BinLinkViewModel>().removeSegment(originalIndex)
          : () {},
      onEditAddress: interactive
          ? (text) {
              context.read<BinLinkViewModel>().updateSegmentAddress(
                originalIndex,
                text,
              );
              _showError(context);
            }
          : (_) {},
      onToggleAddressLocked: interactive
          ? () => context
                .read<BinLinkViewModel>()
                .toggleSegmentAddressLocked(originalIndex)
          : null,
      onAlignmentChanged: interactive
          ? (align) {
              context.read<BinLinkViewModel>().updateSegmentAlignment(
                originalIndex,
                align,
              );
            }
          : null,
      onEditHexData: interactive
          ? (hexText) => context
                .read<BinLinkViewModel>()
                .updateSegmentHexData(originalIndex, hexText)
          : null,
      onToggleWriteMode: interactive && seg.isManual
          ? () => context
                .read<BinLinkViewModel>()
                .toggleSegmentWriteMode(originalIndex)
          : null,
    );

    if (!canReorder) return buildCard(interactive: true);

    final feedbackCard = FluentTheme(
      data: theme,
      child: SizedBox(
        width: cardWidth,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: FluentRadius.overlayBorder,
              boxShadow: [
                BoxShadow(
                  color: tokens.shadowColor,
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Opacity(opacity: 0.94, child: buildCard(interactive: false)),
          ),
        ),
      ),
    );

    final cardWithDragZone = buildCard(
      interactive: true,
      dragAreaBuilder: (ctx, cardKey, bodyChild) => Draggable<int>(
        data: originalIndex,
        axis: Axis.vertical,
        dragAnchorStrategy: (draggable, context, position) {
          final box = cardKey.currentContext?.findRenderObject() as RenderBox?;
          if (box != null && box.hasSize) {
            return box.globalToLocal(position);
          }
          return childDragAnchorStrategy(draggable, context, position);
        },
        onDragStarted: () => setState(() {
          _draggingOriginalIndex = originalIndex;
          _previewTargetIndex = originalIndex;
        }),
        onDragCompleted: () => _commitReorder(viewModel),
        onDraggableCanceled: (_, _) => _commitReorder(viewModel),
        feedback: feedbackCard,
        child: bodyChild,
      ),
    );

    return DragTarget<int>(
      key: ValueKey(seg.colorIndex),
      onWillAcceptWithDetails: (_) => true,
      onMove: (_) {
        if (_draggingOriginalIndex != null &&
            _previewTargetIndex != visualIndex) {
          setState(() => _previewTargetIndex = visualIndex);
        }
      },
      onAcceptWithDetails: (_) => _commitReorder(viewModel),
      builder: (_, _, _) => cardWithDragZone,
    );
  }

  String? _overlapName(BinLinkViewModel viewModel, int index) {
    final pair = viewModel.overlappingPairs.firstWhere(
      (p) => p.i == index || p.j == index,
      orElse: () => (i: -1, j: -1),
    );
    if (pair.i == -1) return null;
    final otherIdx = pair.i == index ? pair.j : pair.i;
    if (otherIdx < 0 || otherIdx >= viewModel.segments.length) return null;
    return viewModel.segments[otherIdx].name;
  }

  void _showError(BuildContext context) {
    final error = context.read<BinLinkViewModel>().lastError;
    if (error == null || error.isEmpty) return;
    showFluentToast(error, kind: FluentToastKind.error);
  }
}
