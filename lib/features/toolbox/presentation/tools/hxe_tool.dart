import 'dart:async';

import 'package:clovecom_core/shared/binary/bin_fill_pattern.dart';
import 'package:clovecom_core/shared/binary/hex_text_parser.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/workbench/status_bar_service.dart';
import '../../application/hxe_viewmodel.dart';
import '../../domain/bin_file_entry.dart';
import '../toolbox_tool_registry.dart';
import '../widgets/bin_editor_context_menu.dart';
import '../widgets/hex_ascii_viewer.dart';
import '../widgets/toolbox_file_tab_bar.dart';
import '../widgets/toolbox_tool_shell.dart';

/// HxE（十六进制编辑器）：合并原 HEX/BIN 互转与 BIN 编辑，
/// 支持 HEX/BIN 文件导入、多标签页在线编辑（含右键菜单与快捷键）以及单文件/批量导出。
class HxeTool extends StatelessWidget {
  const HxeTool({super.key});

  @override
  Widget build(BuildContext context) {
    return ToolboxToolShell<HxeViewModel>(
      toolId: ToolboxToolRegistry.hxeId,
      toolTitle: 'HxE',
      createViewModel: HxeViewModel.new,
      allowedExtensions: const ['.hex', '.bin'],
      errorOf: (vm) => vm.lastError,
      buildStatus: (_, vm) {
        final count = vm.files.length;
        return StatusBarInfo(
          text: count > 0
              ? '$count 个文件 · ${vm.fileName} · ${HxeViewModel.formatBytes(vm.bytes.length)}${vm.hasUnsavedChanges ? ' · 未保存' : ''}'
              : '就绪 — 拖入 HEX/BIN 文件或在右侧文件列表中双击载入',
          icon: count > 0 ? FluentAppIcons.file : null,
        );
      },
      onImportPaths: (vm, paths) => vm.importPaths(paths),
      builder: (_, _, _, _) => const _HxeToolContent(),
    );
  }
}

class _HxeToolContent extends StatefulWidget {
  const _HxeToolContent();

  @override
  State<_HxeToolContent> createState() => _HxeToolContentState();
}

class _HxeToolContentState extends State<_HxeToolContent> {
  final HexAsciiViewerController _viewerController = HexAsciiViewerController();
  BinFileEntry? _lastActiveFile;

  @override
  void dispose() {
    _viewerController.dispose();
    super.dispose();
  }

  Future<void> _openContextMenu(Offset globalPosition) async {
    final vm = context.read<HxeViewModel>();
    final action = await showBinEditorContextMenu(
      context: context,
      globalPosition: globalPosition,
      canUndo: vm.canUndo,
      hasSelection: _viewerController.hasSelection,
      hasFile: vm.hasFile,
      hasBytes: vm.bytes.isNotEmpty,
      hasBatch: vm.canExportBatch,
    );
    if (action != null && mounted) {
      _handleViewerAction(action);
    }
  }

  bool _handleViewerAction(HexViewerAction action) {
    final vm = context.read<HxeViewModel>();
    switch (action) {
      case HexViewerAction.undo:
        if (!vm.canUndo) return false;
        vm.undoLast();
        _viewerController.clampToLength(vm.bytes.length);
        _showError(context);
        return true;

      case HexViewerAction.cut:
        final range = _viewerController.selection;
        if (range == null || !vm.hasFile) return false;
        final text = formatBinHexBytes(
          vm.bytes.sublist(range.start, range.end + 1),
        );
        unawaited(Clipboard.setData(ClipboardData(text: text)));
        vm.deleteSelection(range.start, range.end);
        _viewerController.setCursor(
          vm.bytes.isEmpty ? -1 : range.start.clamp(0, vm.bytes.length - 1),
        );
        _showError(context);
        return true;

      case HexViewerAction.copy:
        final range = _viewerController.selection;
        if (range == null || vm.bytes.isEmpty) return false;
        final text = formatBinHexBytes(
          vm.bytes.sublist(range.start, range.end + 1),
        );
        unawaited(Clipboard.setData(ClipboardData(text: text)));
        return true;

      case HexViewerAction.insertPaste:
        if (!vm.hasFile) return false;
        unawaited(_pasteBytes(overwrite: false));
        return true;

      case HexViewerAction.overwritePaste:
        if (!vm.hasFile) return false;
        unawaited(_pasteBytes(overwrite: true));
        return true;

      case HexViewerAction.delete:
        final range = _viewerController.selection;
        if (range == null || !vm.hasFile) return false;
        vm.deleteSelection(range.start, range.end);
        _viewerController.setCursor(
          vm.bytes.isEmpty ? -1 : range.start.clamp(0, vm.bytes.length - 1),
        );
        _showError(context);
        return true;

      case HexViewerAction.fillSelection:
        final range = _viewerController.selection;
        if (range == null || !vm.hasFile) return false;
        unawaited(_fillSelection(range));
        return true;

      case HexViewerAction.selectRange:
        if (vm.bytes.isEmpty) return false;
        unawaited(_selectRange());
        return true;

      case HexViewerAction.selectAll:
        if (vm.bytes.isEmpty) return false;
        _viewerController.selectAll(vm.bytes.length);
        return true;

      case HexViewerAction.copyOffset:
        if (vm.bytes.isEmpty) return false;
        final offset =
            _viewerController.selection?.start ??
            (_viewerController.cursorOffset >= 0
                ? _viewerController.cursorOffset
                : 0);
        final formatted = formatBinOffset(vm.baseAddress + offset);
        unawaited(Clipboard.setData(ClipboardData(text: formatted)));
        showFluentToast('已复制当前位置：0x$formatted', kind: FluentToastKind.success);
        return true;

      case HexViewerAction.exportBin:
        if (!vm.canExportCurrent) return false;
        unawaited(_exportBin());
        return true;

      case HexViewerAction.exportHex:
        if (!vm.canExportCurrent) return false;
        _showHexExportDialog(context);
        return true;

      case HexViewerAction.exportBatchBin:
        if (!vm.canExportBatch) return false;
        unawaited(_exportBatchBin());
        return true;

      case HexViewerAction.exportBatchHex:
        if (!vm.canExportBatch) return false;
        _showHexExportDialog(context, batch: true);
        return true;
    }
  }

  Future<void> _exportBin() async {
    await context.read<HxeViewModel>().exportCurrentBin();
    if (mounted) _showError(context);
  }

  Future<void> _exportBatchBin() async {
    await context.read<HxeViewModel>().exportBatchBin();
    if (mounted) _showError(context);
  }

  Future<void> _pasteBytes({required bool overwrite}) async {
    final vm = context.read<HxeViewModel>();
    if (!vm.hasFile) return;
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final raw = clip?.text ?? '';
    final data = parseBinClipboardBytes(raw);
    if (data.isEmpty) {
      showFluentToast('剪贴板为空，无法粘贴', kind: FluentToastKind.warning);
      return;
    }

    final range = _viewerController.selection;
    if (overwrite) {
      final start =
          range?.start ??
          (_viewerController.cursorOffset >= 0
              ? _viewerController.cursorOffset.clamp(0, vm.bytes.length)
              : 0);
      vm.overwriteBytesAt(start, data);
      if (vm.lastError == null) {
        _viewerController.selectRange(start, start + data.length - 1);
      }
    } else if (range != null) {
      vm.replaceSelectionWithInsert(range.start, range.end, data);
      if (vm.lastError == null) {
        _viewerController.selectRange(range.start, range.start + data.length - 1);
      }
    } else {
      final target = _viewerController.cursorOffset >= 0
          ? _viewerController.cursorOffset.clamp(0, vm.bytes.length)
          : vm.bytes.length;
      vm.insertBytesAt(target, data);
      if (vm.lastError == null) {
        _viewerController.selectRange(target, target + data.length - 1);
      }
    }
    _showError(context);
  }

  Future<void> _fillSelection(HexByteRange range) async {
    final length = range.end - range.start + 1;
    final passes = await showFillSelectionDialog(
      context,
      selectionLength: length,
    );
    if (passes == null || !mounted) return;
    try {
      final replacement = BinFillPattern.generate(
        length: length,
        passes: passes,
      );
      final vm = context.read<HxeViewModel>();
      vm.fillSelection(range.start, range.end, replacement);
      if (vm.lastError == null) {
        _viewerController.selectRange(range.start, range.end);
      }
      _showError(context);
    } on FormatException catch (e) {
      showFluentToast(e.message, kind: FluentToastKind.error);
    }
  }

  Future<void> _selectRange() async {
    final vm = context.read<HxeViewModel>();
    if (vm.bytes.isEmpty) return;
    final current = _viewerController.selection;
    final initialStart =
        current?.start ??
        (_viewerController.cursorOffset >= 0
            ? _viewerController.cursorOffset
            : 0);
    final initialEnd = current?.end ?? initialStart;
    final result = await showSelectRangeDialog(
      context,
      totalBytes: vm.bytes.length,
      initialStart: initialStart,
      initialEnd: initialEnd,
    );
    if (result == null || !mounted) return;
    _viewerController.selectRange(result.start, result.end);
  }

  void _showHexExportDialog(BuildContext context, {bool batch = false}) {
    final vm = context.read<HxeViewModel>();
    final initialAddr = vm.baseAddress;
    final addrCtrl = TextEditingController(
      text: '0x${initialAddr.toRadixString(16).toUpperCase()}',
    );
    showFluentDialog<void>(
      context: context,
      builder: (ctx) => FluentDialog(
        title: Text(batch ? '批量导出HEX - 起始地址' : '导出HEX - 起始地址'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '设置HEX文件的起始地址（偏移量）',
              style: fluentText(
                size: FluentFontSizes.bodySm,
                color: context.fluentTokens.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            FluentTextBox(
              controller: addrCtrl,
              autofocus: true,
              expand: true,
              mono: true,
              label: '起始地址',
              placeholder: '支持十六进制(0x...)或十进制',
            ),
          ],
        ),
        actions: [
          FluentButton(label: '取消', onPressed: () => Navigator.pop(ctx)),
          FluentButton(
            label: '导出',
            variant: FluentButtonVariant.accent,
            onPressed: () async {
              Navigator.pop(ctx);
              int baseAddr = 0;
              try {
                baseAddr = HexTextParser.parseNumber(addrCtrl.text);
              } catch (_) {
                baseAddr = 0;
              }
              if (batch) {
                await vm.exportBatchHex(baseAddress: baseAddr);
              } else {
                await vm.exportCurrentHex(baseAddress: baseAddr);
              }
              if (context.mounted) _showError(context);
            },
          ),
        ],
      ),
    ).whenComplete(addrCtrl.dispose);
  }

  @override
  Widget build(BuildContext context) {
    final tabBar = Consumer<HxeViewModel>(
      builder: (context, vm, _) => ToolboxFileTabBar(
        tabs: [
          for (final file in vm.files)
            ToolboxFileTabItem(
              title: file.name,
              badge: file.extension.toUpperCase(),
              dirty: file.hasUnsavedChanges,
              tooltip:
                  '${file.path}\n${HxeViewModel.formatBytes(file.currentBytes.length)}${file.hasUnsavedChanges ? ' · 未保存修改' : ''}',
            ),
        ],
        activeIndex: vm.activeFileIndex ?? -1,
        onSelect: vm.switchToFile,
        onClose: vm.removeFile,
      ),
    );
    final viewer =
        Selector<
          HxeViewModel,
          ({BinFileEntry? file, List<int> bytes, int baseAddress})
        >(
          selector: (_, vm) => (
            file: vm.activeFile,
            bytes: vm.bytes,
            baseAddress: vm.baseAddress,
          ),
          builder: (context, data, _) {
            if (!identical(data.file, _lastActiveFile)) {
              _lastActiveFile = data.file;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _viewerController.setCursor(-1);
              });
            }
            return HexAsciiViewer(
              key: ValueKey(data.file),
              bytes: data.bytes,
              baseAddress: data.baseAddress,
              controller: _viewerController,
              onContextMenu: (pos) => unawaited(_openContextMenu(pos)),
              onAction: _handleViewerAction,
              onByteChanged: (index, value) {
                context.read<HxeViewModel>().replaceByte(
                  index,
                  value.toRadixString(16).padLeft(2, '0'),
                );
                _showError(context);
              },
            );
          },
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tabBar,
        Expanded(child: viewer),
      ],
    );
  }

  void _showError(BuildContext context) {
    final error = context.read<HxeViewModel>().lastError;
    if (error == null || error.isEmpty) return;
    showFluentToast(error, kind: FluentToastKind.error);
  }
}
