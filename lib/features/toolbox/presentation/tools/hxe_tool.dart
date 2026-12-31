import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../../../shared/workbench/status_bar_service.dart';
import '../../application/hxe_viewmodel.dart';
import '../../domain/bin_file_entry.dart';
import '../toolbox_tool_registry.dart';
import '../widgets/bin_editor_context_menu.dart';
import '../widgets/hex_ascii_viewer.dart';
import '../widgets/toolbox_file_tab_bar.dart';
import '../widgets/toolbox_tool_shell.dart';
import 'hxe_export_dialogs.dart';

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
      buildStatus: (ctx, vm) {
        final l10n = ctx.l10n;
        final count = vm.files.length;
        return StatusBarInfo(
          text: count > 0
              ? l10n.hxeStatusFiles(
                  count,
                  vm.fileName,
                  HxeViewModel.formatBytes(vm.bytes.length),
                  vm.hasUnsavedChanges ? l10n.hxeStatusUnsavedSuffix : '',
                )
              : l10n.hxeStatusReady,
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
  bool _syncingViewer = false;

  @override
  void initState() {
    super.initState();
    _viewerController.addListener(_onViewerSelectionChanged);
  }

  @override
  void dispose() {
    _viewerController.removeListener(_onViewerSelectionChanged);
    _viewerController.dispose();
    super.dispose();
  }

  void _onViewerSelectionChanged() {
    if (_syncingViewer || !mounted) return;
    context.read<HxeViewModel>().syncSelectionFromViewer(
      cursorOffset: _viewerController.cursorOffset,
      selection: _viewerController.selection,
    );
  }

  void _syncViewerFromViewModel(HxeViewModel vm) {
    _syncingViewer = true;
    try {
      final sel = vm.selection;
      if (sel != null) {
        _viewerController.selectRange(sel.start, sel.end);
      } else {
        _viewerController.setCursor(vm.cursorOffset);
      }
    } finally {
      _syncingViewer = false;
    }
  }

  Future<void> _openContextMenu(Offset globalPosition) async {
    final vm = context.read<HxeViewModel>();
    final action = await showBinEditorContextMenu(
      context: context,
      globalPosition: globalPosition,
      canUndo: vm.canUndo,
      hasSelection: vm.hasSelection,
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
        _syncViewerFromViewModel(vm);
        _showError(context);
        return true;

      case HexViewerAction.cut:
        final text = vm.cutSelectionHex();
        if (text == null) return false;
        unawaited(Clipboard.setData(ClipboardData(text: text)));
        _syncViewerFromViewModel(vm);
        _showError(context);
        return true;

      case HexViewerAction.copy:
        final text = vm.copySelectionHex();
        if (text == null) return false;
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
        if (!vm.deleteActiveSelection()) return false;
        _syncViewerFromViewModel(vm);
        _showError(context);
        return true;

      case HexViewerAction.fillSelection:
        final range = vm.selection;
        if (range == null || !vm.hasFile) return false;
        unawaited(_fillSelection(range));
        return true;

      case HexViewerAction.selectRange:
        if (vm.bytes.isEmpty) return false;
        unawaited(_selectRange());
        return true;

      case HexViewerAction.selectAll:
        if (vm.bytes.isEmpty) return false;
        vm.selectAll();
        _syncViewerFromViewModel(vm);
        return true;

      case HexViewerAction.copyOffset:
        final formatted = vm.formatCurrentOffset();
        if (formatted == null) return false;
        unawaited(Clipboard.setData(ClipboardData(text: formatted)));
        showFluentToast(
          context.l10n.hxeCopiedOffset(formatted),
          kind: FluentToastKind.success,
        );
        return true;

      case HexViewerAction.exportBin:
        if (!vm.canExportCurrent) return false;
        unawaited(showHxeExport(context, vm, batch: false, hex: false));
        return true;

      case HexViewerAction.exportHex:
        if (!vm.canExportCurrent) return false;
        unawaited(showHxeExport(context, vm, batch: false, hex: true));
        return true;

      case HexViewerAction.exportBatchBin:
        if (!vm.canExportBatch) return false;
        unawaited(showHxeExport(context, vm, batch: true, hex: false));
        return true;

      case HexViewerAction.exportBatchHex:
        if (!vm.canExportBatch) return false;
        unawaited(showHxeExport(context, vm, batch: true, hex: true));
        return true;
    }
  }

  Future<void> _pasteBytes({required bool overwrite}) async {
    final vm = context.read<HxeViewModel>();
    if (!vm.hasFile) return;
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final pasted = vm.pasteHexText(clip?.text ?? '', overwrite: overwrite);
    if (!pasted) {
      showFluentToast(
        context.l10n.hxeClipboardEmpty,
        kind: FluentToastKind.warning,
      );
      return;
    }
    _syncViewerFromViewModel(vm);
    _showError(context);
  }

  Future<void> _fillSelection(HxeSelectionRange range) async {
    final length = range.end - range.start + 1;
    final passes = await showFillSelectionDialog(
      context,
      selectionLength: length,
    );
    if (passes == null || !mounted) return;
    try {
      final vm = context.read<HxeViewModel>();
      vm.fillActiveSelection(passes);
      _syncViewerFromViewModel(vm);
      _showError(context);
    } on FormatException catch (e) {
      showFluentToast(e.message, kind: FluentToastKind.error);
    }
  }

  Future<void> _selectRange() async {
    final vm = context.read<HxeViewModel>();
    if (vm.bytes.isEmpty) return;
    final current = vm.selection;
    final initialStart =
        current?.start ?? (vm.cursorOffset >= 0 ? vm.cursorOffset : 0);
    final initialEnd = current?.end ?? initialStart;
    final result = await showSelectRangeDialog(
      context,
      totalBytes: vm.bytes.length,
      initialStart: initialStart,
      initialEnd: initialEnd,
    );
    if (result == null || !mounted) return;
    vm.selectRange(result.start, result.end);
    _syncViewerFromViewModel(vm);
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
              tooltip: context.l10n.hxeTabTooltip(
                file.path,
                HxeViewModel.formatBytes(file.currentBytes.length),
                file.hasUnsavedChanges
                    ? context.l10n.hxeUnsavedChangesSuffix
                    : '',
              ),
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
              final vm = context.read<HxeViewModel>();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _syncViewerFromViewModel(vm);
              });
            }
            return HexAsciiViewer(
              key: ValueKey(data.file),
              bytes: data.bytes,
              baseAddress: data.baseAddress,
              showAddressHoles: true,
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
