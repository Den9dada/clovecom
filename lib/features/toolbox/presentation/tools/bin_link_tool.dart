import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/workbench/status_bar_service.dart';
import '../../application/bin_link_viewmodel.dart';
import '../toolbox_tool_registry.dart';
import '../widgets/bin_link_minimap.dart';
import '../widgets/bin_link_segment_layout.dart';
import '../widgets/bin_link_segment_list.dart';
import '../widgets/bin_link_tool_bar.dart';
import '../widgets/hex_ascii_viewer.dart';
import '../widgets/toolbox_tool_shell.dart';

class BinLinkTool extends StatelessWidget {
  const BinLinkTool({super.key});

  @override
  Widget build(BuildContext context) {
    return ToolboxToolShell<BinLinkViewModel>(
      toolId: ToolboxToolRegistry.binLinkId,
      toolTitle: 'BIN拼接',
      createViewModel: BinLinkViewModel.new,
      allowedExtensions: const ['.bin'],
      errorOf: (vm) => vm.lastError,
      buildStatus: (ctx, vm) {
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
            text: '${vm.segments.length} 个段 | ${vm.totalUsedFormatted} | 检测到重叠',
            icon: FluentAppIcons.warning,
            color: tokens.statusWarning,
          );
        }
        if (vm.segments.isNotEmpty) {
          var text = '${vm.segments.length} 个段 | ${vm.totalUsedFormatted}';
          final crc = vm.outputCrc32Hex;
          if (vm.outputCrc32 != null) text += ' | CRC32: $crc';
          return StatusBarInfo(text: text, icon: FluentAppIcons.merge);
        }
        return const StatusBarInfo(text: '就绪 — 拖入或打开 BIN 文件');
      },
      onImportPaths: (vm, paths) => vm.importPaths(paths),
      builder: (ctx, vm, importPaths, showError) => _BinLinkToolContent(
        dragging: false,
        onCustomFill: () {
          final ctrl = TextEditingController(text: vm.fillByteHex);
          showFluentDialog<void>(
            context: ctx,
            builder: (dialogCtx) => FluentDialog(
              title: const Text('自定义填充值'),
              content: FluentTextBox(
                controller: ctrl,
                autofocus: true,
                expand: true,
                mono: true,
                placeholder: '输入单字节HEX值，如 FF',
              ),
              actions: [
                FluentButton(
                  label: '取消',
                  onPressed: () => Navigator.pop(dialogCtx),
                ),
                FluentButton(
                  label: '确认',
                  variant: FluentButtonVariant.accent,
                  onPressed: () {
                    vm.setFillByte(ctrl.text);
                    Navigator.pop(dialogCtx);
                    showError();
                  },
                ),
              ],
            ),
          ).whenComplete(ctrl.dispose);
        },
        onImportBin: () async {
          final paths = await FileDialogs.openPaths(
            filter: const FileDialogFilter('BIN 文件', ['bin']),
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
  // 滚动域：仅小地图指示器订阅。滚动不再 setState 触发整树重建，
  // 也不混入规划域（layoutRevision）的重建判定。
  final _scrollViewport = ValueNotifier<({double scroll, double viewport})>((
    scroll: 0,
    viewport: 1,
  ));

  @override
  void dispose() {
    _scrollViewport.dispose();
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
        onAddHexSegment: () => _showAddHexDialog(context),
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
          segments: vm.segments,
          previewBaseAddress: vm.previewBaseAddress,
          previewEndAddress: vm.previewEndAddress,
          overlappingPairs: vm.overlappingPairs,
          layoutRevision: revision,
        );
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
                      onScrollChanged: _onViewerScroll,
                    ),
                  ),
                  // 滚动域：小地图指示器单独订阅滚动比例，
                  // 不随规划域重建，也不触发整树重建。
                  ValueListenableBuilder<({double scroll, double viewport})>(
                    valueListenable: _scrollViewport,
                    builder: (context, sv, _) => BinLinkMinimap(
                      segments: vm.segments,
                      previewBaseAddress: vm.previewBaseAddress,
                      previewEndAddress: vm.previewEndAddress,
                      layoutRevision: revision,
                      scrollRatio: sv.scroll,
                      viewportRatio: sv.viewport,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  void _onViewerScroll(ScrollMetrics metrics) {
    final totalContent = metrics.maxScrollExtent + metrics.viewportDimension;
    _scrollViewport.value = (
      scroll: totalContent > 0
          ? (metrics.pixels / totalContent).clamp(0.0, 1.0)
          : 0.0,
      viewport: totalContent > 0
          ? metrics.viewportDimension / totalContent
          : 1.0,
    );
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
                '拖放BIN文件到此处导入',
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

  void _showAddHexDialog(BuildContext context) {
    final addressCtrl = TextEditingController();
    final hexCtrl = TextEditingController();
    showFluentDialog<void>(
      context: context,
      builder: (ctx) => FluentDialog(
        title: const Text('新增HEX片段'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FluentTextBox(
              controller: addressCtrl,
              autofocus: true,
              expand: true,
              mono: true,
              label: '片段地址',
              placeholder: '支持十六进制(0x...)或十进制',
            ),
            const SizedBox(height: 12),
            FluentTextBox(
              controller: hexCtrl,
              maxLines: 4,
              minLines: 3,
              expand: true,
              mono: true,
              label: 'HEX数据',
              placeholder: '输入十六进制字节，如: 48 65 6C 6C 6F',
            ),
          ],
        ),
        actions: [
          FluentButton(label: '取消', onPressed: () => Navigator.pop(ctx)),
          FluentButton(
            label: '添加',
            variant: FluentButtonVariant.accent,
            onPressed: () async {
              final vm = context.read<BinLinkViewModel>();
              final address = addressCtrl.text;
              final hex = hexCtrl.text;
              Navigator.pop(ctx);
              await vm.addManualHex(addressText: address, hexText: hex);
              if (context.mounted) _showError(context);
            },
          ),
        ],
      ),
    ).whenComplete(() {
      addressCtrl.dispose();
      hexCtrl.dispose();
    });
  }

  void _showError(BuildContext context) {
    final error = context.read<BinLinkViewModel>().lastError;
    if (error == null || error.isEmpty) return;
    showFluentToast(error, kind: FluentToastKind.error);
  }
}
