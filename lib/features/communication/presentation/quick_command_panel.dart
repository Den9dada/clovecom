import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../../../shared/workbench/workspace_surface.dart';
import '../../protocol_editor/protocol_editor.dart';
import '../application/communication_sessions.dart';
import '../application/quick_command_catalog.dart';
import '../application/quick_command_runner.dart';
import 'quick_command_checkbox.dart';
import 'quick_command_editor.dart';
import 'quick_command_file_actions.dart';

/// 右侧边栏「快捷指令」表格面板（支持 T/H/F 类型微标、启用复选框、延迟/重复配置、按序号批量发送与内嵌编辑区）。
class QuickCommandPanel extends StatefulWidget {
  const QuickCommandPanel({
    super.key,
    required this.sessions,
    this.catalog,
    this.runner,
  });

  final CommunicationSessions sessions;
  final QuickCommandCatalog? catalog;
  final QuickCommandRunner? runner;

  @override
  State<QuickCommandPanel> createState() => QuickCommandPanelState();
}

class QuickCommandPanelState extends State<QuickCommandPanel> {
  static const _scrollbarWidth = 10.0;
  static const _checkColWidth = 26.0;
  static const _headerHorizontalPadding = 12.0;
  static const _rowHeight = 27.0;

  final TextEditingController _filterController = TextEditingController();
  final FocusNode _filterFocusNode = FocusNode();
  final ScrollController _listScrollController = ScrollController();
  final GlobalKey _bodyKey = GlobalKey();
  FluentContextMenuHandle? _contextMenuHandle;
  final ValueNotifier<Set<int>> _selectedIndices = ValueNotifier<Set<int>>(
    const <int>{},
  );
  String _filter = '';

  // 按住 Ctrl + 左键滑动多选状态
  int? _ctrlDragPointer;
  int? _ctrlDragStartRowIdx;
  bool _ctrlDragSelectMode = true;
  Set<int> _ctrlDragBaseSelection = const <int>{};
  List<int> _ctrlDragVisibleIndices = const <int>[];
  List<int> _visibleCommandIndices = const <int>[];
  bool _suppressNextBodyTap = false;

  // 手动双击判定（避免 GestureDetector.onDoubleTap 带来 300ms 单击选中延迟）
  int? _lastTapIndex;
  Duration _lastTapStamp = Duration.zero;
  Offset _lastTapPosition = Offset.zero;

  // 各列可拉伸宽度（初始值）与相邻列联动的拖拽快照
  double _typeColWidth = 36.0;
  double _delayColWidth = 42.0;
  double _repeatColWidth = 36.0;
  double _sendColWidth = 54.0;
  double? _dragStartGlobalX;
  int _dragDividerIndex = 0;
  bool _dragWithBatchCols = true;
  List<double> _dragStartWidths = const [];
  List<double> _dragMinWidths = const [];

  // 内嵌新建 / 编辑面板状态（融入指令栏底部，不额外弹窗）
  bool _editorOpen = false;
  int? _editingIndex;
  SessionQuickCommand? _editingInitial;
  QuickCommandKind? _editingInitialKind;
  int _editorVersion = 0;

  CommunicationSessions get sessions => widget.sessions;
  QuickCommandCatalog get catalog => _catalog;
  QuickCommandCatalog? _ownedCatalog;
  QuickCommandRunner? _ownedRunner;
  late QuickCommandCatalog _catalog;
  late QuickCommandRunner _runner;
  bool _initializedDeps = false;
  bool get _batchRunning => _runner.running;
  int? get _activeBatchIndex => _runner.activeIndex;
  ProtocolLibrary? get _library =>
      sessions.protocolLibrary ?? context.read<ProtocolLibrary?>();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextCatalog =
        widget.catalog ??
        context.read<QuickCommandCatalog?>() ??
        (_ownedCatalog ??= QuickCommandCatalog());
    final nextRunner =
        widget.runner ??
        (_ownedRunner ??= QuickCommandRunner(
          catalog: nextCatalog,
          sessions: widget.sessions,
        ));
    if (!_initializedDeps) {
      _initializedDeps = true;
      _catalog = nextCatalog;
      _runner = nextRunner;
      _catalog.addListener(_onRunnerChanged);
      _runner.addListener(_onRunnerChanged);
    } else {
      _rebindDeps(nextCatalog, nextRunner);
    }
  }

  @override
  void didUpdateWidget(covariant QuickCommandPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.sessions, widget.sessions) ||
        !identical(oldWidget.catalog, widget.catalog) ||
        !identical(oldWidget.runner, widget.runner)) {
      final nextCatalog =
          widget.catalog ??
          context.read<QuickCommandCatalog?>() ??
          (_ownedCatalog ??= QuickCommandCatalog());
      if (widget.runner == null &&
          !identical(oldWidget.sessions, widget.sessions)) {
        _ownedRunner?.dispose();
        _ownedRunner = QuickCommandRunner(
          catalog: nextCatalog,
          sessions: widget.sessions,
        );
      }
      final nextRunner =
          widget.runner ??
          (_ownedRunner ??= QuickCommandRunner(
            catalog: nextCatalog,
            sessions: widget.sessions,
          ));
      _rebindDeps(nextCatalog, nextRunner);
    }
  }

  void _rebindDeps(
    QuickCommandCatalog nextCatalog,
    QuickCommandRunner nextRunner,
  ) {
    if (!identical(_catalog, nextCatalog)) {
      _catalog.removeListener(_onRunnerChanged);
      _catalog = nextCatalog;
      _catalog.addListener(_onRunnerChanged);
    }
    if (!identical(_runner, nextRunner)) {
      _runner.removeListener(_onRunnerChanged);
      _runner = nextRunner;
      _runner.addListener(_onRunnerChanged);
    }
  }

  void _onRunnerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _contextMenuHandle?.close();
    _contextMenuHandle = null;
    if (_initializedDeps) {
      _catalog.removeListener(_onRunnerChanged);
      _runner.removeListener(_onRunnerChanged);
    }
    _ownedRunner?.dispose();
    _ownedCatalog?.dispose();
    _filterController.dispose();
    _filterFocusNode.dispose();
    _listScrollController.dispose();
    _selectedIndices.dispose();
    super.dispose();
  }

  bool get _isMultiSelectModifierPressed {
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed) return true;
    return defaultTargetPlatform == TargetPlatform.macOS &&
        keyboard.isMetaPressed;
  }

  List<int> _validSelectedIndices() {
    final len = _catalog.commands.length;
    final list =
        _selectedIndices.value.where((i) => i >= 0 && i < len).toList()..sort();
    return list;
  }

  void _duplicateCommands(List<int> indices) {
    final l10n = context.l10n;
    final all = _catalog.commands;
    final copies = <SessionQuickCommand>[];
    for (final i in indices) {
      if (i < 0 || i >= all.length) continue;
      final cmd = all[i];
      copies.add(
        cmd.copyWith(
          name: cmd.name.trim().isEmpty ? '' : l10n.qcCopySuffix(cmd.name),
        ),
      );
    }
    if (copies.isEmpty) return;
    _catalog.appendAll(copies);
  }

  void _deleteCommands(List<int> indices) {
    final allLen = _catalog.commands.length;
    final toRemove = indices.where((i) => i >= 0 && i < allLen).toSet();
    if (toRemove.isEmpty) return;
    final editingIdx = _editingIndex;
    if (editingIdx != null) {
      if (toRemove.contains(editingIdx)) {
        _closeEditor();
      } else {
        final shift = toRemove.where((i) => i < editingIdx).length;
        if (shift > 0) {
          setState(() => _editingIndex = editingIdx - shift);
        }
      }
    }
    _catalog.removeMany(toRemove);
    _selectedIndices.value = const <int>{};
  }

  void _sortCommands(QuickCommandSortMode mode) {
    _catalog.sort(mode);
    _selectedIndices.value = const <int>{};
  }

  /// 在指令栏底部展开内嵌的新建/编辑面板。
  void openEditor({
    int? index,
    SessionQuickCommand? initial,
    QuickCommandKind? initialKind,
  }) {
    if (index != null) _selectedIndices.value = {index};
    setState(() {
      _editorOpen = true;
      _editingIndex = index;
      _editingInitial = initial;
      _editingInitialKind = initialKind;
      _editorVersion++;
    });
  }

  void _handleRowPointerDown(
    PointerDownEvent event,
    int rowIdx,
    int index,
    SessionQuickCommand cmd,
  ) {
    if ((event.buttons & kSecondaryMouseButton) != 0) return;
    if ((event.buttons & kPrimaryMouseButton) != 0 &&
        _isMultiSelectModifierPressed) {
      final base = Set<int>.from(_selectedIndices.value);
      _ctrlDragPointer = event.pointer;
      _ctrlDragStartRowIdx = rowIdx;
      _ctrlDragBaseSelection = base;
      _ctrlDragSelectMode = !base.contains(index);
      _ctrlDragVisibleIndices = List<int>.from(_visibleCommandIndices);
      _suppressNextBodyTap = true;
      _applyCtrlDragRange(rowIdx);
      _lastTapIndex = null;
      _lastTapStamp = Duration.zero;
      return;
    }
    _selectedIndices.value = {index};
    final elapsed = event.timeStamp - _lastTapStamp;
    final sameTarget =
        _lastTapIndex == index &&
        elapsed > Duration.zero &&
        elapsed <= const Duration(milliseconds: 300) &&
        (event.position - _lastTapPosition).distance <= 18;
    if (sameTarget) {
      _lastTapIndex = null;
      _lastTapStamp = Duration.zero;
      openEditor(index: index, initial: cmd);
    } else {
      _lastTapIndex = index;
      _lastTapStamp = event.timeStamp;
      _lastTapPosition = event.position;
    }
  }

  void _applyCtrlDragRange(int currentRowIdx) {
    final start = _ctrlDragStartRowIdx;
    if (start == null || _ctrlDragVisibleIndices.isEmpty) return;
    final maxIdx = _ctrlDragVisibleIndices.length - 1;
    final clampedStart = start.clamp(0, maxIdx);
    final clampedCur = currentRowIdx.clamp(0, maxIdx);
    final from = clampedStart < clampedCur ? clampedStart : clampedCur;
    final to = clampedStart > clampedCur ? clampedStart : clampedCur;
    final next = Set<int>.from(_ctrlDragBaseSelection);
    for (var r = from; r <= to; r++) {
      final idx = _ctrlDragVisibleIndices[r];
      if (_ctrlDragSelectMode) {
        next.add(idx);
      } else {
        next.remove(idx);
      }
    }
    final cur = _selectedIndices.value;
    if (next.length != cur.length || !next.containsAll(cur)) {
      _selectedIndices.value = next;
    }
  }

  void _handleBodyPointerMove(PointerMoveEvent event) {
    if (_ctrlDragPointer != event.pointer || _ctrlDragStartRowIdx == null) {
      return;
    }
    if ((event.buttons & kPrimaryMouseButton) == 0) {
      _endCtrlDrag(event);
      return;
    }
    if (_ctrlDragVisibleIndices.isEmpty) return;
    final box = _bodyKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final localY = box.globalToLocal(event.position).dy;
    final scrollOffset = _listScrollController.hasClients
        ? _listScrollController.offset
        : 0.0;
    final rowIdx = ((localY + scrollOffset) / _rowHeight).floor();
    _applyCtrlDragRange(rowIdx);
  }

  void _endCtrlDrag(PointerEvent event) {
    if (_ctrlDragPointer != event.pointer) return;
    _ctrlDragPointer = null;
    _ctrlDragStartRowIdx = null;
    _ctrlDragVisibleIndices = const <int>[];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _suppressNextBodyTap = false;
    });
  }

  void _closeEditor() {
    if (!_editorOpen) return;
    setState(() {
      _editorOpen = false;
      _editingIndex = null;
      _editingInitial = null;
      _editingInitialKind = null;
    });
  }

  void _saveEditedCommand(SessionQuickCommand result) {
    final editIdx = _editingIndex;
    if (editIdx == null) {
      _catalog.add(result);
      _selectedIndices.value = {_catalog.commands.length - 1};
      setState(() {
        _editorOpen = false;
        _editingIndex = null;
        _editingInitial = null;
        _editingInitialKind = null;
      });
    } else {
      _catalog.update(editIdx, result);
      _selectedIndices.value = {editIdx};
      setState(() {
        _editorOpen = false;
        _editingIndex = null;
        _editingInitial = null;
        _editingInitialKind = null;
      });
    }
  }

  void _focusFilter() {
    _filterFocusNode.requestFocus();
    _filterController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _filterController.text.length,
    );
  }

  InteractionProtocol? _resolveProtocol(SessionQuickCommand cmd) =>
      _runner.resolveProtocol(cmd) ??
      (cmd.protocolId == null
          ? null
          : _library?.savedInteraction(cmd.protocolId!));

  Future<bool> _sendCommand(SessionQuickCommand cmd) =>
      _runner.sendCommand(cmd);

  Future<void> _toggleBatchSend() => _runner.toggleBatch();

  void _toggleAllEnabled(bool enable) {
    final all = _catalog.commands;
    if (all.isEmpty) return;
    _catalog.replaceAll([for (final cmd in all) cmd.copyWith(enabled: enable)]);
  }

  Future<void> _confirmClear() async {
    if (_catalog.commands.isEmpty) return;
    final l10n = context.l10n;
    final confirmed = await showFluentDialog<bool>(
      context: context,
      builder: (context) => FluentDialog(
        title: Text(l10n.qcClearTitle),
        content: Text(l10n.qcClearContent(_catalog.commands.length)),
        actions: [
          FluentButton(
            label: l10n.commonCancel,
            variant: FluentButtonVariant.subtle,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          FluentButton(
            key: const ValueKey('quick-command-clear-confirm'),
            label: l10n.commonClear,
            variant: FluentButtonVariant.accent,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      _runner.stopBatch();
      _closeEditor();
      _catalog.clear();
      _selectedIndices.value = const <int>{};
    }
  }

  Future<void> _saveNow() async {
    final l10n = context.l10n;
    try {
      await _catalog.saveNow();
      if (mounted) {
        showFluentToast(l10n.qcSavedToast, kind: FluentToastKind.success);
      }
    } catch (error) {
      if (mounted) {
        showFluentToast(
          l10n.qcSaveFailedToast('$error'),
          kind: FluentToastKind.error,
        );
      }
    }
  }

  Future<void> _importCommands() {
    final owner = _catalog;
    return importQuickCommands(
      context: context,
      catalog: owner,
      isCurrent: () => mounted && identical(_catalog, owner),
      prepareReplacement: () {
        _runner.stopBatch();
        _closeEditor();
        _selectedIndices.value = const <int>{};
      },
    );
  }

  Future<void> _exportCommands() {
    final owner = _catalog;
    return exportQuickCommands(
      catalog: owner,
      isCurrent: () => mounted && identical(_catalog, owner),
      l10n: context.l10n,
    );
  }

  void _openContextMenu(
    Offset globalPosition, {
    int? index,
    SessionQuickCommand? cmd,
  }) {
    _contextMenuHandle?.close();
    final handle = openFluentContextMenu<void>(
      context: context,
      globalPosition: globalPosition,
      entriesBuilder: () => _buildMenuEntries(targetIdx: index, targetCmd: cmd),
      onClosed: () {
        _contextMenuHandle = null;
      },
    );
    _contextMenuHandle = handle;
  }

  List<FluentMenuEntry<void>> _buildMenuEntries({
    int? targetIdx,
    SessionQuickCommand? targetCmd,
  }) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final hasItems = _catalog.commands.isNotEmpty;
    final selected = _validSelectedIndices();
    final batchTargets =
        targetIdx != null && selected.length > 1 && selected.contains(targetIdx)
        ? selected
        : (targetIdx != null ? [targetIdx] : const <int>[]);
    final isMulti = batchTargets.length > 1;

    return [
      if (targetCmd != null && targetIdx != null) ...[
        if (!isMulti) ...[
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-send'),
            label: l10n.qcActionSend,
            onTap: () => unawaited(_sendCommand(targetCmd)),
          ),
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-edit'),
            label: l10n.commonEdit,
            onTap: () => openEditor(index: targetIdx, initial: targetCmd),
          ),
        ],
        FluentMenuItem<void>(
          key: const ValueKey('quick-cmd-menu-duplicate'),
          label: isMulti
              ? l10n.qcActionCopyCount(batchTargets.length)
              : l10n.commonCopy,
          onTap: () => _duplicateCommands(batchTargets),
        ),
        FluentMenuItem<void>(
          key: const ValueKey('quick-cmd-menu-delete'),
          label: isMulti
              ? l10n.qcActionDeleteCount(batchTargets.length)
              : l10n.commonDelete,
          danger: true,
          onTap: () => _deleteCommands(batchTargets),
        ),
        const FluentMenuDivider<void>(),
      ],
      FluentMenuSubmenu<void>(
        key: const ValueKey('quick-cmd-menu-new'),
        label: l10n.commonCreate,
        minWidth: 160,
        children: [
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-new-text'),
            label: l10n.qcNewTextCommand,
            onTap: () => openEditor(initialKind: QuickCommandKind.text),
          ),
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-new-hex'),
            label: l10n.qcNewHexCommand,
            onTap: () => openEditor(initialKind: QuickCommandKind.hex),
          ),
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-new-file'),
            label: l10n.qcNewFileCommand,
            onTap: () => openEditor(initialKind: QuickCommandKind.file),
          ),
        ],
      ),
      FluentMenuItem<void>(
        key: const ValueKey('quick-cmd-menu-find'),
        label: l10n.qcFindEllipsis,
        trailing: Text(
          'Ctrl+F',
          style: fluentText(
            size: FluentFontSizes.bodySm,
            color: tokens.textSecondary,
          ),
        ),
        onTap: _focusFilter,
      ),
      FluentMenuItem<void>(
        key: const ValueKey('quick-cmd-menu-clear'),
        label: l10n.commonClear,
        enabled: hasItems,
        onTap: hasItems ? () => unawaited(_confirmClear()) : null,
      ),
      const FluentMenuDivider<void>(),
      FluentMenuSubmenu<void>(
        key: const ValueKey('quick-cmd-menu-sort'),
        label: l10n.qcSort,
        minWidth: 148,
        children: [
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-sort-asc'),
            label: l10n.qcSortNameAsc,
            enabled: hasItems,
            onTap: hasItems
                ? () => _sortCommands(QuickCommandSortMode.nameAsc)
                : null,
          ),
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-sort-desc'),
            label: l10n.qcSortNameDesc,
            enabled: hasItems,
            onTap: hasItems
                ? () => _sortCommands(QuickCommandSortMode.nameDesc)
                : null,
          ),
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-sort-kind'),
            label: l10n.qcSortByKind,
            enabled: hasItems,
            onTap: hasItems
                ? () => _sortCommands(QuickCommandSortMode.kind)
                : null,
          ),
        ],
      ),
      const FluentMenuDivider<void>(),
      FluentMenuItem<void>(
        key: const ValueKey('quick-cmd-menu-save'),
        label: l10n.commonSave,
        onTap: () => unawaited(_saveNow()),
      ),
      FluentMenuItem<void>(
        key: const ValueKey('quick-cmd-menu-import'),
        label: l10n.qcImportEllipsis,
        onTap: () => unawaited(_importCommands()),
      ),
      FluentMenuItem<void>(
        key: const ValueKey('quick-cmd-menu-export'),
        label: l10n.qcExportEllipsis,
        onTap: () => unawaited(_exportCommands()),
      ),
    ];
  }

  List<FluentMenuEntry<void>> _buildTargetEntries() {
    final l10n = context.l10n;
    final availableTargets = _runner.availableTargets;
    final selectedTargets = _runner.selectedTargets;
    if (availableTargets.isEmpty) {
      return [
        FluentMenuItem<void>(
          label: l10n.qcNoAvailableInterfaces,
          enabled: false,
        ),
      ];
    }
    return [
      if (availableTargets.length > 1) ...[
        FluentMenuItem<void>(
          label: l10n.qcAllAvailableInterfaces(availableTargets.length),
          closeOnActivate: false,
          leading: QuickCommandCheckbox(
            checked: selectedTargets.length == availableTargets.length,
            indeterminate:
                selectedTargets.isNotEmpty &&
                selectedTargets.length < availableTargets.length,
            onChanged: null,
          ),
          onTap: _runner.toggleAllAvailableTargets,
        ),
        const FluentMenuDivider<void>(),
      ],
      for (final conn in availableTargets)
        FluentMenuItem<void>(
          key: ValueKey('quick-command-target-${conn.id}'),
          label: conn.name,
          closeOnActivate: false,
          leading: QuickCommandCheckbox(
            checked: _runner.selectedTargetIds.contains(conn.id),
            onChanged: null,
          ),
          onTap: () => _runner.toggleTarget(conn.id),
        ),
    ];
  }

  String _displayData(SessionQuickCommand cmd, AppLocalizations l10n) {
    if (cmd.isFile) {
      final path = (cmd.filePath ?? cmd.payload).trim();
      return path.isEmpty ? l10n.qcNoFileSelected : p.basename(path);
    }
    return cmd.payload;
  }

  String _formatTooltip(
    int index,
    SessionQuickCommand cmd,
    AppLocalizations l10n,
  ) {
    final title = cmd.displayName(index);
    final batchInfo = l10n.qcBatchInfo(cmd.delayMs, cmd.repeatCount);
    if (cmd.isFile) {
      final path = (cmd.filePath ?? cmd.payload).trim();
      final proto = _resolveProtocol(cmd);
      final protoLabel = proto?.name ?? l10n.qcProtocolDeleted;
      return '$title [${cmd.kind.code} · $protoLabel] ($batchInfo)\n$path';
    }
    final kindLabel = switch (cmd.kind) {
      QuickCommandKind.text => l10n.qcKindText,
      QuickCommandKind.hex => 'HEX',
      QuickCommandKind.file => l10n.qcKindFile,
    };
    final tags = <String>[
      '${cmd.kind.code} · $kindLabel',
      if (cmd.appendCR) r'+\r',
      if (cmd.appendLF) r'+\n',
      if (cmd.checksum != SessionSendChecksum.none) '+${cmd.checksum.label}',
    ];
    return '$title (${tags.join(' ')} | $batchInfo)\n${cmd.payload}';
  }

  double _measureHeaderMinWidth(String label, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width.ceilToDouble() + _headerHorizontalPadding;
  }

  Widget _vDivider(Color color) => Container(width: 1, color: color);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final borderColor = tokens.borderSubtle.withValues(alpha: 0.7);
    final all = _catalog.commands;
    final selectedTargets = _runner.selectedTargets;
    final hasSelectedTarget = selectedTargets.isNotEmpty;
    final enabledCount = all.where((c) => c.enabled).length;
    final allEnabled = all.isNotEmpty && enabledCount == all.length;
    final someEnabled = enabledCount > 0 && enabledCount < all.length;

    final query = _filter.trim().toLowerCase();
    final filtered = <(int, SessionQuickCommand)>[];
    for (var i = 0; i < all.length; i++) {
      final cmd = all[i];
      if (query.isEmpty ||
          cmd.displayName(i).toLowerCase().contains(query) ||
          cmd.payload.toLowerCase().contains(query) ||
          (cmd.filePath?.toLowerCase().contains(query) ?? false)) {
        filtered.add((i, cmd));
      }
    }
    _visibleCommandIndices = [for (final (i, _) in filtered) i];

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _focusFilter,
      },
      child: Focus(
        canRequestFocus: false,
        child: ColoredBox(
          key: const ValueKey('quick-command-panel'),
          color: WorkspaceSurface.fill(context, tokens.bgSidebar),
          isAntiAlias: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final totalW = constraints.maxWidth;
              final headerStyle = fluentText(
                size: FluentFontSizes.bodySm,
                color: tokens.textSecondary,
              );
              // 以表头（第一行）各列可完整容纳内容的最小宽度作为最小列宽
              final minTypeW = _measureHeaderMinWidth(
                l10n.qcColKind,
                headerStyle,
              );
              final minDelayW = _measureHeaderMinWidth(
                l10n.qcColDelay,
                headerStyle,
              );
              final minRepeatW = _measureHeaderMinWidth(
                l10n.qcColRepeat,
                headerStyle,
              );
              final minDataW = _measureHeaderMinWidth(
                l10n.qcColData,
                headerStyle,
              );
              final minSendW = _measureHeaderMinWidth(
                l10n.qcActionSend,
                headerStyle,
              );

              final minAllColsWidth =
                  _checkColWidth +
                  _scrollbarWidth +
                  5 +
                  minTypeW +
                  minDelayW +
                  minRepeatW +
                  minDataW +
                  minSendW;
              final showBatchCols = totalW >= minAllColsWidth;
              final dividerCount = showBatchCols ? 5 : 3;
              final avail =
                  totalW - _checkColWidth - _scrollbarWidth - dividerCount;

              // 计算各列有效宽度（不设生硬上限，确保始终不小于表头最小宽度且不溢出）
              var typeW = _typeColWidth < minTypeW ? minTypeW : _typeColWidth;
              var delayW = showBatchCols
                  ? (_delayColWidth < minDelayW ? minDelayW : _delayColWidth)
                  : 0.0;
              var repeatW = showBatchCols
                  ? (_repeatColWidth < minRepeatW
                        ? minRepeatW
                        : _repeatColWidth)
                  : 0.0;
              var sendW = _sendColWidth < minSendW ? minSendW : _sendColWidth;

              var overflow =
                  typeW + delayW + repeatW + sendW + minDataW - avail;
              if (overflow > 0) {
                double shrink(double cur, double min) {
                  final take = (cur - min).clamp(0.0, overflow);
                  overflow -= take;
                  return cur - take;
                }

                sendW = shrink(sendW, minSendW);
                if (showBatchCols) {
                  delayW = shrink(delayW, minDelayW);
                  repeatW = shrink(repeatW, minRepeatW);
                }
                typeW = shrink(typeW, minTypeW);
              }
              final dataW = (avail - typeW - delayW - repeatW - sendW).clamp(
                minDataW,
                double.infinity,
              );

              // 各列分隔线 X 坐标（用于表头可拖拽拉伸手柄）
              final typeDividerX = _checkColWidth + 1 + typeW;
              final delayDividerX = typeDividerX + 1 + delayW;
              final repeatDividerX = delayDividerX + 1 + repeatW;
              final sendDividerX = totalW - _scrollbarWidth - sendW - 1;

              void beginColumnDrag(
                DragStartDetails d, {
                required int dividerIndex,
              }) {
                // 先将当前有效列宽同步回状态，防止窗口缩放后首次拖拽跳变
                _typeColWidth = typeW;
                if (showBatchCols) {
                  _delayColWidth = delayW;
                  _repeatColWidth = repeatW;
                }
                _sendColWidth = sendW;
                _dragStartGlobalX = d.globalPosition.dx;
                _dragDividerIndex = dividerIndex;
                _dragWithBatchCols = showBatchCols;
                _dragStartWidths = showBatchCols
                    ? [typeW, delayW, repeatW, dataW, sendW]
                    : [typeW, dataW, sendW];
                _dragMinWidths = showBatchCols
                    ? [minTypeW, minDelayW, minRepeatW, minDataW, minSendW]
                    : [minTypeW, minDataW, minSendW];
              }

              void updateColumnDrag(DragUpdateDetails d) {
                final startX = _dragStartGlobalX;
                if (startX == null || _dragStartWidths.isEmpty) return;
                final delta = d.globalPosition.dx - startX;
                final next = List<double>.of(_dragStartWidths);
                final mins = _dragMinWidths;
                final idx = _dragDividerIndex;

                if (delta > 0) {
                  // 向右拉：增大左侧列 idx，依次向右侧列（idx+1..末尾）借空间
                  var maxRight = 0.0;
                  for (var k = idx + 1; k < next.length; k++) {
                    maxRight += (next[k] - mins[k]).clamp(
                      0.0,
                      double.infinity,
                    );
                  }
                  var need = delta.clamp(0.0, maxRight);
                  next[idx] += need;
                  for (var k = idx + 1; k < next.length && need > 0; k++) {
                    final availShrink = (next[k] - mins[k]).clamp(
                      0.0,
                      double.infinity,
                    );
                    final take = need < availShrink ? need : availShrink;
                    next[k] -= take;
                    need -= take;
                  }
                } else if (delta < 0) {
                  // 向左拉：增大右侧列 idx+1，依次向左侧列（idx..0）借空间
                  var maxLeft = 0.0;
                  for (var k = idx; k >= 0; k--) {
                    maxLeft += (next[k] - mins[k]).clamp(
                      0.0,
                      double.infinity,
                    );
                  }
                  var need = (-delta).clamp(0.0, maxLeft);
                  next[idx + 1] += need;
                  for (var k = idx; k >= 0 && need > 0; k--) {
                    final availShrink = (next[k] - mins[k]).clamp(
                      0.0,
                      double.infinity,
                    );
                    final take = need < availShrink ? need : availShrink;
                    next[k] -= take;
                    need -= take;
                  }
                }

                setState(() {
                  if (_dragWithBatchCols) {
                    _typeColWidth = next[0];
                    _delayColWidth = next[1];
                    _repeatColWidth = next[2];
                    _sendColWidth = next[4];
                  } else {
                    _typeColWidth = next[0];
                    _sendColWidth = next[2];
                  }
                });
              }

              Widget resizeHandle({
                required Key key,
                required double centerX,
                required int dividerIndex,
              }) => Positioned(
                left: centerX - 3.5,
                top: 0,
                bottom: 0,
                width: 7,
                child: MouseRegion(
                  cursor: SystemMouseCursors.resizeColumn,
                  child: GestureDetector(
                    key: key,
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (d) =>
                        beginColumnDrag(d, dividerIndex: dividerIndex),
                    onHorizontalDragUpdate: updateColumnDrag,
                    onHorizontalDragEnd: (_) => _dragStartGlobalX = null,
                    onHorizontalDragCancel: () => _dragStartGlobalX = null,
                  ),
                ),
              );

              final editorHeight = constraints.maxHeight < 280
                  ? (constraints.maxHeight * 0.72).clamp(176.0, 224.0)
                  : 224.0;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 筛选栏
                  Container(
                    height: 28,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: borderColor)),
                    ),
                    child: FluentTextBox(
                      key: const ValueKey('quick-command-filter'),
                      controller: _filterController,
                      focusNode: _filterFocusNode,
                      expand: true,
                      height: 24,
                      fontSize: FluentFontSizes.bodySm,
                      placeholder: l10n.qcFilterPlaceholder,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      suffix: _filter.isNotEmpty
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: FluentInteraction(
                                semanticsButton: true,
                                semanticsLabel: l10n.qcClearFilterSemantics,
                                borderRadius: FluentRadius.smBorder,
                                onTap: () {
                                  _filterController.clear();
                                  setState(() => _filter = '');
                                },
                                child: Center(
                                  child: Icon(
                                    FluentAppIcons.close,
                                    size: 12,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                              ),
                            )
                          : null,
                      onChanged: (v) => setState(() => _filter = v),
                    ),
                  ),

                  // 表头（启用 | 类型 | 延迟 | 重复 | 数据 | 发送，支持各列拖拽拉伸）
                  Container(
                    height: 24,
                    decoration: BoxDecoration(
                      color: tokens.bgControl,
                      border: Border(bottom: BorderSide(color: borderColor)),
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Row(
                          children: [
                            SizedBox(
                              width: _checkColWidth,
                              child: Center(
                                child: FluentTooltip(
                                  message: allEnabled
                                      ? l10n.qcDisableAllTooltip
                                      : l10n.qcEnableAllTooltip,
                                  child: QuickCommandCheckbox(
                                    key: const ValueKey(
                                      'quick-command-enable-all',
                                    ),
                                    checked: allEnabled,
                                    indeterminate: someEnabled,
                                    onChanged: all.isEmpty
                                        ? null
                                        : () => _toggleAllEnabled(!allEnabled),
                                  ),
                                ),
                              ),
                            ),
                            _vDivider(borderColor),
                            SizedBox(
                              width: typeW,
                              child: Center(
                                child: Text(
                                  l10n.qcColKind,
                                  overflow: TextOverflow.ellipsis,
                                  style: headerStyle,
                                ),
                              ),
                            ),
                            if (showBatchCols) ...[
                              _vDivider(borderColor),
                              SizedBox(
                                width: delayW,
                                child: Center(
                                  child: Text(
                                    l10n.qcColDelay,
                                    overflow: TextOverflow.ellipsis,
                                    style: headerStyle,
                                  ),
                                ),
                              ),
                              _vDivider(borderColor),
                              SizedBox(
                                width: repeatW,
                                child: Center(
                                  child: Text(
                                    l10n.qcColRepeat,
                                    overflow: TextOverflow.ellipsis,
                                    style: headerStyle,
                                  ),
                                ),
                              ),
                            ],
                            _vDivider(borderColor),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                child: Text(
                                  l10n.qcColData,
                                  overflow: TextOverflow.ellipsis,
                                  style: headerStyle,
                                ),
                              ),
                            ),
                            _vDivider(borderColor),
                            SizedBox(
                              width: sendW,
                              child: Center(
                                child: Text(
                                  l10n.qcActionSend,
                                  overflow: TextOverflow.ellipsis,
                                  style: headerStyle,
                                ),
                              ),
                            ),
                            const SizedBox(width: _scrollbarWidth),
                          ],
                        ),
                        // 列宽拉伸手柄（相邻列联动，空间不足时依次向同侧更远列借空间）
                        resizeHandle(
                          key: const ValueKey('quick-cmd-col-resize-type'),
                          centerX: typeDividerX,
                          dividerIndex: 0,
                        ),
                        if (showBatchCols) ...[
                          resizeHandle(
                            key: const ValueKey('quick-cmd-col-resize-delay'),
                            centerX: delayDividerX,
                            dividerIndex: 1,
                          ),
                          resizeHandle(
                            key: const ValueKey('quick-cmd-col-resize-repeat'),
                            centerX: repeatDividerX,
                            dividerIndex: 2,
                          ),
                        ],
                        resizeHandle(
                          key: const ValueKey('quick-cmd-col-resize-send'),
                          centerX: sendDividerX,
                          dividerIndex: showBatchCols ? 3 : 1,
                        ),
                      ],
                    ),
                  ),

                  // 表格主体
                  Expanded(
                    child: Listener(
                      key: _bodyKey,
                      behavior: HitTestBehavior.opaque,
                      onPointerMove: _handleBodyPointerMove,
                      onPointerUp: _endCtrlDrag,
                      onPointerCancel: _endCtrlDrag,
                      child: GestureDetector(
                        key: const ValueKey('quick-command-body'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (_suppressNextBodyTap) {
                            _suppressNextBodyTap = false;
                            return;
                          }
                          if (!_isMultiSelectModifierPressed &&
                              _selectedIndices.value.isNotEmpty) {
                            _selectedIndices.value = const <int>{};
                          }
                        },
                        onSecondaryTapUp: (e) =>
                            _openContextMenu(e.globalPosition),
                        child: filtered.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        all.isEmpty
                                            ? l10n.qcEmptyList
                                            : l10n.qcNoMatching,
                                        style: fluentText(
                                          size: FluentFontSizes.bodySm,
                                          color: tokens.textSecondary,
                                        ),
                                      ),
                                      if (all.isEmpty && !_editorOpen) ...[
                                        const SizedBox(height: 8),
                                        FluentButton(
                                          key: const ValueKey(
                                            'quick-command-empty-add',
                                          ),
                                          icon: FluentAppIcons.add,
                                          label: l10n.qcCreateCommand,
                                          size: FluentButtonSize.sm,
                                          onPressed: openEditor,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              )
                            : FluentScrollbar(
                                controller: _listScrollController,
                                child: ScrollConfiguration(
                                  behavior: ScrollConfiguration.of(context)
                                      .copyWith(scrollbars: false),
                                  child: ListView.builder(
                                    key: const PageStorageKey(
                                      'quick-command-scroll',
                                    ),
                                    controller: _listScrollController,
                                    primary: false,
                                    itemExtent: _rowHeight,
                                    padding: const EdgeInsets.only(
                                      right: _scrollbarWidth,
                                    ),
                                    itemCount: filtered.length,
                                    itemBuilder: (context, rowIdx) {
                                      final (index, cmd) = filtered[rowIdx];
                                      final isBatchActive =
                                          _batchRunning &&
                                          _activeBatchIndex == index;
                                      final isEditingRow =
                                          _editorOpen && _editingIndex == index;
                                      final trimmedName = cmd.name.trim();
                                      final rowContent = Row(
                                        children: [
                                          // 启用复选框（独立单击切换）
                                          SizedBox(
                                            width: _checkColWidth,
                                            child: Center(
                                              child: QuickCommandCheckbox(
                                                key: ValueKey(
                                                  'quick-command-enable-$index',
                                                ),
                                                checked: cmd.enabled,
                                                onChanged: () =>
                                                    _catalog.update(
                                                      index,
                                                      cmd.copyWith(
                                                        enabled: !cmd.enabled,
                                                      ),
                                                    ),
                                              ),
                                            ),
                                          ),
                                          _vDivider(borderColor),
                                          // 类型 + 延迟 + 重复 + 数据（零延迟单击选中 / 双击内嵌编辑 / 右键菜单）
                                          Expanded(
                                            child: Listener(
                                              behavior: HitTestBehavior.opaque,
                                              onPointerDown: (e) =>
                                                  _handleRowPointerDown(
                                                    e,
                                                    rowIdx,
                                                    index,
                                                    cmd,
                                                  ),
                                              child: GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: () {},
                                                onSecondaryTapUp: (e) {
                                                  if (!_selectedIndices.value
                                                      .contains(index)) {
                                                    _selectedIndices.value = {
                                                      index,
                                                    };
                                                  }
                                                  _openContextMenu(
                                                    e.globalPosition,
                                                    index: index,
                                                    cmd: cmd,
                                                  );
                                                },
                                                child: Row(
                                                  children: [
                                                    // 类型列（仅显示 T/H/F 微标）
                                                    SizedBox(
                                                      width: typeW,
                                                      child: Center(
                                                        child: FluentTooltip(
                                                          message:
                                                              '${cmd.kind.code} · ${switch (cmd.kind) { QuickCommandKind.text => l10n.qcKindText, QuickCommandKind.hex => 'HEX', QuickCommandKind.file => l10n.qcKindFile }}',
                                                          child:
                                                              _ModeMicroBadge(
                                                                kind: cmd.kind,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                    if (showBatchCols) ...[
                                                      _vDivider(borderColor),
                                                      SizedBox(
                                                        width: delayW,
                                                        child: FluentTooltip(
                                                          message:
                                                              l10n.qcDelayCellTooltip(
                                                                cmd.delayMs,
                                                              ),
                                                          child: Center(
                                                            child: Text(
                                                              '${cmd.delayMs}',
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: fluentMono(
                                                                size: FluentFontSizes
                                                                    .bodySm,
                                                                color: tokens
                                                                    .textSecondary,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      _vDivider(borderColor),
                                                      SizedBox(
                                                        width: repeatW,
                                                        child: FluentTooltip(
                                                          message:
                                                              l10n.qcRepeatCellTooltip(
                                                                cmd.repeatCount,
                                                              ),
                                                          child: Center(
                                                            child: Text(
                                                              '${cmd.repeatCount}',
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: fluentMono(
                                                                size: FluentFontSizes
                                                                    .bodySm,
                                                                color: tokens
                                                                    .textSecondary,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                    _vDivider(borderColor),
                                                    // 数据列
                                                    Expanded(
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 5,
                                                            ),
                                                        child: FluentTooltip(
                                                          message:
                                                              _formatTooltip(
                                                                index,
                                                                cmd,
                                                                l10n,
                                                              ),
                                                          child: Text(
                                                            _displayData(
                                                              cmd,
                                                              l10n,
                                                            ),
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: fluentMono(
                                                              size: FluentFontSizes
                                                                  .monoCompact,
                                                              color: tokens
                                                                  .textPrimary,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                          _vDivider(borderColor),
                                          // 一键发送按钮（有名称显示名称，留空显示发送图标；未选择接口时不可发送）
                                          SizedBox(
                                            width: sendW,
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 3,
                                                  ),
                                              child: FluentTooltip(
                                                message: !hasSelectedTarget
                                                    ? l10n.qcSelectInterfaceFirstTooltip
                                                    : (trimmedName.isNotEmpty
                                                          ? l10n.qcSendNamedTooltip(
                                                              trimmedName,
                                                            )
                                                          : (cmd.isFile
                                                                ? l10n.qcSendFileWithProtocolTooltip
                                                                : l10n.qcSendToSelectedTooltip)),
                                                child: SizedBox(
                                                  height: 20,
                                                  child: FluentInteraction(
                                                    key: ValueKey(
                                                      'quick-command-send-$index',
                                                    ),
                                                    variant:
                                                        FluentInteractionVariant
                                                            .standard,
                                                    semanticsButton: true,
                                                    borderRadius: FluentRadius
                                                        .controlBorder,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 4,
                                                    ),
                                                    onTap: hasSelectedTarget
                                                        ? () => unawaited(
                                                            _sendCommand(cmd),
                                                          )
                                                        : null,
                                                    child: Center(
                                                      child: trimmedName
                                                              .isNotEmpty
                                                          ? Text(
                                                              trimmedName,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: fluentText(
                                                                size: FluentFontSizes
                                                                    .bodySm,
                                                                weight:
                                                                    FontWeight
                                                                        .w500,
                                                                color: hasSelectedTarget
                                                                    ? tokens
                                                                          .textPrimary
                                                                    : tokens
                                                                          .textDisabled,
                                                              ),
                                                            )
                                                          : Icon(
                                                              cmd.isFile
                                                                  ? FluentAppIcons
                                                                        .documentUpload
                                                                  : FluentAppIcons
                                                                        .send,
                                                              size: 13.5,
                                                              color: hasSelectedTarget
                                                                  ? tokens
                                                                        .accentPrimary
                                                                  : tokens
                                                                        .textDisabled,
                                                            ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      );

                                      return ValueListenableBuilder<Set<int>>(
                                        valueListenable: _selectedIndices,
                                        child: rowContent,
                                        builder: (context, selectedSet, child) {
                                          final selected = selectedSet.contains(
                                            index,
                                          );
                                          final rowColor = isBatchActive
                                              ? tokens.accentSelectedPressed
                                              : (isEditingRow || selected)
                                              ? tokens.accentSubtle
                                              : (rowIdx.isOdd
                                                    ? Color.alphaBlend(
                                                        tokens.surfaceZebraAlt,
                                                        tokens.bgSidebar,
                                                      )
                                                    : tokens.bgSidebar);
                                          return Container(
                                            key: ValueKey(
                                              'quick-command-row-$index',
                                            ),
                                            height: _rowHeight,
                                            decoration: BoxDecoration(
                                              color: rowColor,
                                              border: Border(
                                                bottom: BorderSide(
                                                  color: borderColor,
                                                ),
                                              ),
                                            ),
                                            child: child,
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),

                  // 底部区：展开内嵌编辑器时显示固定尺寸「添加/编辑数据项」，收起时显示批量发送控制栏
                  if (_editorOpen)
                    SizedBox(
                      height: editorHeight,
                      child: QuickCommandEditor(
                        key: ValueKey('inline-editor-$_editorVersion'),
                        initial: _editingInitial,
                        initialKind: _editingInitialKind,
                        sequenceHint:
                            ((_editingIndex ?? _catalog.commands.length) + 1)
                                .toString()
                                .padLeft(2, '0'),
                        onSave: _saveEditedCommand,
                        onCancel: _closeEditor,
                      ),
                    )
                  else
                    Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: tokens.bgControl,
                        border: Border(top: BorderSide(color: borderColor)),
                      ),
                      child: Row(
                        children: [
                          // 循环模式（单次 / 循环）
                          FluentMenuButton<QuickCommandBatchLoopMode>(
                            key: const ValueKey('quick-command-batch-mode'),
                            enabled: !_batchRunning,
                            minWidth: 96,
                            maxWidth: 140,
                            onSelected: _runner.setLoopMode,
                            entries: [
                              for (final mode
                                  in QuickCommandBatchLoopMode.values)
                                FluentMenuItem<QuickCommandBatchLoopMode>(
                                  value: mode,
                                  label: switch (mode) {
                                    QuickCommandBatchLoopMode.once =>
                                      l10n.qcBatchLoopOnce,
                                    QuickCommandBatchLoopMode.infinite =>
                                      l10n.qcBatchLoopInfinite,
                                  },
                                  selected: mode == _runner.loopMode,
                                ),
                            ],
                            child: Container(
                              height: 24,
                              padding: const EdgeInsets.only(left: 6, right: 3),
                              decoration: BoxDecoration(
                                color: tokens.bgSidebar,
                                borderRadius: FluentRadius.controlBorder,
                                border: Border.all(color: borderColor),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _runner.loopMode ==
                                            QuickCommandBatchLoopMode.once
                                        ? l10n.qcModeSingle
                                        : l10n.qcModeLoop,
                                    style: fluentText(
                                      size: FluentFontSizes.bodySm,
                                      color: _batchRunning
                                          ? tokens.textDisabled
                                          : tokens.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    FluentAppIcons.chevronDown,
                                    size: 12,
                                    color: _batchRunning
                                        ? tokens.textDisabled
                                        : tokens.textSecondary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),

                          // 接口多选下拉（常规显示已选择接口数量，点击弹出复选框 + 可用接口列表）
                          FluentMenuButton<void>(
                            key: const ValueKey('quick-command-target-picker'),
                            enabled: !_batchRunning,
                            tooltip: hasSelectedTarget
                                ? l10n.qcSelectedInterfacesTooltip(
                                    selectedTargets
                                        .map((e) => e.name)
                                        .join(', '),
                                  )
                                : l10n.qcSelectTargetInterfacesTooltip,
                            minWidth: 180,
                            maxWidth: 260,
                            entriesBuilder: _buildTargetEntries,
                            child: Container(
                              height: 24,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              decoration: BoxDecoration(
                                color: hasSelectedTarget
                                    ? tokens.accentSubtle
                                    : tokens.bgSidebar,
                                borderRadius: FluentRadius.controlBorder,
                                border: Border.all(
                                  color: hasSelectedTarget
                                      ? tokens.accentBorder
                                      : borderColor,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    FluentAppIcons.cable,
                                    size: 12.5,
                                    color: hasSelectedTarget
                                        ? tokens.accentPrimary
                                        : tokens.textSecondary,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    l10n.qcInterfaceCount(
                                      selectedTargets.length,
                                    ),
                                    style: fluentText(
                                      size: FluentFontSizes.bodySm,
                                      weight: hasSelectedTarget
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: hasSelectedTarget
                                          ? tokens.textPrimary
                                          : tokens.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),

                          // 启动 / 停止批量发送（未选择接口时不可发送）
                          Expanded(
                            child: FluentTooltip(
                              message: (!hasSelectedTarget && !_batchRunning)
                                  ? l10n.qcSelectOneInterfaceTooltip
                                  : (_batchRunning
                                        ? l10n.qcStopBatchTooltip
                                        : l10n.qcStartBatchTooltip),
                              child: SizedBox(
                                height: 24,
                                child: FluentInteraction(
                                  key: const ValueKey(
                                    'quick-command-batch-toggle',
                                  ),
                                  variant: _batchRunning
                                      ? FluentInteractionVariant.danger
                                      : FluentInteractionVariant.standard,
                                  semanticsButton: true,
                                  borderRadius: FluentRadius.controlBorder,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  onTap: (hasSelectedTarget || _batchRunning)
                                      ? () => unawaited(_toggleBatchSend())
                                      : null,
                                  child: Center(
                                    child: Text(
                                      _batchRunning
                                          ? l10n.qcStop
                                          : l10n.qcActionSend,
                                      overflow: TextOverflow.ellipsis,
                                      style: fluentText(
                                        size: FluentFontSizes.bodySm,
                                        weight: FontWeight.w500,
                                        color:
                                            (hasSelectedTarget || _batchRunning)
                                            ? (_batchRunning
                                                  ? tokens.statusError
                                                  : tokens.textPrimary)
                                            : tokens.textDisabled,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ModeMicroBadge extends StatelessWidget {
  const _ModeMicroBadge({required this.kind});

  final QuickCommandKind kind;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final fg = switch (kind) {
      QuickCommandKind.text => tokens.statusSuccess,
      QuickCommandKind.hex => tokens.accentPrimary,
      QuickCommandKind.file => tokens.statusWarning,
    };
    return Container(
      width: 15,
      height: 15,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: fg.withValues(alpha: 0.45), width: 0.7),
      ),
      child: Text(
        kind.code,
        style: fluentMono(
          size: FluentFontSizes.badgeCompact,
          weight: FontWeight.w700,
          height: 1.0,
          color: fg,
        ),
      ),
    );
  }
}
