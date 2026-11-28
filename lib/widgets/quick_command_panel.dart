import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../services/protocol_library.dart';
import '../src/application/communication_runtime.dart';
import '../src/application/communication_sessions.dart';
import '../src/application/quick_commands_store.dart';
import '../src/application/raw_binary_lua_source.dart';
import '../src/application/session_send_codec.dart';
import '../src/core/interaction_protocol.dart';
import '../src/terminal/terminal_session_controller.dart';
import '../ui/desktop_theme.dart';
import '../ui/widgets/ds_toast.dart';
import '../utils/file_picker_compat.dart';

enum _BatchLoopMode {
  once('单次执行'),
  infinite('无限循环');

  const _BatchLoopMode(this.label);
  final String label;
}

/// 右侧边栏「快捷指令」表格面板（支持 T/H/F 类型微标、启用复选框、延迟/重复配置、按序号批量发送与内嵌编辑区）。
class QuickCommandPanel extends StatefulWidget {
  const QuickCommandPanel({
    super.key,
    required this.sessions,
    this.protocolLibrary,
  });

  final CommunicationSessions sessions;
  final ProtocolLibrary? protocolLibrary;

  @override
  State<QuickCommandPanel> createState() => QuickCommandPanelState();
}

class QuickCommandPanelState extends State<QuickCommandPanel> {
  static const _scrollbarWidth = 10.0;
  static const _checkColWidth = 26.0;
  static const _headerHorizontalPadding = 12.0;

  final TextEditingController _filterController = TextEditingController();
  final FocusNode _filterFocusNode = FocusNode();
  final ScrollController _listScrollController = ScrollController();
  final MenuController _menuController = MenuController();
  final MenuController _targetMenuController = MenuController();
  final GlobalKey _menuAnchorKey = GlobalKey();
  final ValueNotifier<int?> _selectedIndex = ValueNotifier<int?>(null);
  final Set<String> _selectedTargetIds = <String>{};
  String _filter = '';
  int? _menuTargetIndex;
  SessionQuickCommand? _menuTargetCommand;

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

  // 批量发送状态
  _BatchLoopMode _batchLoopMode = _BatchLoopMode.once;
  bool _batchRunning = false;
  int _batchRunToken = 0;
  int? _activeBatchIndex;
  Timer? _batchDelayTimer;
  Completer<void>? _batchDelayCompleter;

  CommunicationSessions get sessions => widget.sessions;

  @override
  void dispose() {
    _stopBatchSend(notify: false);
    _filterController.dispose();
    _filterFocusNode.dispose();
    _listScrollController.dispose();
    _selectedIndex.dispose();
    super.dispose();
  }

  /// 在指令栏底部展开内嵌的新建/编辑面板。
  void openEditor({
    int? index,
    SessionQuickCommand? initial,
    QuickCommandKind? initialKind,
  }) {
    if (index != null) _selectedIndex.value = index;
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
    int index,
    SessionQuickCommand cmd,
  ) {
    if ((event.buttons & kSecondaryMouseButton) != 0) return;
    _selectedIndex.value = index;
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
      sessions.addQuickCommand(result);
      _selectedIndex.value = sessions.quickCommands.length - 1;
      setState(() {
        _editorOpen = false;
        _editingIndex = null;
        _editingInitial = null;
        _editingInitialKind = null;
      });
    } else {
      sessions.updateQuickCommand(editIdx, result);
      _selectedIndex.value = editIdx;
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

  InteractionProtocol? _resolveProtocol(SessionQuickCommand cmd) {
    final library = widget.protocolLibrary;
    if (library == null) return null;
    if (cmd.protocolId != null) {
      final exact = library.savedInteraction(cmd.protocolId!);
      if (exact != null) return exact;
    }
    for (final item in library.savedInteractions) {
      if (item.name == rawBinaryProtocolName) return item;
    }
    return null;
  }

  List<ConnectionSnapshot> _availableTargets() => [
    for (final conn in sessions.connections.values)
      if (conn.connected && sessions[conn.id] != null) conn,
  ];

  List<ConnectionSnapshot> _selectedTargets() => [
    for (final conn in _availableTargets())
      if (_selectedTargetIds.contains(conn.id)) conn,
  ];

  void _toggleTargetSelection(String id) {
    setState(() {
      if (!_selectedTargetIds.remove(id)) {
        _selectedTargetIds.add(id);
      }
    });
  }

  Future<bool> _sendCommand(SessionQuickCommand cmd) async {
    final targets = _selectedTargets();
    if (targets.isEmpty) {
      showDsToast('请先选择至少一个可用接口', kind: DsToastKind.warning);
      return false;
    }

    if (cmd.isFile) {
      var anySucceeded = false;
      for (final conn in targets) {
        final session = sessions[conn.id];
        if (session == null || !conn.connected) continue;
        if (sessions.runtime.taskFor(conn.id) != null) {
          showDsToast(
            '接口「${conn.name}」有协议传输任务独占发送通道，已跳过',
            kind: DsToastKind.warning,
          );
          continue;
        }
        final ok = await _sendFileCommand(session, conn, cmd);
        if (ok) anySucceeded = true;
      }
      return anySucceeded;
    }

    late final Uint8List bytes;
    try {
      bytes = buildSendWireBytes(
        draft: cmd.payload,
        hex: cmd.hex,
        appendCR: cmd.appendCR,
        appendLF: cmd.appendLF,
        checksum: cmd.checksum,
      );
    } on FormatException catch (e) {
      if (mounted) showDsToast(e.message, kind: DsToastKind.error);
      return false;
    }

    var anySucceeded = false;
    for (final conn in targets) {
      final session = sessions[conn.id];
      if (session == null || !conn.connected) continue;
      if (sessions.runtime.taskFor(conn.id) != null) {
        showDsToast(
          '接口「${conn.name}」有协议传输任务独占发送通道，已跳过',
          kind: DsToastKind.warning,
        );
        continue;
      }
      try {
        if (session.display.mode == SessionViewMode.terminal) {
          final ctrl = TerminalSessionController.of(session);
          final res = await ctrl.sendInput(bytes);
          if (!res.succeeded && mounted) {
            showDsToast(
              '${conn.name}：${res.reason ?? '发送失败'}',
              kind: DsToastKind.error,
            );
          } else if (res.succeeded) {
            anySucceeded = true;
          }
        } else {
          final res = await session.write(bytes);
          if (!res.succeeded && mounted) {
            showDsToast(
              '${conn.name}：${res.reason ?? '发送失败'}',
              kind: DsToastKind.error,
            );
          } else if (res.succeeded) {
            anySucceeded = true;
          }
        }
      } catch (e) {
        if (mounted) {
          showDsToast('${conn.name} 发送失败：$e', kind: DsToastKind.error);
        }
      }
    }
    return anySucceeded;
  }

  Future<bool> _sendFileCommand(
    OpenCommunicationSession active,
    ConnectionSnapshot conn,
    SessionQuickCommand cmd,
  ) async {
    final filePath = (cmd.filePath ?? cmd.payload).trim();
    if (filePath.isEmpty) {
      showDsToast('请先为该快捷指令配置文件路径', kind: DsToastKind.warning);
      return false;
    }
    final file = File(filePath);
    if (!await file.exists()) {
      if (mounted) {
        showDsToast('文件不存在：$filePath', kind: DsToastKind.error);
      }
      return false;
    }
    final fileName = p.basename(filePath);
    final library = widget.protocolLibrary;
    final protocol = _resolveProtocol(cmd);

    try {
      if (protocol != null && library != null && conn.definition.serial != null) {
        if (mounted) {
          showDsToast(
            '已使用「${protocol.name}」开始发送 $fileName',
            kind: DsToastKind.success,
          );
        }
        await sessions.runtime.firmwareUpgrades.start(
          connectionId: active.id,
          protocol: protocol,
          runtime: library.runtime,
          load: file.readAsBytes,
          firmwareName: fileName,
        );
        return true;
      } else if (protocol == null || protocol.name == rawBinaryProtocolName) {
        if (mounted) {
          showDsToast('已开始二进制直传：$fileName', kind: DsToastKind.success);
        }
        await active.sendFile(file, fileName);
        return true;
      } else {
        if (mounted) {
          showDsToast(
            '交互协议「${protocol.name}」当前仅支持串口连接',
            kind: DsToastKind.warning,
          );
        }
        return false;
      }
    } catch (e) {
      if (mounted) showDsToast('文件发送失败：$e', kind: DsToastKind.error);
      return false;
    }
  }

  void _cancelBatchDelay() {
    _batchDelayTimer?.cancel();
    _batchDelayTimer = null;
    final completer = _batchDelayCompleter;
    _batchDelayCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  Future<void> _waitBatchDelay(int delayMs) async {
    if (delayMs <= 0) return;
    _cancelBatchDelay();
    final completer = Completer<void>();
    _batchDelayCompleter = completer;
    _batchDelayTimer = Timer(Duration(milliseconds: delayMs), () {
      _batchDelayTimer = null;
      _batchDelayCompleter = null;
      if (!completer.isCompleted) completer.complete();
    });
    await completer.future;
  }

  void _stopBatchSend({bool notify = true}) {
    _batchRunToken++;
    _cancelBatchDelay();
    if (!_batchRunning) return;
    if (notify && mounted) {
      setState(() {
        _batchRunning = false;
        _activeBatchIndex = null;
      });
    } else {
      _batchRunning = false;
      _activeBatchIndex = null;
    }
  }

  Future<void> _toggleBatchSend() async {
    if (_batchRunning) {
      _stopBatchSend();
      return;
    }
    final targets = _selectedTargets();
    if (targets.isEmpty) {
      showDsToast('请先选择至少一个可用接口', kind: DsToastKind.warning);
      return;
    }
    final enabledCount =
        sessions.quickCommands.where((cmd) => cmd.enabled).length;
    if (enabledCount == 0) {
      showDsToast('请先勾选至少一条启用的快捷指令', kind: DsToastKind.warning);
      return;
    }

    final token = ++_batchRunToken;
    setState(() {
      _batchRunning = true;
      _activeBatchIndex = null;
    });

    try {
      while (mounted && _batchRunning && token == _batchRunToken) {
        final commands = sessions.quickCommands;
        final queue = <(int, SessionQuickCommand)>[
          for (var i = 0; i < commands.length; i++)
            if (commands[i].enabled) (i, commands[i]),
        ];
        if (queue.isEmpty) break;

        for (var q = 0; q < queue.length; q++) {
          final (index, cmd) = queue[q];
          final repeats = cmd.repeatCount < 1 ? 1 : cmd.repeatCount;
          for (var r = 0; r < repeats; r++) {
            if (!mounted || !_batchRunning || token != _batchRunToken) return;
            setState(() => _activeBatchIndex = index);
            final ok = await _sendCommand(cmd);
            if (!ok || !mounted || !_batchRunning || token != _batchRunToken) {
              return;
            }
            final isLastSendInRound =
                q == queue.length - 1 && r == repeats - 1;
            final shouldWait =
                cmd.delayMs > 0 &&
                (!isLastSendInRound ||
                    _batchLoopMode == _BatchLoopMode.infinite);
            if (shouldWait) {
              await _waitBatchDelay(cmd.delayMs);
            }
          }
        }

        if (_batchLoopMode == _BatchLoopMode.once) break;
      }
    } finally {
      _cancelBatchDelay();
      if (mounted && token == _batchRunToken) {
        setState(() {
          _batchRunning = false;
          _activeBatchIndex = null;
        });
      }
    }
  }

  void _toggleAllEnabled(bool enable) {
    final all = sessions.quickCommands;
    if (all.isEmpty) return;
    sessions.replaceQuickCommands([
      for (final cmd in all) cmd.copyWith(enabled: enable),
    ]);
  }

  Future<void> _confirmClear() async {
    if (sessions.quickCommands.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空快捷指令'),
        content: Text('确定清空全部 ${sessions.quickCommands.length} 条快捷指令吗？'),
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
      _stopBatchSend();
      _closeEditor();
      sessions.clearQuickCommands();
      _selectedIndex.value = null;
    }
  }

  Future<void> _saveNow() async {
    await sessions.saveQuickCommandsNow();
    if (mounted) {
      showDsToast('快捷指令配置已保存', kind: DsToastKind.success);
    }
  }

  Future<void> _importCommands() async {
    try {
      final picked = await FilePickerCompat.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      final path = picked?.files.firstOrNull?.path;
      if (path == null || path.isEmpty || !mounted) return;
      final raw = await File(path).readAsString();
      final imported = decodeQuickCommandsJson(raw);
      if (!mounted) return;
      if (imported.isEmpty) {
        showDsToast('配置文件中不包含有效的快捷指令', kind: DsToastKind.warning);
        return;
      }
      if (sessions.quickCommands.isEmpty) {
        sessions.replaceQuickCommands(imported);
        showDsToast('已导入 ${imported.length} 条快捷指令', kind: DsToastKind.success);
        return;
      }
      final mode = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('导入快捷指令'),
          content: Text('检测到 ${imported.length} 条快捷指令，请选择导入方式：'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop('append'),
              child: const Text('追加到列表'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop('replace'),
              child: const Text('覆盖当前列表'),
            ),
          ],
        ),
      );
      if (!mounted || mode == null) return;
      if (mode == 'replace') {
        _stopBatchSend();
        _closeEditor();
        sessions.replaceQuickCommands(imported);
        _selectedIndex.value = null;
      } else {
        sessions.appendQuickCommands(imported);
      }
      showDsToast('已导入 ${imported.length} 条快捷指令', kind: DsToastKind.success);
    } catch (e) {
      if (mounted) showDsToast('导入失败：$e', kind: DsToastKind.error);
    }
  }

  Future<void> _exportCommands() async {
    try {
      final savePath = await FilePickerCompat.saveFile(
        fileName: 'quick_commands.json',
        dialogTitle: '导出快捷指令配置',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (savePath == null || savePath.isEmpty || !mounted) return;
      await File(savePath).writeAsString(
        encodeQuickCommandsJson(sessions.quickCommands),
        flush: true,
      );
      if (mounted) {
        showDsToast(
          '已导出 ${sessions.quickCommands.length} 条快捷指令',
          kind: DsToastKind.success,
        );
      }
    } catch (e) {
      if (mounted) showDsToast('导出失败：$e', kind: DsToastKind.error);
    }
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
    final box =
        _menuAnchorKey.currentContext?.findRenderObject() as RenderBox?;
    final local =
        box != null ? box.globalToLocal(globalPosition) : globalPosition;
    _menuController.open(position: local);
  }

  List<Widget> _buildMenuChildren() {
    final targetIdx = _menuTargetIndex;
    final targetCmd = _menuTargetCommand;
    final hasItems = sessions.quickCommands.isNotEmpty;

    return [
      if (targetCmd != null && targetIdx != null) ...[
        MenuItemButton(
          key: const ValueKey('quick-cmd-menu-send'),
          onPressed: () => unawaited(_sendCommand(targetCmd)),
          child: const Text('发送'),
        ),
        MenuItemButton(
          key: const ValueKey('quick-cmd-menu-edit'),
          onPressed: () => openEditor(index: targetIdx, initial: targetCmd),
          child: const Text('编辑'),
        ),
        MenuItemButton(
          key: const ValueKey('quick-cmd-menu-duplicate'),
          onPressed: () {
            sessions.addQuickCommand(
              targetCmd.copyWith(
                name: targetCmd.name.trim().isEmpty
                    ? ''
                    : '${targetCmd.name} 副本',
              ),
            );
          },
          child: const Text('复制'),
        ),
        MenuItemButton(
          key: const ValueKey('quick-cmd-menu-delete'),
          onPressed: () {
            if (_editingIndex == targetIdx) _closeEditor();
            sessions.removeQuickCommand(targetIdx);
            if (_selectedIndex.value == targetIdx) {
              _selectedIndex.value = null;
            }
          },
          child: const Text('删除'),
        ),
        const Divider(height: 1),
      ],
      SubmenuButton(
        key: const ValueKey('quick-cmd-menu-new'),
        menuChildren: [
          MenuItemButton(
            key: const ValueKey('quick-cmd-menu-new-text'),
            onPressed: () => openEditor(initialKind: QuickCommandKind.text),
            child: const Text('字符串值...'),
          ),
          MenuItemButton(
            key: const ValueKey('quick-cmd-menu-new-hex'),
            onPressed: () => openEditor(initialKind: QuickCommandKind.hex),
            child: const Text('十六进制值...'),
          ),
          MenuItemButton(
            key: const ValueKey('quick-cmd-menu-new-file'),
            onPressed: () => openEditor(initialKind: QuickCommandKind.file),
            child: const Text('文件数据源...'),
          ),
        ],
        child: const Text('新建(N)'),
      ),
      MenuItemButton(
        key: const ValueKey('quick-cmd-menu-find'),
        trailingIcon: Text(
          'Ctrl+F',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        onPressed: _focusFilter,
        child: const Text('查找(F)...'),
      ),
      MenuItemButton(
        key: const ValueKey('quick-cmd-menu-clear'),
        onPressed: hasItems ? () => unawaited(_confirmClear()) : null,
        child: const Text('清空(E)'),
      ),
      const Divider(height: 1),
      SubmenuButton(
        key: const ValueKey('quick-cmd-menu-sort'),
        menuChildren: [
          MenuItemButton(
            key: const ValueKey('quick-cmd-menu-sort-asc'),
            onPressed: hasItems
                ? () => sessions.sortQuickCommands(QuickCommandSortMode.nameAsc)
                : null,
            child: const Text('按名称升序'),
          ),
          MenuItemButton(
            key: const ValueKey('quick-cmd-menu-sort-desc'),
            onPressed: hasItems
                ? () =>
                      sessions.sortQuickCommands(QuickCommandSortMode.nameDesc)
                : null,
            child: const Text('按名称降序'),
          ),
          MenuItemButton(
            key: const ValueKey('quick-cmd-menu-sort-kind'),
            onPressed: hasItems
                ? () => sessions.sortQuickCommands(QuickCommandSortMode.kind)
                : null,
            child: const Text('按类型排序'),
          ),
        ],
        child: const Text('排序(T)'),
      ),
      const Divider(height: 1),
      MenuItemButton(
        key: const ValueKey('quick-cmd-menu-save'),
        onPressed: () => unawaited(_saveNow()),
        child: const Text('保存(S)'),
      ),
      MenuItemButton(
        key: const ValueKey('quick-cmd-menu-import'),
        onPressed: () => unawaited(_importCommands()),
        child: const Text('导入(I)...'),
      ),
      MenuItemButton(
        key: const ValueKey('quick-cmd-menu-export'),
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
      final protoLabel = proto?.name ?? rawBinaryProtocolName;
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
    final all = sessions.quickCommands;
    final availableTargets = _availableTargets();
    final selectedTargets = _selectedTargets();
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

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _focusFilter,
      },
      child: Focus(
        canRequestFocus: false,
        child: MenuAnchor(
          key: _menuAnchorKey,
          controller: _menuController,
          menuChildren: _buildMenuChildren(),
          child: Material(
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
                                    child: _CompactCheckBox(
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
                      child: GestureDetector(
                        key: const ValueKey('quick-command-body'),
                        behavior: HitTestBehavior.opaque,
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
                                  behavior: ScrollConfiguration.of(
                                    context,
                                  ).copyWith(scrollbars: false),
                                  child: ListView.builder(
                                    key: const PageStorageKey(
                                      'quick-command-scroll',
                                    ),
                                    controller: _listScrollController,
                                    primary: false,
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
                                              child: _CompactCheckBox(
                                                key: ValueKey(
                                                  'quick-command-enable-$index',
                                                ),
                                                checked: cmd.enabled,
                                                onChanged: () => sessions
                                                    .updateQuickCommand(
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
                                                    index,
                                                    cmd,
                                                  ),
                                              child: GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onSecondaryTapUp: (e) {
                                                  _selectedIndex.value = index;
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
                                                                fontSize: 11,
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
                                                                fontSize: 11,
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
                                                              fontSize: 11.5,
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
                                                                fontSize: 11,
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

                                      return ValueListenableBuilder<int?>(
                                        valueListenable: _selectedIndex,
                                        child: rowContent,
                                        builder: (context, selectedIdx, child) {
                                          final selected = selectedIdx == index;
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
                                            height: 27,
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

                    // 底部区：展开内嵌编辑器时显示固定尺寸「添加/编辑数据项」，收起时显示批量发送控制栏
                    if (_editorOpen)
                      SizedBox(
                        height: editorHeight,
                        child: _InlineQuickCommandEditor(
                          key: ValueKey('inline-editor-$_editorVersion'),
                          initial: _editingInitial,
                          initialKind: _editingInitialKind,
                          protocolLibrary: widget.protocolLibrary,
                          sequenceHint:
                              ((_editingIndex ?? sessions.quickCommands.length) +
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
                                child: DropdownButton<_BatchLoopMode>(
                                  key: const ValueKey(
                                    'quick-command-batch-mode',
                                  ),
                                  value: _batchLoopMode,
                                  isDense: true,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurface,
                                  ),
                                  iconSize: 14,
                                  selectedItemBuilder: (context) => [
                                    for (final mode in _BatchLoopMode.values)
                                      Center(
                                        child: Text(
                                          mode == _BatchLoopMode.once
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
                                    for (final mode in _BatchLoopMode.values)
                                      DropdownMenuItem(
                                        value: mode,
                                        child: Text(mode.label),
                                      ),
                                  ],
                                  onChanged: _batchRunning
                                      ? null
                                      : (v) {
                                          if (v != null) {
                                            setState(() => _batchLoopMode = v);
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
                                      onTap: () {
                                        final allPicked =
                                            selectedTargets.length ==
                                            availableTargets.length;
                                        setState(() {
                                          if (allPicked) {
                                            for (final c in availableTargets) {
                                              _selectedTargetIds.remove(c.id);
                                            }
                                          } else {
                                            for (final c in availableTargets) {
                                              _selectedTargetIds.add(c.id);
                                            }
                                          }
                                        });
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            _CompactCheckBox(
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
                                          _toggleTargetSelection(conn.id),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            _CompactCheckBox(
                                              checked: _selectedTargetIds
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
                                                    ? Colors.green
                                                    : colors.onSurfaceVariant
                                                          .withValues(
                                                            alpha: 0.5,
                                                          ),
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
        ),
      ),
    );
  }
}

class _CompactCheckBox extends StatelessWidget {
  const _CompactCheckBox({
    super.key,
    required this.checked,
    this.indeterminate = false,
    required this.onChanged,
  });

  final bool checked;
  final bool indeterminate;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final active = checked || indeterminate;
    return InkWell(
      onTap: onChanged,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        width: 14,
        height: 14,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? colors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(
            color: onChanged == null
                ? colors.outlineVariant.withValues(alpha: 0.5)
                : (active ? colors.primary : colors.outline),
            width: 1.2,
          ),
        ),
        child: checked
            ? Icon(Icons.check, size: 10.5, color: colors.onPrimary)
            : indeterminate
            ? Icon(Icons.remove, size: 10.5, color: colors.onPrimary)
            : null,
      ),
    );
  }
}

/// 指令类型微标：T（ASCII）/ H（十六进制）/ F（文件）。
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
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          height: 1.0,
          color: fg,
        ),
      ),
    );
  }
}

/// 融入快捷指令栏底部的内嵌新建/编辑区（参考串口助手「添加数据项」面板）。
class _InlineQuickCommandEditor extends StatefulWidget {
  const _InlineQuickCommandEditor({
    super.key,
    this.initial,
    this.initialKind,
    this.protocolLibrary,
    required this.sequenceHint,
    required this.onSave,
    required this.onCancel,
  });

  final SessionQuickCommand? initial;
  final QuickCommandKind? initialKind;
  final ProtocolLibrary? protocolLibrary;
  final String sequenceHint;
  final ValueChanged<SessionQuickCommand> onSave;
  final VoidCallback onCancel;

  @override
  State<_InlineQuickCommandEditor> createState() =>
      _InlineQuickCommandEditorState();
}

class _InlineQuickCommandEditorState extends State<_InlineQuickCommandEditor> {
  static const _builtinRawBinaryId = '__builtin_raw_binary__';
  static const _fieldHeight = 26.0;
  static const _fontSize = 11.5;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _payloadCtrl;
  late final TextEditingController _filePathCtrl;
  late final TextEditingController _delayCtrl;
  late final TextEditingController _repeatCtrl;
  late QuickCommandKind _kind;
  late bool _appendCR;
  late bool _appendLF;
  late SessionSendChecksum _checksum;
  String? _protocolId;

  List<InteractionProtocol> get _protocols =>
      widget.protocolLibrary?.savedInteractions ?? const [];

  String? _defaultProtocolId() {
    final list = _protocols;
    if (list.isEmpty) return _builtinRawBinaryId;
    for (final item in list) {
      if (item.name == rawBinaryProtocolName) return item.id;
    }
    return list.first.id;
  }

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _nameCtrl = TextEditingController(text: init?.name ?? '');
    _payloadCtrl = TextEditingController(
      text: init != null && !init.isFile ? init.payload : '',
    );
    _filePathCtrl = TextEditingController(
      text: init?.filePath ?? (init?.isFile == true ? init!.payload : ''),
    );
    _delayCtrl = TextEditingController(text: '${init?.delayMs ?? 500}');
    _repeatCtrl = TextEditingController(text: '${init?.repeatCount ?? 1}');
    _kind = init?.kind ?? widget.initialKind ?? QuickCommandKind.text;
    _appendCR = init?.appendCR ?? false;
    _appendLF = init?.appendLF ?? false;
    _checksum = init?.checksum ?? SessionSendChecksum.none;
    final availableIds = _protocols.map((e) => e.id).toSet();
    if (init?.protocolId != null && availableIds.contains(init!.protocolId)) {
      _protocolId = init.protocolId;
    } else {
      _protocolId = _defaultProtocolId();
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _payloadCtrl.dispose();
    _filePathCtrl.dispose();
    _delayCtrl.dispose();
    _repeatCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final picked = await FilePickerCompat.pickFiles();
    final path = picked?.files.firstOrNull?.path;
    if (path == null || path.isEmpty || !mounted) return;
    setState(() => _filePathCtrl.text = path);
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final delayMs = int.tryParse(_delayCtrl.text.trim());
    if (delayMs == null || delayMs < 0 || delayMs > 3600000) {
      showDsToast('延时需为 0 ~ 3600000 之间的整数', kind: DsToastKind.warning);
      return;
    }
    final repeatCount = int.tryParse(_repeatCtrl.text.trim());
    if (repeatCount == null || repeatCount < 1 || repeatCount > 999999) {
      showDsToast('重复次数需为不小于 1 的整数', kind: DsToastKind.warning);
      return;
    }
    final preservedEnabled = widget.initial?.enabled ?? false;

    if (_kind == QuickCommandKind.file) {
      final filePath = _filePathCtrl.text.trim();
      if (filePath.isEmpty) {
        showDsToast('请选择或输入本地文件路径', kind: DsToastKind.warning);
        return;
      }
      widget.onSave(
        SessionQuickCommand(
          name: name,
          payload: filePath,
          kind: QuickCommandKind.file,
          filePath: filePath,
          protocolId: _protocolId == _builtinRawBinaryId ? null : _protocolId,
          enabled: preservedEnabled,
          delayMs: delayMs,
          repeatCount: repeatCount,
        ),
      );
      return;
    }

    var payload = _payloadCtrl.text;
    if (_kind == QuickCommandKind.hex) {
      payload = normalizeHexInput(payload);
      if (tryParseHexBytes(payload) == null) {
        showDsToast('HEX 格式不合法，请输入偶数位十六进制字节', kind: DsToastKind.warning);
        return;
      }
    }
    if (payload.isEmpty && !_appendCR && !_appendLF) {
      showDsToast('请输入发送数据或勾选行尾', kind: DsToastKind.warning);
      return;
    }
    widget.onSave(
      SessionQuickCommand(
        name: name,
        payload: payload,
        kind: _kind,
        appendCR: _appendCR,
        appendLF: _appendLF,
        checksum: _checksum,
        enabled: preservedEnabled,
        delayMs: delayMs,
        repeatCount: repeatCount,
      ),
    );
  }

  InputDecoration _singleLineDecoration({
    String? hintText,
    required ColorScheme colors,
    required Color borderColor,
  }) => InputDecoration(
    hintText: hintText,
    hintStyle: TextStyle(
      color: colors.onSurfaceVariant.withValues(alpha: 0.65),
      fontSize: _fontSize,
    ),
    filled: true,
    fillColor: colors.surfaceContainerLow,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(color: borderColor),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(color: borderColor),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(color: colors.primary),
    ),
  );

  Widget _buildTypeChip(QuickCommandKind kind, String label) {
    final colors = Theme.of(context).colorScheme;
    final selected = _kind == kind;
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () => setState(() {
        _kind = kind;
        if (_kind == QuickCommandKind.file && _protocolId == null) {
          _protocolId = _defaultProtocolId();
        }
      }),
      child: Container(
        height: 22,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? colors.secondaryContainer : colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: selected
                ? colors.primary.withValues(alpha: 0.6)
                : colors.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? Icons.radio_button_checked : Icons.radio_button_off,
              size: 12,
              color: selected ? colors.primary : colors.onSurfaceVariant,
            ),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: _fontSize,
                color: selected
                    ? colors.onSecondaryContainer
                    : colors.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final borderColor = colors.outlineVariant.withValues(alpha: 0.6);
    final labelStyle = TextStyle(fontSize: _fontSize, color: colors.onSurface);
    final monoStyle = TextStyle(
      fontFamily: DesktopTokens.monoFamily,
      fontSize: _fontSize,
      color: colors.onSurface,
    );
    final isEdit = widget.initial != null;
    final protocols = _protocols;

    return Container(
      key: const ValueKey('quick-command-inline-editor'),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        border: Border(
          top: BorderSide(
            color: colors.primary.withValues(alpha: 0.45),
            width: 1.2,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 标题 + 类型切换
          SizedBox(
            height: 22,
            child: Row(
              children: [
                Text(
                  isEdit ? '编辑 · ${widget.sequenceHint}' : '添加数据项',
                  style: labelStyle.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildTypeChip(QuickCommandKind.text, 'T 文本'),
                        const SizedBox(width: 3),
                        _buildTypeChip(QuickCommandKind.hex, 'H HEX'),
                        const SizedBox(width: 3),
                        _buildTypeChip(QuickCommandKind.file, 'F 文件'),
                      ],
                    ),
                  ),
                ),
                InkWell(
                  onTap: widget.onCancel,
                  borderRadius: BorderRadius.circular(3),
                  child: Icon(
                    Icons.close,
                    size: 14,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // 名称 / 备注（统一 26px 高度与 11.5 字号）
          SizedBox(
            height: _fieldHeight,
            child: TextField(
              key: const ValueKey('quick-command-name-input'),
              controller: _nameCtrl,
              textAlignVertical: TextAlignVertical.center,
              style: labelStyle,
              decoration: _singleLineDecoration(
                hintText: '名称（选填，留空显示发送图标）',
                colors: colors,
                borderColor: borderColor,
              ),
            ),
          ),
          const SizedBox(height: 6),

          // 中部数据区（撑满固定面板剩余空间，切换 T/H/F 时面板高度不变）
          Expanded(
            child: _kind == QuickCommandKind.file
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: _fieldHeight,
                              child: TextField(
                                key: const ValueKey(
                                  'quick-command-file-path-input',
                                ),
                                controller: _filePathCtrl,
                                textAlignVertical: TextAlignVertical.center,
                                style: monoStyle,
                                decoration: _singleLineDecoration(
                                  hintText: '本地文件路径',
                                  colors: colors,
                                  borderColor: borderColor,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            height: _fieldHeight,
                            child: OutlinedButton(
                              key: const ValueKey('quick-command-pick-file'),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                minimumSize: Size.zero,
                              ),
                              onPressed: () => unawaited(_pickFile()),
                              child: const Text(
                                '浏览',
                                style: TextStyle(fontSize: _fontSize),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Container(
                        height: _fieldHeight,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: borderColor),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            key: const ValueKey(
                              'quick-command-protocol-dropdown',
                            ),
                            value: _protocolId,
                            isExpanded: true,
                            isDense: true,
                            style: labelStyle,
                            items: protocols.isEmpty
                                ? const [
                                    DropdownMenuItem(
                                      value: _builtinRawBinaryId,
                                      child: Text(
                                        '$rawBinaryProtocolName（内置直传）',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ]
                                : [
                                    for (final proto in protocols)
                                      DropdownMenuItem(
                                        value: proto.id,
                                        child: Text(
                                          proto.name,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                            onChanged: (v) {
                              if (v != null) setState(() => _protocolId = v);
                            },
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('quick-command-payload-input'),
                          controller: _payloadCtrl,
                          expands: true,
                          minLines: null,
                          maxLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          style: monoStyle,
                          decoration: InputDecoration(
                            hintText: _kind == QuickCommandKind.hex
                                ? 'HEX 字节（如 42 4C 20 24）'
                                : '发送文本数据',
                            hintStyle: TextStyle(
                              color: colors.onSurfaceVariant.withValues(
                                alpha: 0.65,
                              ),
                              fontSize: _fontSize,
                            ),
                            filled: true,
                            fillColor: colors.surfaceContainerLow,
                            isDense: true,
                            contentPadding: const EdgeInsets.all(6),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(4),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(4),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(4),
                              borderSide: BorderSide(color: colors.primary),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: _fieldHeight,
                        child: Row(
                          children: [
                            _CompactCheckBox(
                              checked: _appendCR,
                              onChanged: () =>
                                  setState(() => _appendCR = !_appendCR),
                            ),
                            const SizedBox(width: 4),
                            Text('CR', style: labelStyle),
                            const SizedBox(width: 10),
                            _CompactCheckBox(
                              checked: _appendLF,
                              onChanged: () =>
                                  setState(() => _appendLF = !_appendLF),
                            ),
                            const SizedBox(width: 4),
                            Text('LF', style: labelStyle),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Container(
                                height: _fieldHeight,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: borderColor),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<SessionSendChecksum>(
                                    value: _checksum,
                                    isExpanded: true,
                                    isDense: true,
                                    style: labelStyle,
                                    iconSize: 15,
                                    items: [
                                      for (final c
                                          in SessionSendChecksum.values)
                                        DropdownMenuItem(
                                          value: c,
                                          child: Text(
                                            c.label,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        setState(() => _checksum = v);
                                      }
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 6),

          // 底行：延时 + 重复 + 取消/保存 同行对齐（统一 26px 高度与 11.5 字号）
          SizedBox(
            height: _fieldHeight,
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('延时', style: labelStyle),
                        const SizedBox(width: 2),
                        SizedBox(
                          width: 40,
                          height: _fieldHeight,
                          child: TextField(
                            key: const ValueKey('quick-command-delay-input'),
                            controller: _delayCtrl,
                            textAlign: TextAlign.center,
                            textAlignVertical: TextAlignVertical.center,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            style: monoStyle,
                            decoration: _singleLineDecoration(
                              colors: colors,
                              borderColor: borderColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Text('ms', style: labelStyle),
                        const SizedBox(width: 5),
                        Text('重复', style: labelStyle),
                        const SizedBox(width: 2),
                        SizedBox(
                          width: 28,
                          height: _fieldHeight,
                          child: TextField(
                            key: const ValueKey('quick-command-repeat-input'),
                            controller: _repeatCtrl,
                            textAlign: TextAlign.center,
                            textAlignVertical: TextAlignVertical.center,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            style: monoStyle,
                            decoration: _singleLineDecoration(
                              colors: colors,
                              borderColor: borderColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  height: _fieldHeight,
                  child: OutlinedButton(
                    key: const ValueKey('quick-command-cancel'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: widget.onCancel,
                    child: const Text(
                      '取消',
                      style: TextStyle(fontSize: _fontSize),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  height: _fieldHeight,
                  child: FilledButton(
                    key: const ValueKey('quick-command-save'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _submit,
                    child: const Text(
                      '保存',
                      style: TextStyle(fontSize: _fontSize),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
