import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../src/application/communication_runtime.dart';
import '../../src/application/communication_sessions.dart';
import '../../ui/widgets/ds_toast.dart';
import '../../utils/file_picker_compat.dart';
import 'session_context_menu.dart';
import 'session_toolbar.dart';

/// 共享会话壳层向当前激活模式视图广播的工作区命令通道。
class SessionPaneCommandBus extends ChangeNotifier {
  int _searchTrigger = 0;
  int _fontSizeTrigger = 0;

  int get searchTrigger => _searchTrigger;
  int get fontSizeTrigger => _fontSizeTrigger;

  void triggerToggleSearch() {
    _searchTrigger++;
    notifyListeners();
  }

  void notifyFontSizeChanged() {
    _fontSizeTrigger++;
    notifyListeners();
  }
}

/// 通信会话共享壳层：统一渲染 32px 精简工具栏、共享快捷键、
/// 串口文件传输菜单与历史/溢出异常 Toast 通知。
class SessionPaneShell extends StatefulWidget {
  const SessionPaneShell({
    super.key,
    required this.session,
    required this.connection,
    required this.saveDisplay,
    required this.bodyBuilder,
  });

  final OpenCommunicationSession session;
  final ConnectionSnapshot connection;
  final VoidCallback saveDisplay;
  final Widget Function(
    BuildContext context,
    SessionPaneCommandBus commands,
    List<Widget> Function() buildFileTransferMenu,
    ValueChanged<double> onZoomDelta,
    VoidCallback onSwitchToDebug,
  )
  bodyBuilder;

  @override
  State<SessionPaneShell> createState() => _SessionPaneShellState();
}

class _SessionPaneShellState extends State<SessionPaneShell> {
  final _commands = SessionPaneCommandBus();
  String? _lastHistoryError;
  int _lastMissedPackets = 0;
  int _lastOverruns = 0;

  OpenCommunicationSession get session => widget.session;
  ConnectionSnapshot get connection => widget.connection;

  @override
  void initState() {
    super.initState();
    _syncIssueBaseline();
    session.addListener(_checkSessionIssues);
  }

  @override
  void didUpdateWidget(covariant SessionPaneShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session == session) return;
    oldWidget.session.removeListener(_checkSessionIssues);
    _syncIssueBaseline();
    session.addListener(_checkSessionIssues);
  }

  @override
  void dispose() {
    session.removeListener(_checkSessionIssues);
    _commands.dispose();
    super.dispose();
  }

  void _syncIssueBaseline() {
    _lastHistoryError = session.history.error;
    _lastMissedPackets = session.missedInputPackets;
    _lastOverruns = session.serialReceiveOverruns;
  }

  void _checkSessionIssues() {
    if (!mounted) return;
    final error = session.history.error;
    if (error != null && error != _lastHistoryError) {
      _lastHistoryError = error;
      showDsToast(
        '$error。请检查磁盘空间和写入权限，再右键选择「恢复记录」。',
        kind: DsToastKind.error,
      );
    } else if (error == null) {
      _lastHistoryError = null;
    }

    final missed = session.missedInputPackets;
    if (missed > _lastMissedPackets) {
      _lastMissedPackets = missed;
      showDsToast('历史有缺口 · 覆盖 $missed 条接收记录', kind: DsToastKind.error);
    }

    final overruns = session.serialReceiveOverruns;
    if (overruns > _lastOverruns) {
      _lastOverruns = overruns;
      showDsToast('历史有缺口 · 串口接收溢出 $overruns 次', kind: DsToastKind.error);
    }
  }

  Future<void> _toggleConnection() async {
    try {
      if (connection.completelyClosed) {
        await session.runtime.openConnection(session.id);
      } else {
        await session.runtime.closeConnection(session.id);
      }
    } catch (error) {
      if (mounted) showDsToast(error.toString(), kind: DsToastKind.error);
    }
  }

  void _setMode(SessionViewMode mode) {
    if (session.display.mode == mode) return;
    session.display.mode = mode;
    widget.saveDisplay();
    setState(() {});
  }

  void _toggleMode() {
    _setMode(
      session.display.mode == SessionViewMode.debug
          ? SessionViewMode.terminal
          : SessionViewMode.debug,
    );
  }

  void _zoomBy(double delta) {
    final next = (session.display.fontSize + delta).clamp(8.0, 32.0);
    if (next == session.display.fontSize) return;
    session.display.fontSize = next;
    widget.saveDisplay();
    _commands.notifyFontSizeChanged();
    setState(() {});
  }

  KeyEventResult _handleWorkspaceKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final logical = event.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    final meta = HardwareKeyboard.instance.isMetaPressed;
    if (!ctrl || alt || meta) return KeyEventResult.ignored;

    if (shift) {
      if (logical == LogicalKeyboardKey.keyM) {
        _toggleMode();
        return KeyEventResult.handled;
      }
      if (logical == LogicalKeyboardKey.keyF) {
        _commands.triggerToggleSearch();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (logical == LogicalKeyboardKey.equal ||
        logical == LogicalKeyboardKey.numpadAdd) {
      _zoomBy(1);
      return KeyEventResult.handled;
    }
    if (logical == LogicalKeyboardKey.minus ||
        logical == LogicalKeyboardKey.numpadSubtract) {
      _zoomBy(-1);
      return KeyEventResult.handled;
    }
    if (logical == LogicalKeyboardKey.digit0) {
      _zoomBy(13.0 - session.display.fontSize);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent &&
        HardwareKeyboard.instance.isControlPressed) {
      GestureBinding.instance.pointerSignalResolver.register(
        event,
        (_) => _zoomBy(event.scrollDelta.dy > 0 ? -1 : 1),
      );
    }
  }

  // ===== 串口文件传输（双模式共享）=====

  FileTransferTarget? get _fileTask => session.runtime.fileTransfers.targets
      .where((target) => target.connectionId == session.id)
      .firstOrNull;

  bool get _canTransfer =>
      !session.closed &&
      connection.writable &&
      session.runtime.taskFor(session.id) == null &&
      connection.definition.isSerial;

  Future<void> _runFileAction(Future<void> Function() action) async {
    try {
      if (!mounted || session.closed) return;
      await action();
    } catch (error) {
      if (mounted) showDsToast('$error', kind: DsToastKind.error);
    }
  }

  Future<void> _fileSend() async {
    final selection = await FilePickerCompat.pickFiles();
    final file = selection?.files.firstOrNull;
    if (file?.path == null || !mounted || session.closed) return;
    await session.sendFile(File(file!.path!), file.name);
  }

  Future<void> _fileReceive() async {
    final directory = await FilePickerCompat.getDirectoryPath(
      dialogTitle: '选择接收文件目录',
    );
    if (directory == null || !mounted || session.closed) return;
    await session.receiveFile(directory: directory);
  }

  Future<void> _fileReceiveAs() async {
    final destination = await file_selector.getSaveLocation(
      suggestedName: 'received.bin',
    );
    if (destination == null || !mounted || session.closed) return;
    await session.receiveFile(savePath: destination.path);
  }

  String _taskStatus(FileTransferTarget task) {
    final label = switch (task.phase) {
      FileTransferPhase.running => '传输中',
      FileTransferPhase.succeeded => '传输完成',
      FileTransferPhase.failed => '传输失败',
      FileTransferPhase.cancelled => '已停止',
      FileTransferPhase.notExecuted => '未执行',
    };
    return '${task.kind == ProtocolTaskKind.fileSend ? '文件发送' : '文件接收'} · $label'
        ' · ${(task.progress * 100).round()}%${task.reason == null ? '' : ' · ${task.reason}'}';
  }

  void _showFileTaskDetails() {
    final task = _fileTask;
    if (task == null) return;
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('文件任务'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: SelectableText(
                [
                  _taskStatus(task),
                  if (task.outputPath != null) task.outputPath!,
                  ...task.logs,
                ].join('\n'),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildFileTransferMenu() {
    if (!mounted || session.closed || !connection.definition.isSerial) {
      return const [];
    }
    final task = _fileTask;
    final canTransfer = _canTransfer && task?.awaitingRelease != true;
    return [
      sessionMenuCommand(
        '发送文件',
        canTransfer ? () => unawaited(_runFileAction(_fileSend)) : null,
      ),
      sessionMenuCommand(
        '接收文件',
        canTransfer ? () => unawaited(_runFileAction(_fileReceive)) : null,
      ),
      sessionMenuCommand(
        '接收文件并另存为',
        canTransfer ? () => unawaited(_runFileAction(_fileReceiveAs)) : null,
      ),
      if (task?.awaitingRelease == true)
        sessionMenuCommand(
          '停止文件任务',
          () => session.runtime.fileTransfers.cancel(connectionId: session.id),
        ),
      if (task != null) sessionMenuCommand('文件任务详情', _showFileTaskDetails),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final canToggleLink =
        !(connection.disconnecting ||
            (connection.phase == ConnectionPhase.closed &&
                !connection.operationsSettled));

    final fileTask = _fileTask;
    final fileTaskStatus = fileTask == null ? null : _taskStatus(fileTask);

    return Focus(
      skipTraversal: true,
      onKeyEvent: _handleWorkspaceKey,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerSignal: _handlePointerSignal,
        child: LayoutBuilder(
          builder: (context, constraints) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (constraints.maxHeight >= 40)
                RepaintBoundary(
                  child: SessionToolbar(
                    session: session,
                    connection: connection,
                    onToggleConnection: canToggleLink
                        ? _toggleConnection
                        : null,
                    onModeChanged: _setMode,
                  ),
                ),
              if (fileTaskStatus != null)
                ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: Tooltip(
                      message: fileTaskStatus,
                      child: Text(
                        fileTaskStatus,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: widget.bodyBuilder(
                  context,
                  _commands,
                  _buildFileTransferMenu,
                  _zoomBy,
                  () => _setMode(SessionViewMode.debug),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
