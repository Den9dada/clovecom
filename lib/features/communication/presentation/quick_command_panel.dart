import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../../shared/design_system/theme/traework_theme.dart';
import '../../protocol_editor/protocol_editor.dart';
import '../application/communication_sessions.dart';
import '../application/quick_command_catalog.dart';
import '../application/quick_command_runner.dart';
import 'quick_command_file_actions.dart';
import 'quick_command_checkbox.dart';
import 'quick_command_editor.dart';
import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/widgets/ds_toast.dart';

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
  final MenuController _menuController = MenuController();
  final MenuController _targetMenuController = MenuController();
  final GlobalKey _menuAnchorKey = GlobalKey();
  final GlobalKey _bodyKey = GlobalKey();
  final ValueNotifier<Set<int>> _selectedIndices = ValueNotifier<Set<int>>(
    const <int>{},
  );
  String _filter = '';
  int? _menuTargetIndex;
  SessionQuickCommand? _menuTargetCommand;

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
      if (widget.runner == null && !identical(oldWidget.sessions, widget.sessions)) {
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
    return Theme.of(context).platform == TargetPlatform.macOS &&
        keyboard.isMetaPressed;
  }

  List<int> _validSelectedIndices() {
    final len = _catalog.commands.length;
    final list = _selectedIndices.value
        .where((i) => i >= 0 && i < len)
        .toList()
      ..sort();
    return list;
  }

  void _duplicateCommands(List<int> indices) {
    final all = _catalog.commands;
    final copies = <SessionQuickCommand>[];
    for (final i in indices) {
      if (i < 0 || i >= all.length) continue;
      final cmd = all[i];
      copies.add(
        cmd.copyWith(
          name: cmd.name.trim().isEmpty ? '' : '${cmd.name} 副本',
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
      (cmd.protocolId == null ? null : _library?.savedInteraction(cmd.protocolId!));

  Future<bool> _sendCommand(SessionQuickCommand cmd) =>
      _runner.sendCommand(cmd);

  Future<void> _toggleBatchSend() => _runner.toggleBatch();

  void _toggleAllEnabled(bool enable) {
    final all = _catalog.commands;
    if (all.isEmpty) return;
    _catalog.replaceAll([
      for (final cmd in all) cmd.copyWith(enabled: enable),
    ]);
  }

  Future<void> _confirmClear() async {
    if (_catalog.commands.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空快捷指令'),
        content: Text('确定清空全部 ${_catalog.commands.length} 条快捷指令吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            key: const ValueKey('quick-command-clear-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清空'),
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
      if (mounted) showDsToast('快捷指令配置已保存', kind: DsToastKind.success);
    } catch (error) {
      if (mounted) showDsToast('保存快捷指令失败：$error', kind: DsToastKind.error);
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
    setState(() {
      _menuTargetIndex = index;
      _menuTargetCommand = cmd;
    });
    final box = _menuAnchorKey.currentContext?.findRenderObject() as RenderBox?;
    final local = box != null
        ? box.globalToLocal(globalPosition)
        : globalPosition;
    _menuController.open(position: local);
  }

  List<Widget> _buildMenuChildren() {
    final targetIdx = _menuTargetIndex;
    final targetCmd = _menuTargetCommand;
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
          MenuItemButton(
            key: const ValueKey('quick-cmd-menu-send'),
            requestFocusOnHover: false,
            onPressed: () => unawaited(_sendCommand(targetCmd)),
            child: const Text('发送'),
          ),
          MenuItemButton(
            key: const ValueKey('quick-cmd-menu-edit'),
            requestFocusOnHover: false,
            onPressed: () => openEditor(index: targetIdx, initial: targetCmd),
            child: const Text('编辑'),
          ),
        ],
        MenuItemButton(
          key: const ValueKey('quick-cmd-menu-duplicate'),
          requestFocusOnHover: false,
          onPressed: () => _duplicateCommands(batchTargets),
          child: Text(isMulti ? '复制 (${batchTargets.length}项)' : '复制'),
        ),
        MenuItemButton(
          key: const ValueKey('quick-cmd-menu-delete'),
          requestFocusOnHover: false,
          onPressed: () => _deleteCommands(batchTargets),
          child: Text(isMulti ? '删除 (${batchTargets.length}项)' : '删除'),
        ),
        const Divider(height: 1),
      ],
      SubmenuButton(
        key: const ValueKey('quick-cmd-menu-new'),
        menuChildren: [
          ExcludeSemantics(
            child: MenuItemButton(
              key: const ValueKey('quick-cmd-menu-new-text'),
              requestFocusOnHover: false,
              onPressed: () => openEditor(initialKind: QuickCommandKind.text),
              child: const Text('字符串值...'),
            ),
          ),
          ExcludeSemantics(
            child: MenuItemButton(
              key: const ValueKey('quick-cmd-menu-new-hex'),
              requestFocusOnHover: false,
              onPressed: () => openEditor(initialKind: QuickCommandKind.hex),
              child: const Text('十六进制值...'),
            ),
          ),
          ExcludeSemantics(
            child: MenuItemButton(
              key: const ValueKey('quick-cmd-menu-new-file'),
              requestFocusOnHover: false,
              onPressed: () => openEditor(initialKind: QuickCommandKind.file),
              child: const Text('文件数据源...'),
            ),
          ),
        ],
        child: const Text('新建(N)'),
      ),
      MenuItemButton(
        key: const ValueKey('quick-cmd-menu-find'),
        requestFocusOnHover: false,
        trailingIcon: Text(
          'Ctrl+F',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        onPressed: _focusFilter,
        child: const Text('查找(F)...'),
      ),
      MenuItemButton(
        key: const ValueKey('quick-cmd-menu-clear'),
        requestFocusOnHover: false,
        onPressed: hasItems ? () => unawaited(_confirmClear()) : null,
        child: const Text('清空(E)'),
      ),
      const Divider(height: 1),
      SubmenuButton(
        key: const ValueKey('quick-cmd-menu-sort'),
        menuChildren: [
          ExcludeSemantics(
            child: MenuItemButton(
              key: const ValueKey('quick-cmd-menu-sort-asc'),
              requestFocusOnHover: false,
              onPressed: hasItems
                  ? () => _sortCommands(QuickCommandSortMode.nameAsc)
                  : null,
              child: const Text('按名称升序'),
            ),
          ),
          ExcludeSemantics(
            child: MenuItemButton(
              key: const ValueKey('quick-cmd-menu-sort-desc'),
              requestFocusOnHover: false,
              onPressed: hasItems
                  ? () => _sortCommands(QuickCommandSortMode.nameDesc)
                  : null,
              child: const Text('按名称降序'),
            ),
          ),
          ExcludeSemantics(
            child: MenuItemButton(
              key: const ValueKey('quick-cmd-menu-sort-kind'),
              requestFocusOnHover: false,
              onPressed: hasItems
                  ? () => _sortCommands(QuickCommandSortMode.kind)
                  : null,
              child: const Text('按类型排序'),
            ),
          ),
        ],
        child: const Text('排序(T)'),
      ),
      const Divider(height: 1),
      MenuItemButton(
        key: const ValueKey('quick-cmd-menu-save'),
        requestFocusOnHover: false,
        onPressed: () => unawaited(_saveNow()),
        child: const Text('保存(S)'),
      ),
      MenuItemButton(
        key: const ValueKey('quick-cmd-menu-import'),
        requestFocusOnHover: false,
        onPressed: () => unawaited(_importCommands()),
        child: const Text('导入(I)...'),
      ),
      MenuItemButton(
        key: const ValueKey('quick-cmd-menu-export'),
        requestFocusOnHover: false,
        onPressed: () => unawaited(_exportCommands()),
        child: const Text('导出(E)...'),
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

  double _measureHeaderMinWidth(String label, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width.ceilToDouble() + _headerHorizontalPadding;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final borderColor = colors.outlineVariant.withValues(alpha: 0.5);
    final all = _catalog.commands;
    final availableTargets = _runner.availableTargets;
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
        child: Stack(
          key: _menuAnchorKey,
          fit: StackFit.expand,
          children: [
            Material(
              key: const ValueKey('quick-command-panel'),
              color: colors.surfaceContainerLow,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final totalW = constraints.maxWidth;
                final headerStyle = theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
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

                final editorHeight = constraints.maxHeight < 240
                    ? (constraints.maxHeight * 0.72).clamp(150.0, 194.0)
                    : 194.0;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 筛选栏
                    Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        border: Border(bottom: BorderSide(color: borderColor)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('quick-command-filter'),
                              controller: _filterController,
                              focusNode: _filterFocusNode,
                              style: theme.textTheme.bodySmall,
                              decoration: InputDecoration(
                                hintText: '筛选',
                                hintStyle: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant.withValues(
                                    alpha: 0.65,
                                  ),
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                              ),
                              onChanged: (v) => setState(() => _filter = v),
                            ),
                          ),
                          if (_filter.isNotEmpty)
                            InkWell(
                              onTap: () {
                                _filterController.clear();
                                setState(() => _filter = '');
                              },
                              child: Icon(
                                Icons.close,
                                size: 13,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),

                    // 表头（启用 | 类型 | 延迟 | 重复 | 数据 | 发送，支持各列拖拽拉伸）
                    Container(
                      height: 24,
                      decoration: BoxDecoration(
                        color: colors.surfaceContainer,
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
                                  child: Tooltip(
                                    message: allEnabled ? '全部取消启用' : '全部启用',
                                    child: QuickCommandCheckbox(
                                      key: const ValueKey(
                                        'quick-command-enable-all',
                                      ),
                                      checked: allEnabled,
                                      indeterminate: someEnabled,
                                      onChanged: all.isEmpty
                                          ? null
                                          : () =>
                                                _toggleAllEnabled(!allEnabled),
                                    ),
                                  ),
                                ),
                              ),
                              VerticalDivider(
                                width: 1,
                                thickness: 1,
                                color: borderColor,
                              ),
                              SizedBox(
                                width: typeW,
                                child: Center(
                                  child: Text(
                                    '类型',
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                              if (showBatchCols) ...[
                                VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  color: borderColor,
                                ),
                                SizedBox(
                                  width: delayW,
                                  child: Center(
                                    child: Text(
                                      '延迟',
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                ),
                                VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  color: borderColor,
                                ),
                                SizedBox(
                                  width: repeatW,
                                  child: Center(
                                    child: Text(
                                      '重复',
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                ),
                              ],
                              VerticalDivider(
                                width: 1,
                                thickness: 1,
                                color: borderColor,
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  child: Text(
                                    '数据',
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                              VerticalDivider(
                                width: 1,
                                thickness: 1,
                                color: borderColor,
                              ),
                              SizedBox(
                                width: sendW,
                                child: Center(
                                  child: Text(
                                    '发送',
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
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
                              key: const ValueKey(
                                'quick-cmd-col-resize-repeat',
                              ),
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
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                      if (all.isEmpty && !_editorOpen) ...[
                                        const SizedBox(height: 8),
                                        OutlinedButton.icon(
                                          key: const ValueKey(
                                            'quick-command-empty-add',
                                          ),
                                          onPressed: openEditor,
                                          icon: const Icon(Icons.add, size: 14),
                                          label: const Text('新建快捷指令'),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              )
                            : Scrollbar(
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
                                      final isDark =
                                          theme.brightness == Brightness.dark;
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
                                          VerticalDivider(
                                            width: 1,
                                            thickness: 1,
                                            color: borderColor,
                                          ),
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
                                                        child: Tooltip(
                                                          excludeFromSemantics:
                                                              true,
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
                                                      VerticalDivider(
                                                        width: 1,
                                                        thickness: 1,
                                                        color: borderColor,
                                                      ),
                                                      SizedBox(
                                                        width: delayW,
                                                        child: Tooltip(
                                                          excludeFromSemantics:
                                                              true,
                                                          message:
                                                              '发送后延迟 ${cmd.delayMs} ms（双击编辑）',
                                                          child: Center(
                                                            child: Text(
                                                              '${cmd.delayMs}',
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontFamily:
                                                                    DesktopTokens
                                                                        .monoFamily,
                                                                fontSize:
                                                                    TraeWorkFontSizes
                                                                        .bodySm,
                                                                color: colors
                                                                    .onSurfaceVariant,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      VerticalDivider(
                                                        width: 1,
                                                        thickness: 1,
                                                        color: borderColor,
                                                      ),
                                                      SizedBox(
                                                        width: repeatW,
                                                        child: Tooltip(
                                                          excludeFromSemantics:
                                                              true,
                                                          message:
                                                              '重复 ${cmd.repeatCount} 次（双击编辑）',
                                                          child: Center(
                                                            child: Text(
                                                              '${cmd.repeatCount}',
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontFamily:
                                                                    DesktopTokens
                                                                        .monoFamily,
                                                                fontSize:
                                                                    TraeWorkFontSizes
                                                                        .bodySm,
                                                                color: colors
                                                                    .onSurfaceVariant,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                    VerticalDivider(
                                                      width: 1,
                                                      thickness: 1,
                                                      color: borderColor,
                                                    ),
                                                    // 数据列
                                                    Expanded(
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 5,
                                                            ),
                                                        child: Tooltip(
                                                          excludeFromSemantics:
                                                              true,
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
                                                            style: TextStyle(
                                                              fontFamily:
                                                                  DesktopTokens
                                                                      .monoFamily,
                                                              fontSize:
                                                                  TraeWorkFontSizes
                                                                      .monoCompact,
                                                              color: colors
                                                                  .onSurface,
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
                                          VerticalDivider(
                                            width: 1,
                                            thickness: 1,
                                            color: borderColor,
                                          ),
                                          // 一键发送按钮（宽度始终略小于列宽；有名称显示名称，留空显示发送图标；未选择接口时不可发送）
                                          SizedBox(
                                            width: sendW,
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 3,
                                                  ),
                                              child: Tooltip(
                                                excludeFromSemantics: true,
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
                                                  child: InkWell(
                                                    key: ValueKey(
                                                      'quick-command-send-$index',
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          4,
                                                        ),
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
                                                        color: colors
                                                            .surfaceContainerHigh,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              4,
                                                            ),
                                                        border: Border.all(
                                                          color: colors
                                                              .outlineVariant,
                                                        ),
                                                      ),
                                                      child:
                                                          trimmedName.isNotEmpty
                                                          ? Text(
                                                              trimmedName,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontSize:
                                                                    TraeWorkFontSizes
                                                                        .bodySm,
                                                                color: colors
                                                                    .onSurface,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w500,
                                                              ),
                                                            )
                                                          : Icon(
                                                              cmd.isFile
                                                                  ? Icons
                                                                        .upload_file_rounded
                                                                  : Icons
                                                                        .shortcut_rounded,
                                                              size: 13.5,
                                                              color: colors
                                                                  .primary,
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
                                              ? colors.primary.withValues(
                                                  alpha: isDark ? 0.28 : 0.18,
                                                )
                                              : (isEditingRow || selected)
                                              ? colors.secondaryContainer
                                              : (rowIdx.isOdd
                                                    ? colors.surfaceContainer
                                                          .withValues(
                                                            alpha: 0.35,
                                                          )
                                                    : colors
                                                          .surfaceContainerLow);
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
                              ((_editingIndex ??
                                          _catalog.commands.length) +
                                      1)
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
                          color: colors.surfaceContainer,
                          border: Border(top: BorderSide(color: borderColor)),
                        ),
                        child: Row(
                          children: [
                            // 循环模式（单次 / 循环）
                            Container(
                              height: 24,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: borderColor),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<QuickCommandBatchLoopMode>(
                                  key: const ValueKey(
                                    'quick-command-batch-mode',
                                  ),
                                  value: _runner.loopMode,
                                  isDense: true,
                                  dropdownColor: context.tokens.bgElevated,
                                  borderRadius: AppRadius.lgBorder,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurface,
                                  ),
                                  iconSize: 14,
                                  selectedItemBuilder: (context) => [
                                    for (final mode
                                        in QuickCommandBatchLoopMode.values)
                                      Center(
                                        child: Text(
                                          mode == QuickCommandBatchLoopMode.once
                                              ? '单次'
                                              : '循环',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: colors.onSurface,
                                              ),
                                        ),
                                      ),
                                  ],
                                  items: [
                                    for (final mode
                                        in QuickCommandBatchLoopMode.values)
                                      DropdownMenuItem(
                                        value: mode,
                                        child: Text(mode.label),
                                      ),
                                  ],
                                  onChanged: _batchRunning
                                      ? null
                                      : (v) {
                                          if (v != null) {
                                            _runner.setLoopMode(v);
                                          }
                                        },
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),

                            // 接口多选下拉（常规显示已选择接口数量，点击弹出复选框 + 可用接口列表）
                            MenuAnchor(
                              controller: _targetMenuController,
                              menuChildren: [
                                if (availableTargets.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Text(
                                      '暂无可用接口（请先连接会话）',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  )
                                else ...[
                                  if (availableTargets.length > 1) ...[
                                    InkWell(
                                      onTap: _runner.toggleAllAvailableTargets,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            QuickCommandCheckbox(
                                              checked:
                                                  selectedTargets.length ==
                                                  availableTargets.length,
                                              indeterminate:
                                                  selectedTargets.isNotEmpty &&
                                                  selectedTargets.length <
                                                      availableTargets.length,
                                              onChanged: null,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              '全部可用接口 (${availableTargets.length})',
                                              style: theme.textTheme.labelSmall
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const Divider(height: 1),
                                  ],
                                  for (final conn in availableTargets)
                                    InkWell(
                                      key: ValueKey(
                                        'quick-command-target-${conn.id}',
                                      ),
                                      onTap: () =>
                                          _runner.toggleTarget(conn.id),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            QuickCommandCheckbox(
                                              checked: _runner.selectedTargetIds
                                                  .contains(conn.id),
                                              onChanged: null,
                                            ),
                                            const SizedBox(width: 8),
                                            ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxWidth: 160,
                                              ),
                                              child: Text(
                                                conn.name,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: colors.onSurface,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ],
                              child: Tooltip(
                                message: hasSelectedTarget
                                    ? '已选接口：${selectedTargets.map((e) => e.name).join('、')}'
                                    : '点击选择发送接口（未选择时不可发送）',
                                child: SizedBox(
                                  height: 24,
                                  child: InkWell(
                                    key: const ValueKey(
                                      'quick-command-target-picker',
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                    onTap: _batchRunning
                                        ? null
                                        : () {
                                            if (_targetMenuController.isOpen) {
                                              _targetMenuController.close();
                                            } else {
                                              _targetMenuController.open();
                                            }
                                          },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: hasSelectedTarget
                                            ? colors.secondaryContainer
                                            : colors.surfaceContainerLow,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: hasSelectedTarget
                                              ? colors.primary.withValues(
                                                  alpha: 0.45,
                                                )
                                              : borderColor,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.cable_rounded,
                                            size: 12.5,
                                            color: hasSelectedTarget
                                                ? colors.primary
                                                : colors.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 3),
                                          Text(
                                            '接口 ${selectedTargets.length}',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color: hasSelectedTarget
                                                      ? colors.onSurface
                                                      : colors.onSurfaceVariant,
                                                  fontWeight: hasSelectedTarget
                                                      ? FontWeight.w600
                                                      : FontWeight.w400,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),

                            // 启动 / 停止批量发送（未选择接口时不可发送）
                            Expanded(
                              child: Tooltip(
                                message: (!hasSelectedTarget && !_batchRunning)
                                    ? '请先选择至少一个可用接口'
                                    : (_batchRunning ? '停止批量发送' : '启动批量发送'),
                                child: Opacity(
                                  opacity: (hasSelectedTarget || _batchRunning)
                                      ? 1.0
                                      : 0.45,
                                  child: SizedBox(
                                    height: 24,
                                    child: InkWell(
                                      key: const ValueKey(
                                        'quick-command-batch-toggle',
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                      onTap:
                                          (hasSelectedTarget || _batchRunning)
                                          ? () => unawaited(_toggleBatchSend())
                                          : null,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _batchRunning
                                              ? colors.errorContainer
                                              : colors.surfaceContainerHigh,
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                          border: Border.all(
                                            color: _batchRunning
                                                ? colors.error.withValues(
                                                    alpha: 0.5,
                                                  )
                                                : colors.outlineVariant,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Container(
                                              width: 7,
                                              height: 7,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: _batchRunning
                                                    ? context
                                                          .tokens
                                                          .statusSuccess
                                                    : context.tokens.textMuted,
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            Flexible(
                                              child: Text(
                                                _batchRunning
                                                    ? '停止批量发送'
                                                    : '启动批量发送',
                                                overflow: TextOverflow.ellipsis,
                                                style: theme
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      color: _batchRunning
                                                          ? colors
                                                                .onErrorContainer
                                                          : colors.onSurface,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                              ),
                                            ),
                                          ],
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
            Positioned(
              left: 0,
              top: 0,
              width: 1,
              height: 1,
              child: MenuAnchor(
                controller: _menuController,
                menuChildren: [
                  for (final item in _buildMenuChildren())
                    ExcludeSemantics(child: item),
                ],
                child: const SizedBox.expand(),
              ),
            ),
          ],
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
    final colors = Theme.of(context).colorScheme;
    final fg = switch (kind) {
      QuickCommandKind.text => colors.tertiary,
      QuickCommandKind.hex => colors.primary,
      QuickCommandKind.file => colors.secondary,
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
        style: TextStyle(
          fontFamily: DesktopTokens.monoFamily,
          fontSize: TraeWorkFontSizes.badgeCompact,
          fontWeight: FontWeight.w700,
          height: 1.0,
          color: fg,
        ),
      ),
    );
  }
}
