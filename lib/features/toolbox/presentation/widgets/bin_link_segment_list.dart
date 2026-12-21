import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../application/bin_link_viewmodel.dart';
import 'bin_link_segment_card.dart';
import 'bin_link_segment_colors.dart';

class BinLinkSegmentList extends StatelessWidget {
  const BinLinkSegmentList({super.key});

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<BinLinkViewModel>();
    final tokens = context.fluentTokens;

    return FluentCard(
      padding: EdgeInsets.zero,
      child: SingleChildScrollView(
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
              const FluentEmptyState(
                icon: FluentAppIcons.storage,
                title: '尚未添加片段',
                description: '点击顶部“导入BIN”或拖入文件',
              )
            else ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: FluentDivider(),
              ),
              for (var i = 0; i < viewModel.segments.length; i++)
                BinLinkSegmentCard(
                  segment: viewModel.segments[i],
                  index: i,
                  color: binLinkSegmentColor(i, tokens: tokens),
                  hasOverlap: viewModel.overlappingPairs.any(
                    (p) => p.i == i || p.j == i,
                  ),
                  overlapName: _overlapName(viewModel, i),
                  onToggleEnabled: () =>
                      context.read<BinLinkViewModel>().toggleSegmentEnabled(i),
                  onRemove: () =>
                      context.read<BinLinkViewModel>().removeSegment(i),
                  onEditAddress: (text) {
                    context.read<BinLinkViewModel>().updateSegmentAddress(
                      i,
                      text,
                    );
                    _showError(context);
                  },
                  onEditName: (name) {
                    context.read<BinLinkViewModel>().updateSegmentName(i, name);
                  },
                  onAlignmentChanged: (align) {
                    context.read<BinLinkViewModel>().updateSegmentAlignment(
                      i,
                      align,
                    );
                  },
                ),
            ],
          ],
        ),
      ),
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
