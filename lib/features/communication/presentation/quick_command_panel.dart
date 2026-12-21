import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../../shared/fluent/fluent.dart';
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
    final all = _catalog.commands;
    final copies = <SessionQuickCommand>[];
    for (final i in indices) {
      if (i < 0 || i >= all.length) continue;
      final cmd = all[i];
      copies.add(
        cmd.copyWith(name: cmd.name.trim().isEmpty ? '' : '${cmd.name} 副本'),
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
    final confirmed = await showFluentDialog<bool>(
      context: context,
      builder: (context) => FluentDialog(
        title: const Text('清空快捷指令'),
        content: Text('确定清空全部 ${_catalog.commands.length} 条快捷指令吗？'),
        actions: [
          FluentButton(
            label: '取消',
            variant: FluentButtonVariant.subtle,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          FluentButton(
            key: const ValueKey('quick-command-clear-confirm'),
            label: '清空',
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
    try {
      await _catalog.saveNow();
      if (mounted) {
        showFluentToast('快捷指令配置已保存', kind: FluentToastKind.success);
      }
    } catch (error) {
      if (mounted) {
        showFluentToast('保存快捷指令失败：$error', kind: FluentToastKind.error);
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
            label: '发送',
            onTap: () => unawaited(_sendCommand(targetCmd)),
          ),
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-edit'),
            label: '编辑',
            onTap: () => openEditor(index: targetIdx, initial: targetCmd),
          ),
        ],
        FluentMenuItem<void>(
          key: const ValueKey('quick-cmd-menu-duplicate'),
          label: isMulti ? '复制 (${batchTargets.length}项)' : '复制',
          onTap: () => _duplicateCommands(batchTargets),
        ),
        FluentMenuItem<void>(
          key: const ValueKey('quick-cmd-menu-delete'),
          label: isMulti ? '删除 (${batchTargets.length}项)' : '删除',
          danger: true,
          onTap: () => _deleteCommands(batchTargets),
        ),
        const FluentMenuDivider<void>(),
      ],
      FluentMenuSubmenu<void>(
        key: const ValueKey('quick-cmd-menu-new'),
        label: '新建(N)',
        minWidth: 160,
        children: [
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-new-text'),
            label: '字符串值...',
            onTap: () => openEditor(initialKind: QuickCommandKind.text),
          ),
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-new-hex'),
            label: '十六进制值...',
            onTap: () => openEditor(initialKind: QuickCommandKind.hex),
          ),
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-new-file'),
            label: '文件数据源...',
            onTap: () => openEditor(initialKind: QuickCommandKind.file),
          ),
        ],
      ),
      FluentMenuItem<void>(
        key: const ValueKey('quick-cmd-menu-find'),
        label: '查找(F)...',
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
        label: '清空(E)',
        enabled: hasItems,
        onTap: hasItems ? () => unawaited(_confirmClear()) : null,
      ),
      const FluentMenuDivider<void>(),
      FluentMenuSubmenu<void>(
        key: const ValueKey('quick-cmd-menu-sort'),
        label: '排序(T)',
        minWidth: 148,
        children: [
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-sort-asc'),
            label: '按名称升序',
            enabled: hasItems,
            onTap: hasItems
                ? () => _sortCommands(QuickCommandSortMode.nameAsc)
                : null,
          ),
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-sort-desc'),
            label: '按名称降序',
            enabled: hasItems,
            onTap: hasItems
                ? () => _sortCommands(QuickCommandSortMode.nameDesc)
                : null,
          ),
          FluentMenuItem<void>(
            key: const ValueKey('quick-cmd-menu-sort-kind'),
            label: '按类型排序',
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
        label: '保存(S)',
        onTap: () => unawaited(_saveNow()),
      ),
      FluentMenuItem<void>(
        key: const ValueKey('quick-cmd-menu-import'),
        label: '导入(I)...',
        onTap: () => unawaited(_importCommands()),
      ),
      FluentMenuItem<void>(
        key: const ValueKey('quick-cmd-menu-export'),
        label: '导出(E)...',
        onTap: () => unawaited(_exportCommands()),
      ),
    ];
  }

  List<FluentMenuEntry<void>> _buildTargetEntries() {
    final availableTargets = _runner.availableTargets;
    final selectedTargets = _runner.selectedTargets;
    if (availableTargets.isEmpty) {
      return const [
        FluentMenuItem<void>(
          label: '暂无可用接口（请先连接会话）',
          enabled: false,
        ),
      ];
    }
    return [
      if (availableTargets.length > 1) ...[
        FluentMenuItem<void>(
          label: '全部可用接口 (${availableTargets.length})',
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

  String _displayData(SessionQuickCommand cmd) {
    if (cmd.isFile) {
      final path = (cmd.filePath ?? cmd.payload).trim();
      return path.isEmpty ? '(未选择文件)' : p.basename(path);
    }
    return cmd.payload;
  }

  String _formatTooltip(int index, SessionQuickCommand cmd) {
    final title = cmd.displayName(index);
    final batchInfo = '延迟 ${cmd.delayMs}ms · 重复 ${cmd.repeatCount} 次';
    if (cmd.isFile) {
      final path = (cmd.filePath ?? cmd.payload).trim();
      final proto = _resolveProtocol(cmd);
      final protoLabel = proto?.name ?? '未选择协议（原协议已删除）';
      return '$title [${cmd.kind.code} · $protoLabel] ($batchInfo)\n$path';
    }
    final tags = <String>[
      '${cmd.kind.code} · ${cmd.kind.label}',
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
          color: tokens.bgSidebar,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final totalW = constraints.maxWidth;
              final headerStyle = fluentText(
                size: FluentFontSizes.bodySm,
                color: tokens.textSecondary,
              );
              // 以表头（第一行）各列可完整容纳内容的最小宽度作为最小列宽
              final minTypeW = _measureHeaderMinWidth('类型', headerStyle);
              final minDelayW = _measureHeaderMinWidth('延迟', headerStyle);
              final minRepeatW = _measureHeaderMinWidth('重复', headerStyle);
              final minDataW = _measureHeaderMinWidth('数据', headerStyle);
              final minSendW = _measureHeaderMinWidth('发送', headerStyle);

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
                      placeholder: '筛选',
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      suffix: _filter.isNotEmpty
                          ? MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  _filterController.clear();
                                  setState(() => _filter = '');
                                },
                                child: Icon(
                                  FluentAppIcons.close,
                                  size: 12,
                                  color: tokens.textSecondary,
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
                                  message: allEnabled ? '全部取消启用' : '全部启用',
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
                                  '类型',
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
                                    '延迟',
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
                                    '重复',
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
                                  '数据',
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
                                  '发送',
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
                                        all.isEmpty ? '暂无快捷指令' : '无匹配指令',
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
                                          label: '新建快捷指令',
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
                                                              '${cmd.kind.code} · ${cmd.kind.label}',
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
                                                              '发送后延迟 ${cmd.delayMs} ms（双击编辑）',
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
                                                              '重复 ${cmd.repeatCount} 次（双击编辑）',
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
                                                              ),
                                                          child: Text(
                                                            _displayData(cmd),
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
                                                    ? '请先在底部选择至少一个可用接口'
                                                    : (trimmedName.isNotEmpty
                                                          ? '发送「$trimmedName」'
                                                          : (cmd.isFile
                                                                ? '使用协议发送文件'
                                                                : '发送到已选接口')),
                                                child: Opacity(
                                                  opacity: hasSelectedTarget
                                                      ? 1.0
                                                      : 0.45,
                                                  child: MouseRegion(
                                                    cursor: hasSelectedTarget
                                                        ? SystemMouseCursors
                                                              .click
                                                        : SystemMouseCursors
                                                              .basic,
                                                    child: GestureDetector(
                                                      key: ValueKey(
                                                        'quick-command-send-$index',
                                                      ),
                                                      behavior: HitTestBehavior
                                                          .opaque,
                                                      onTap: hasSelectedTarget
                                                          ? () => unawaited(
                                                              _sendCommand(cmd),
                                                            )
                                                          : null,
                                                      child: Container(
                                                        height: 20,
                                                        alignment:
                                                            Alignment.center,
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 4,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color:
                                                              tokens.bgControl,
                                                          borderRadius:
                                                              FluentRadius
                                                                  .controlBorder,
                                                          border: Border.all(
                                                            color: tokens
                                                                .borderSubtle,
                                                          ),
                                                        ),
                                                        child:
                                                            trimmedName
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
                                                                  color: tokens
                                                                      .textPrimary,
                                                                ),
                                                              )
                                                            : Icon(
                                                                cmd.isFile
                                                                    ? FluentAppIcons
                                                                          .documentUpload
                                                                    : FluentAppIcons
                                                                          .send,
                                                                size: 13.5,
                                                                color: tokens
                                                                    .accentPrimary,
                                                              ),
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
                                              ? tokens.accentPrimary.withValues(
                                                  alpha: tokens.isDark
                                                      ? 0.28
                                                      : 0.18,
                                                )
                                              : (isEditingRow || selected)
                                              ? tokens.accentSubtle
                                              : (rowIdx.isOdd
                                                    ? tokens.bgControl
                                                          .withValues(
                                                            alpha: 0.35,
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
                                  label: mode.label,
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
                                        ? '单次'
                                        : '循环',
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
                                ? '已选接口：${selectedTargets.map((e) => e.name).join('、')}'
                                : '点击选择发送接口（未选择时不可发送）',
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
                                    '接口 ${selectedTargets.length}',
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
                                  ? '请先选择至少一个可用接口'
                                  : (_batchRunning ? '停止批量发送' : '启动批量发送'),
                              child: Opacity(
                                opacity: (hasSelectedTarget || _batchRunning)
                                    ? 1.0
                                    : 0.45,
                                child: MouseRegion(
                                  cursor: (hasSelectedTarget || _batchRunning)
                                      ? SystemMouseCursors.click
                                      : SystemMouseCursors.basic,
                                  child: GestureDetector(
                                    key: const ValueKey(
                                      'quick-command-batch-toggle',
                                    ),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: (hasSelectedTarget || _batchRunning)
                                        ? () => unawaited(_toggleBatchSend())
                                        : null,
                                    child: Container(
                                      height: 24,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _batchRunning
                                            ? tokens.statusErrorBg
                                            : tokens.bgControl,
                                        borderRadius:
                                            FluentRadius.controlBorder,
                                        border: Border.all(
                                          color: _batchRunning
                                              ? tokens.statusError.withValues(
                                                  alpha: 0.5,
                                                )
                                              : tokens.borderSubtle,
                                        ),
                                      ),
                                      child: Center(
                                        child: Text(
                                          _batchRunning ? '停止' : '发送',
                                          overflow: TextOverflow.ellipsis,
                                          style: fluentText(
                                            size: FluentFontSizes.bodySm,
                                            weight: FontWeight.w500,
                                            color: _batchRunning
                                                ? tokens.statusError
                                                : tokens.textPrimary,
                                          ),
                                        ),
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
