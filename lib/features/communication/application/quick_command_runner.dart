import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../protocol_editor/protocol_editor.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import '../../../shared/l10n/l10n.dart';
import 'communication_sessions.dart';
import 'quick_command_catalog.dart';
import 'package:clovecom_core/features/communication/application/serial/serial_write_result.dart';
import 'session_send_codec.dart';

/// 快捷指令批量执行循环模式。
enum QuickCommandBatchLoopMode {
  once('单次执行'),
  infinite('无限循环');

  const QuickCommandBatchLoopMode(this.label);
  final String label;
}

/// 终端模式输入写入缝（seam）：由呈现层注入 `TerminalSessionController.sendInput`，
/// 保持应用层不反向依赖呈现层。
typedef TerminalInputWriter =
    Future<SerialWriteResult> Function(
      OpenCommunicationSession session,
      Uint8List bytes,
    );

/// 快捷指令多目标调度与批量执行深模块。
///
/// 挂接于 `CommunicationSessions` 生命周期：
/// - 统一持有目标连接选择、批量循环模式与在途批量执行器；
/// - 侧边栏折叠或隐藏不中断运行中的批量任务，多拆分窗口共享同一状态；
/// - 收拢编码、文件校验、协议任务独占检查与终端/调试双模式路由。
class QuickCommandRunner extends ChangeNotifier {
  QuickCommandRunner({
    required this.catalog,
    required this.sessions,
    this._terminalInputWriter,
    Future<bool> Function(String path)? fileExists,
  }) : _fileExists = fileExists ?? ((path) => File(path).exists());

  final QuickCommandCatalog catalog;
  final CommunicationSessions sessions;
  TerminalInputWriter? _terminalInputWriter;
  final Future<bool> Function(String path) _fileExists;

  final Set<String> _selectedTargetIds = <String>{};
  QuickCommandBatchLoopMode _loopMode = QuickCommandBatchLoopMode.once;
  _BatchRun? _active;
  bool _disposed = false;

  Set<String> get selectedTargetIds => Set.unmodifiable(_selectedTargetIds);
  QuickCommandBatchLoopMode get loopMode => _loopMode;
  bool get running => _active != null;
  int? get activeIndex => _active?.index;

  void setTerminalInputWriter(TerminalInputWriter? writer) {
    _terminalInputWriter = writer;
  }

  List<ConnectionSnapshot> get availableTargets => [
    for (final conn in sessions.connections.values)
      if (conn.connected && sessions[conn.id] != null) conn,
  ];

  List<ConnectionSnapshot> get selectedTargets => [
    for (final conn in availableTargets)
      if (_selectedTargetIds.contains(conn.id)) conn,
  ];

  void toggleTarget(String id) {
    if (_disposed) return;
    if (!_selectedTargetIds.remove(id)) {
      _selectedTargetIds.add(id);
    }
    notifyListeners();
  }

  void toggleAllAvailableTargets() {
    if (_disposed) return;
    final available = availableTargets;
    if (available.isEmpty) return;
    final allPicked = selectedTargets.length == available.length;
    if (allPicked) {
      for (final conn in available) {
        _selectedTargetIds.remove(conn.id);
      }
    } else {
      for (final conn in available) {
        _selectedTargetIds.add(conn.id);
      }
    }
    notifyListeners();
  }

  void setLoopMode(QuickCommandBatchLoopMode mode) {
    if (_disposed || _loopMode == mode) return;
    _loopMode = mode;
    notifyListeners();
  }

  InteractionProtocol? resolveProtocol(SessionQuickCommand cmd) {
    final library = sessions.protocolLibrary;
    final id = cmd.protocolId;
    if (library == null || id == null || id.isEmpty) return null;
    return library.savedInteraction(id);
  }

  void stopBatch({bool notify = true}) {
    final run = _active;
    if (run == null) return;
    _active = null;
    run.cancelDelay();
    if (notify && !_disposed) notifyListeners();
  }

  Future<void> toggleBatch() async {
    if (running) {
      stopBatch();
      return;
    }
    if (selectedTargets.isEmpty) {
      sessions.emitNotice(
        AppL10n.isZh
            ? '请先选择至少一个可用接口'
            : 'Select at least one active interface first',
        kind: CommunicationNoticeKind.warning,
      );
      return;
    }
    final hasEnabled = catalog.commands.any((cmd) => cmd.enabled);
    if (!hasEnabled) {
      sessions.emitNotice(
        AppL10n.isZh
            ? '请先勾选至少一条启用的快捷指令'
            : 'Enable at least one quick command first',
        kind: CommunicationNoticeKind.warning,
      );
      return;
    }
    await startBatch(repeat: _loopMode == QuickCommandBatchLoopMode.infinite);
  }

  Future<void> startBatch({
    bool? repeat,
    Future<bool> Function(SessionQuickCommand command)? sendOverride,
  }) async {
    if (_disposed || running) return;
    final shouldRepeat =
        repeat ?? (_loopMode == QuickCommandBatchLoopMode.infinite);
    final sender = sendOverride ?? sendCommand;
    final run = _active = _BatchRun();
    notifyListeners();
    try {
      while (identical(_active, run) && !_disposed) {
        final list = catalog.commands;
        final queue = [
          for (final (index, command) in list.indexed)
            if (command.enabled) (index, command),
        ];
        if (queue.isEmpty) return;
        for (final (position, (index, command)) in queue.indexed) {
          final count = command.repeatCount < 1 ? 1 : command.repeatCount;
          for (var sent = 0; sent < count; sent++) {
            if (!identical(_active, run) || _disposed) return;
            run.index = index;
            notifyListeners();
            if (!identical(_active, run) || _disposed) return;
            final ok = await sender(command);
            if (!ok || !identical(_active, run) || _disposed) return;
            final lastSend =
                position == queue.length - 1 && sent == count - 1;
            if (command.delayMs > 0 && (!lastSend || shouldRepeat)) {
              await run.wait(command.delayMs);
            }
          }
        }
        if (!shouldRepeat) return;
      }
    } finally {
      if (identical(_active, run)) stopBatch();
    }
  }

  Future<bool> sendCommand(SessionQuickCommand cmd) async {
    final targets = selectedTargets;
    if (targets.isEmpty) {
      sessions.emitNotice(
        AppL10n.isZh
            ? '请先选择至少一个可用接口'
            : 'Select at least one active interface first',
        kind: CommunicationNoticeKind.warning,
      );
      return false;
    }

    if (cmd.isFile) {
      var anySucceeded = false;
      for (final conn in targets) {
        final session = sessions[conn.id];
        if (session == null || !conn.connected) continue;
        if (sessions.runtime.taskFor(conn.id) != null) {
          sessions.emitNotice(
            AppL10n.isZh
                ? '接口「${conn.name}」有协议传输任务独占发送通道，已跳过'
                : 'Interface "${conn.name}" is busy with a protocol transfer, skipped',
            kind: CommunicationNoticeKind.warning,
          );
          continue;
        }
        final ok = await _sendFileCommand(session, cmd);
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
      sessions.emitNotice(e.message, kind: CommunicationNoticeKind.error);
      return false;
    }

    var anySucceeded = false;
    for (final conn in targets) {
      final session = sessions[conn.id];
      if (session == null || !conn.connected) continue;
      if (sessions.runtime.taskFor(conn.id) != null) {
        sessions.emitNotice(
          AppL10n.isZh
              ? '接口「${conn.name}」有协议传输任务独占发送通道，已跳过'
              : 'Interface "${conn.name}" is busy with a protocol transfer, skipped',
          kind: CommunicationNoticeKind.warning,
        );
        continue;
      }
      try {
        final SerialWriteResult res;
        if (session.display.mode == SessionViewMode.terminal &&
            _terminalInputWriter != null) {
          res = await _terminalInputWriter!(session, bytes);
        } else {
          res = await session.write(bytes);
        }
        if (!res.succeeded) {
          sessions.emitNotice(
            AppL10n.isZh
                ? '${conn.name}：${res.reason ?? '发送失败'}'
                : '${conn.name}: ${res.reason ?? 'Send failed'}',
            kind: CommunicationNoticeKind.error,
          );
        } else {
          anySucceeded = true;
        }
      } catch (e) {
        sessions.emitNotice(
          AppL10n.isZh
              ? '${conn.name} 发送失败：$e'
              : '${conn.name} send failed: $e',
          kind: CommunicationNoticeKind.error,
        );
      }
    }
    return anySucceeded;
  }

  Future<bool> _sendFileCommand(
    OpenCommunicationSession active,
    SessionQuickCommand cmd,
  ) async {
    final filePath = (cmd.filePath ?? cmd.payload).trim();
    if (filePath.isEmpty) {
      sessions.emitNotice(
        AppL10n.isZh
            ? '请先为该快捷指令配置文件路径'
            : 'Configure a file path for this quick command first',
        kind: CommunicationNoticeKind.warning,
      );
      return false;
    }
    if (!await _fileExists(filePath)) {
      sessions.emitNotice(
        AppL10n.isZh ? '文件不存在：$filePath' : 'File not found: $filePath',
        kind: CommunicationNoticeKind.error,
      );
      return false;
    }
    final fileName = p.basename(filePath);
    final library = sessions.protocolLibrary;
    if (library == null) {
      sessions.emitNotice(
        AppL10n.isZh ? '协议库尚未就绪' : 'Protocol library is not ready',
        kind: CommunicationNoticeKind.error,
      );
      return false;
    }
    final protocol = resolveProtocol(cmd);
    if (protocol == null) {
      sessions.emitNotice(
        cmd.protocolId == null
            ? (AppL10n.isZh
                  ? '该文件指令未选择发送协议（原协议可能已删除），请编辑后重新选择'
                  : 'No send protocol selected for this file command; edit and select one')
            : (AppL10n.isZh
                  ? '所选协议不存在或尚未保存，请重新选择'
                  : 'Selected protocol does not exist or is unsaved; please reselect'),
        kind: CommunicationNoticeKind.warning,
      );
      return false;
    }

    try {
      sessions.emitNotice(
        AppL10n.isZh
            ? '已使用「${protocol.name}」开始发送 $fileName'
            : 'Started sending $fileName via "${protocol.name}"',
        kind: CommunicationNoticeKind.success,
      );
      final result = await sessions.runtime.protocolTasks.run(
        connectionId: active.id,
        kind: ProtocolTaskKind.fileSend,
        library: library,
        protocolId: protocol.id,
        loadInput: File(filePath).readAsBytes,
        inputName: fileName,
      );
      if (result != null && result.phase == ProtocolTaskPhase.failed) {
        sessions.emitNotice(
          AppL10n.isZh
              ? '文件发送失败：${result.reason ?? '未知错误'}'
              : 'File send failed: ${result.reason ?? 'Unknown error'}',
          kind: CommunicationNoticeKind.error,
        );
        return false;
      }
      return result?.phase == ProtocolTaskPhase.succeeded;
    } catch (e) {
      sessions.emitNotice(
        AppL10n.isZh ? '文件发送失败：$e' : 'File send failed: $e',
        kind: CommunicationNoticeKind.error,
      );
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    stopBatch(notify: false);
    super.dispose();
  }
}

class _BatchRun {
  int? index;
  Timer? _timer;
  Completer<void>? _delay;

  Future<void> wait(int milliseconds) {
    final delay = _delay = Completer<void>();
    _timer = Timer(Duration(milliseconds: milliseconds), cancelDelay);
    return delay.future;
  }

  void cancelDelay() {
    _timer?.cancel();
    _timer = null;
    _delay?.complete();
    _delay = null;
  }
}
