import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../../../shared/workbench/status_bar_service.dart';
import '../../application/bin_link_viewmodel.dart';
import '../toolbox_tool_registry.dart';
import '../widgets/bin_link_minimap.dart';
import '../widgets/bin_link_segment_colors.dart';
import '../widgets/bin_link_segment_layout.dart';
import '../widgets/bin_link_segment_list.dart';
import '../widgets/bin_link_tool_bar.dart';
import '../widgets/hex_ascii_viewer.dart';
import '../widgets/toolbox_tool_shell.dart';

class BinLinkTool extends StatelessWidget {
  const BinLinkTool({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ToolboxToolShell<BinLinkViewModel>(
      toolId: ToolboxToolRegistry.binLinkId,
      toolTitle: l10n.toolboxToolBinLink,
      createViewModel: BinLinkViewModel.new,
      allowedExtensions: const ['.bin'],
      errorOf: (vm) => vm.lastError,
      buildStatus: (ctx, vm) {
        final ctxL10n = ctx.l10n;
        final tokens = ctx.fluentTokens;
        if (vm.lastError != null && vm.lastError!.isNotEmpty) {
          return StatusBarInfo(
            text: vm.lastError!,
            icon: FluentAppIcons.error,
            color: tokens.statusError,
          );
        }
        if (vm.hasConflicts) {
          return StatusBarInfo(
            text: ctxL10n.binLinkStatusOverlap(
              vm.segments.length,
              vm.totalUsedFormatted,
            ),
            icon: FluentAppIcons.warning,
            color: tokens.statusWarning,
          );
        }
        if (vm.segments.isNotEmpty) {
          var text = ctxL10n.binLinkStatusNormal(
            vm.segments.length,
            vm.totalUsedFormatted,
          );
          if (vm.paddingBytes > 0) {
            text += ctxL10n.binLinkStatusPaddingSuffix(
              _formatPaddingCount(vm.paddingBytes),
            );
          }
          final crc = vm.outputCrc32Hex;
          if (vm.outputCrc32 != null) text += ' | CRC32: $crc';
          return StatusBarInfo(text: text, icon: FluentAppIcons.merge);
        }
        return StatusBarInfo(text: ctxL10n.binLinkStatusReady);
      },
      onImportPaths: (vm, paths) => vm.importPaths(paths),
      builder: (ctx, vm, importPaths, showError) => _BinLinkToolContent(
        dragging: false,
        onCustomFill: () {
          final ctrl = TextEditingController(text: vm.fillByteHex);
          showFluentDialog<void>(
            context: ctx,
            builder: (dialogCtx) {
              final dL10n = dialogCtx.l10n;
              return FluentDialog(
                title: Text(dL10n.binLinkCustomFillTitle),
                content: FluentTextBox(
                  controller: ctrl,
                  autofocus: true,
                  expand: true,
                  mono: true,
                  placeholder: dL10n.binLinkCustomFillPlaceholder,
                ),
                actions: [
                  FluentButton(
                    label: dL10n.commonCancel,
                    onPressed: () => Navigator.pop(dialogCtx),
                  ),
                  FluentButton(
                    label: dL10n.commonOk,
                    variant: FluentButtonVariant.accent,
                    onPressed: () {
                      vm.setFillByte(ctrl.text);
                      Navigator.pop(dialogCtx);
                      showError();
                    },
                  ),
                ],
              );
            },
          ).whenComplete(ctrl.dispose);
        },
        onImportBin: () async {
          final paths = await FileDialogs.openPaths(
            filter: FileDialogFilter(ctx.l10n.binLinkFileFilter, const ['bin']),
            allowMultiple: true,
          );
          await importPaths(paths);
        },
      ),
    );
  }
}

class _BinLinkToolContent extends StatefulWidget {
  const _BinLinkToolContent({
    required this.dragging,
    required this.onCustomFill,
    required this.onImportBin,
  });

  final bool dragging;
  final VoidCallback onCustomFill;
  final Future<void> Function() onImportBin;

  @override
  State<_BinLinkToolContent> createState() => _BinLinkToolContentState();
}

class _BinLinkToolContentState extends State<_BinLinkToolContent> {
  final _hexScrollCtrl = ScrollController();

  @override
  void dispose() {
    _hexScrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Column(
          children: [
            _buildToolBar(context),
            Expanded(
              child: ToolSplitView(
                controlsWidth: 340,
                controls: const BinLinkSegmentList(),
                result: _buildPlanCluster(),
              ),
            ),
          ],
        ),
        if (widget.dragging) _buildDragOverlay(context),
      ],
    );
  }

  /// 工具栏域：只依赖填充值与可导出性；改名/清错误/滚动不重建。
  Widget _buildToolBar(BuildContext context) {
    return Selector<BinLinkViewModel, ({int fillByte, bool canExport})>(
      selector: (_, vm) => (fillByte: vm.fillByte, canExport: vm.canExport),
      builder: (context, data, _) => BinLinkToolBar(
        fillByte: data.fillByte,
        canExport: data.canExport,
        onImportBin: widget.onImportBin,
        onAddDataSegment: () =>
            context.read<BinLinkViewModel>().addEmptyDataSegment(),
        onAutoArrange: () {
          context.read<BinLinkViewModel>().autoArrange();
          _showError(context);
        },
        onCheckConflicts: () {
          final vm = context.read<BinLinkViewModel>();
          final msg = vm.checkConflicts();
          if (context.mounted) {
            showFluentToast(
              msg,
              kind: vm.hasConflicts
                  ? FluentToastKind.warning
                  : FluentToastKind.success,
            );
          }
        },
        onExport: () async {
          await context.read<BinLinkViewModel>().exportLinked();
          if (context.mounted) _showError(context);
        },
        onFillByteChanged: (value) {
          if (value == -1) {
            widget.onCustomFill();
          } else {
            context.read<BinLinkViewModel>().setFillByteValue(value);
          }
        },
      ),
    );
  }

  /// 规划域：布局＋HEX 预览＋小地图数据只依赖 layoutRevision，
  /// 改名/清错误不重建；builder 内 read 取规划快照（段实例几何不变，
  /// painter 不画名字，改名无需重绘）。
  Widget _buildPlanCluster() {
    return Selector<BinLinkViewModel, int>(
      selector: (_, vm) => vm.layoutRevision,
      builder: (context, revision, _) {
        final vm = context.read<BinLinkViewModel>();
        final layout = BinLinkSegmentLayout(
          segmentSpans: vm.segmentSpans,
          fillIntervals: vm.fillIntervals,
          previewBaseAddress: vm.previewBaseAddress,
          previewEndAddress: vm.previewEndAddress,
          layoutRevision: revision,
        );
        final tokens = context.fluentTokens;
        final fillRanges = _buildFillByteRanges(vm);
        final overwriteHighlights = _buildOverwriteHighlightRanges(vm, tokens);
        final boundaries = _buildSegmentBoundaries(vm, tokens, fillRanges);
        return Column(
          children: [
            Expanded(flex: 1, child: layout),
            const FluentDivider(),
            Expanded(
              flex: 4,
              child: Row(
                children: [
                  Expanded(
                    child: HexAsciiViewer(
                      bytes: vm.previewBytes,
                      baseAddress: vm.previewBaseAddress,
                      boundaries: boundaries,
                      highlightedTextRanges: fillRanges,
                      highlightTextColor: binLinkFillHighlightColor(tokens),
                      overlayHighlightRanges: overwriteHighlights,
                      scrollController: _hexScrollCtrl,
                      showVerticalScrollbar: false,
                    ),
                  ),
                  const SizedBox(width: FluentSpacing.s6),
                  BinLinkMinimap(
                    segmentSpans: vm.segmentSpans,
                    fillIntervals: vm.fillIntervals,
                    previewBaseAddress: vm.previewBaseAddress,
                    previewEndAddress: vm.previewEndAddress,
                    layoutRevision: revision,
                    scrollController: _hexScrollCtrl,
                    onScrollTo: (addr) => _scrollToAddress(addr, vm),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  List<HexSegmentBoundary> _buildSegmentBoundaries(
    BinLinkViewModel vm,
    FluentDesignTokens tokens,
    List<HexByteRange> fillRanges,
  ) {
    final total = vm.previewBytes.length;
    if (total <= 0) return const [];
    final base = vm.previewBaseAddress;
    final result = <HexSegmentBoundary>[];
    for (final span in vm.segmentSpans) {
      final offset = span.address - base;
      final validOffset = span.isOverwrite
          ? (offset >= 0 && offset < total)
          : (offset > 0 && offset < total);
      if (validOffset) {
        result.add(
          HexSegmentBoundary(
            byteOffset: offset,
            color: binLinkSegmentColor(
              span.resolvedColorIndex,
              tokens: tokens,
            ),
            label: span.isOverwrite
                ? context.l10n.binLinkOverwriteTag(span.name)
                : span.name,
          ),
        );
      }
    }
    // 为每一段自动填充区（含对齐填充与段间间隙）标出起点分界线与填充字节数。
    final fillColor = binLinkFillHighlightColor(tokens);
    for (final range in fillRanges) {
      final fillCount = range.end - range.start + 1;
      if (fillCount <= 0 || range.start < 0 || range.start >= total) continue;
      result.add(
        HexSegmentBoundary(
          byteOffset: range.start,
          color: fillColor,
          label: context.l10n.binLinkPaddingLabel(
            _formatPaddingCount(fillCount),
          ),
        ),
      );
    }
    result.sort((a, b) => a.byteOffset.compareTo(b.byteOffset));
    return result;
  }

  /// 直接映射 `BinLinkResult.fillIntervals` 为预览数据中的闭区间。
  List<HexByteRange> _buildFillByteRanges(BinLinkViewModel vm) {
    final total = vm.previewBytes.length;
    if (total <= 0) return const [];
    final base = vm.previewBaseAddress;
    final limit = base + total;
    return [
      for (final gap in vm.fillIntervals)
        if (gap.end > base && gap.start < limit)
          (
            start: (gap.start - base).clamp(0, total - 1),
            end: (gap.end - 1 - base).clamp(0, total - 1),
          ),
    ];
  }

  /// 直接映射 `BinLinkResult.segmentSpans` 中的覆盖段高亮区间。
  List<HexColoredByteRange> _buildOverwriteHighlightRanges(
    BinLinkViewModel vm,
    FluentDesignTokens tokens,
  ) {
    final total = vm.previewBytes.length;
    if (total <= 0) return const [];
    final base = vm.previewBaseAddress;
    final ranges = <HexColoredByteRange>[];
    for (final span in vm.segmentSpans) {
      if (!span.isOverwrite) continue;
      final start = (span.address - base).clamp(0, total - 1);
      final end = (span.endAddress - 1 - base).clamp(-1, total - 1);
      if (end < start) continue;
      ranges.add((
        start: start,
        end: end,
        color: binLinkSegmentColor(span.resolvedColorIndex, tokens: tokens),
      ));
    }
    return ranges;
  }

  /// 将数据预览区快速滚动定位至目标地址所在行（非首行时上留 2 行上下文以便同时看清分界线上下内容）。
  void _scrollToAddress(int address, BinLinkViewModel vm) {
    if (!_hexScrollCtrl.hasClients) return;
    final maxExtent = _hexScrollCtrl.position.maxScrollExtent;
    if (maxExtent <= 0) return;
    final offset = (address - vm.previewBaseAddress).clamp(
      0,
      vm.previewBytes.length,
    );
    final row = offset ~/ 16;
    final targetRow = row > 2 ? row - 2 : 0;
    final targetY = (targetRow * 26.0).clamp(0.0, maxExtent);
    _hexScrollCtrl.jumpTo(targetY);
  }

  Widget _buildDragOverlay(BuildContext context) {
    final tokens = context.fluentTokens;
    return Positioned.fill(
      child: Container(
        color: tokens.accentSubtle,
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
          decoration: BoxDecoration(
            color: tokens.bgElevated,
            borderRadius: FluentRadius.overlayBorder,
            border: Border.all(
              color: tokens.accentPrimary,
              width: 2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                FluentAppIcons.documentUpload,
                color: tokens.accentPrimary,
              ),
              const SizedBox(width: 8),
              Text(
                context.l10n.binLinkDropHint,
                style: fluentText(
                  size: FluentFontSizes.headingXs,
                  weight: FontWeight.w600,
                  color: tokens.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showError(BuildContext context) {
    final error = context.read<BinLinkViewModel>().lastError;
    if (error == null || error.isEmpty) return;
    showFluentToast(error, kind: FluentToastKind.error);
  }
}

String _formatPaddingCount(int bytes) {
  final hex = '0x${bytes.toRadixString(16).toUpperCase()}';
  if (bytes >= 1024) {
    final kb = bytes / 1024;
    final kbStr = kb.toStringAsFixed(kb == kb.roundToDouble() ? 0 : 1);
    return '$kbStr KB ($bytes B)';
  }
  return '$bytes B ($hex)';
}
