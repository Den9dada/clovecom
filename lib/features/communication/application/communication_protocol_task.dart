import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../protocol_editor/protocol_editor.dart';
import 'communication_runtime.dart';

enum ProtocolTaskPhase { running, succeeded, failed, cancelled, notExecuted }

/// 单条协议运行日志（时间戳与会话数据同源，使用本地 `DateTime.now()`）。
class ProtocolLogEntry {
  const ProtocolLogEntry({required this.timestamp, required this.message});

  final DateTime timestamp;
  final String message;
}

/// 统一协议任务运行快照：覆盖文件发送、文件接收与通用交互协议。
class ProtocolTaskSnapshot {
  const ProtocolTaskSnapshot({
    required this.connectionId,
    required this.name,
    required this.taskId,
    required this.epoch,
    required this.kind,
    required this.protocolId,
    required this.protocolName,
    required this.protocolDigest,
    required this.phase,
    required this.progress,
    required this.awaitingRelease,
    this.transferredBytes,
    this.hasTotalProgress = false,
    this.logs = const [],
    this.logEntries = const [],
    this.finishedAt,
    this.reason,
    this.releaseFailure,
    this.fileName,
    this.savedPath,
  });

  final String connectionId;
  final String name;
  final String taskId;
  final int epoch;
  final ProtocolTaskKind kind;
  final String protocolId;
  final String protocolName;
  final String protocolDigest;
  final ProtocolTaskPhase phase;
  final double progress;
  final bool awaitingRelease;
  final int? transferredBytes;
  final bool hasTotalProgress;
  final List<String> logs;
  final List<ProtocolLogEntry> logEntries;
  final DateTime? finishedAt;
  final String? reason;
  final String? releaseFailure;
  final String? fileName;
  final String? savedPath;

  bool get isActive => phase == ProtocolTaskPhase.running || awaitingRelease;

  /// 总量未知但已有实时字节进度（如原始二进制接收）。
  bool get isIndeterminateProgress =>
      isActive && !hasTotalProgress && transferredBytes != null;
}

class _TaskSignalNotifier extends ChangeNotifier {
  void emit() => notifyListeners();
}

class _ActiveProtocolRun {
  _ActiveProtocolRun({
    required this.start,
    required this.kind,
    required this.lease,
    this.fileName,
  });

  final ProtocolTaskStart start;
  final ProtocolTaskKind kind;
  final ProtocolLease lease;
  final ownerReleased = Completer<void>();
  LuaRun? lua;
  final logs = ListQueue<String>();
  final logEntries = ListQueue<ProtocolLogEntry>();
  DateTime? finishedAt;
  ProtocolTaskPhase phase = ProtocolTaskPhase.running;
  double progress = 0;
  int? transferredBytes;
  bool hasTotalProgress = false;
  String? reason;
  String? releaseFailure;
  String? fileName;
  String? savedPath;
  bool released = false;
  ProtocolTaskSnapshot? _cachedSnapshot;

  ProtocolTaskChannel? get channel => start.channel;

  void invalidateSnapshot() => _cachedSnapshot = null;

  ProtocolTaskSnapshot get snapshot => _cachedSnapshot ??= ProtocolTaskSnapshot(
    connectionId: start.connection.id,
    name: start.connection.name,
    taskId: channel?.taskId ?? '',
    epoch: start.connection.epoch,
    kind: kind,
    protocolId: lease.protocol.id,
    protocolName: lease.protocol.name,
    protocolDigest: lease.protocol.digest,
    phase: phase,
    progress: progress,
    awaitingRelease: channel != null && !released,
    transferredBytes: transferredBytes,
    hasTotalProgress: hasTotalProgress,
    logs: List.unmodifiable(logs),
    logEntries: List.unmodifiable(logEntries),
    finishedAt: finishedAt,
    reason: reason ?? channel?.reason,
    releaseFailure: releaseFailure,
    fileName: fileName,
    savedPath: savedPath,
  );
}

/// 全应用唯一会话协议任务执行深模块。
///
/// 统一接管串口、TCP、UDP 连接上的 Lua 交互协议、文件发送与文件接收任务，
/// 自动完成协议库租约获取、校验缓存复用、通道独占与资源释放屏障。
/// 高频日志与进度事件按连接 ID 隔离通知（[taskChangesFor]），避免触发全工作台重建。
class ProtocolTaskController {
  ProtocolTaskController(this.communication, this._lifecycleChanged);

  final CommunicationRuntime communication;
  final void Function() _lifecycleChanged;
  final List<_ActiveProtocolRun> _runs = [];
  final Map<String, _TaskSignalNotifier> _taskSignals = {};
  bool _disposed = false;

  /// 仅通知指定连接的协议任务进度、日志与状态变化，使用 [taskFor] 读取最新快照。
  Listenable taskChangesFor(String connectionId) =>
      _taskSignals.putIfAbsent(connectionId, _TaskSignalNotifier.new);

  void _notifyTask(String connectionId, {bool lifecycle = false}) {
    if (_disposed) return;
    _taskSignals[connectionId]?.emit();
    if (lifecycle) {
      _lifecycleChanged();
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final signal in _taskSignals.values) {
      signal.dispose();
    }
    _taskSignals.clear();
  }

  List<ProtocolTaskSnapshot> get tasks =>
      List.unmodifiable(_runs.map((r) => r.snapshot));

  bool get isBusy => _runs.any((r) => r.channel != null && !r.released);

  ProtocolTaskSnapshot? taskFor(String connectionId) => _runs
      .where((r) => r.start.connection.id == connectionId)
      .lastOrNull
      ?.snapshot;

  bool isBusyOn(String connectionId) => _runs.any(
    (r) =>
        r.start.connection.id == connectionId &&
        r.channel != null &&
        !r.released,
  );

  /// 经由协议库租约在指定通信连接上执行一份已保存的交互协议。
  Future<ProtocolTaskSnapshot?> run({
    required String connectionId,
    required ProtocolTaskKind kind,
    required ProtocolLibrary library,
    required String protocolId,
    Future<Uint8List> Function()? loadInput,
    String inputName = 'data.bin',
    Directory? outputDirectory,
  }) async {
    if (isBusyOn(connectionId)) {
      throw StateError('该连接已有协议任务正在执行或释放中');
    }
    final connection = communication.connection(connectionId);
    final lease = await library.acquireInteractionLease(
      protocolId,
      holder: '会话 ${connection.name}',
    );
    ProtocolTaskStart? start;
    try {
      start = communication.beginProtocolTask(connectionId, kind);
    } catch (_) {
      lease.release();
      rethrow;
    }
    if (start == null) {
      lease.release();
      return null;
    }

    final activeRun = _ActiveProtocolRun(
      start: start,
      kind: kind,
      lease: lease,
      fileName: loadInput != null ? inputName : null,
    );
    _runs.removeWhere((r) => r.start.connection.id == connectionId);
    _runs.add(activeRun);

    final channel = activeRun.channel;
    if (channel == null) {
      activeRun.phase = ProtocolTaskPhase.notExecuted;
      activeRun.reason = start.reason;
      activeRun.released = true;
      activeRun.invalidateSnapshot();
      lease.release();
      _notifyTask(connectionId, lifecycle: true);
      return activeRun.snapshot;
    }

    if (channel.active) {
      channel.holdUntil(activeRun.ownerReleased.future);
      unawaited(
        channel.stopped.then((_) {
          if (activeRun.phase == ProtocolTaskPhase.running) {
            activeRun.phase = ProtocolTaskPhase.cancelled;
            activeRun.reason = channel.reason;
            activeRun.invalidateSnapshot();
            _notifyTask(connectionId, lifecycle: true);
          }
          final lua = activeRun.lua;
          if (lua != null) unawaited(lua.cancel().catchError((Object _) {}));
        }),
      );
    }
    _notifyTask(connectionId, lifecycle: true);

    Future<({Uint8List? bytes, Object? error})>? loadedInput;
    if (loadInput != null) {
      loadedInput = Future<Uint8List>.sync(loadInput).then(
        (bytes) {
          if (bytes.isEmpty) {
            return (bytes: null, error: StateError('待发送文件不能为空'));
          }
          if (bytes.length > LuaRuntime.limits['max_file_bytes']!) {
            return (
              bytes: null,
              error: const LuaHostError('ResourceLimit', '单次文件超过 16 MiB 上限'),
            );
          }
          return (
            bytes: Uint8List.fromList(bytes).asUnmodifiableView(),
            error: null,
          );
        },
        onError: (Object error) => (bytes: null, error: error),
      );
    }

    await _execute(
      activeRun,
      library.runtime,
      loadedInput: loadedInput,
      inputName: inputName,
      outputDirectory: outputDirectory,
    );
    return activeRun.snapshot;
  }

  Future<void> _execute(
    _ActiveProtocolRun run,
    LuaRuntime runtime, {
    Future<({Uint8List? bytes, Object? error})>? loadedInput,
    required String inputName,
    Directory? outputDirectory,
  }) async {
    final channel = run.channel!;
    StreamSubscription<ProtocolRunEvent>? subscription;
    Object? releaseError;
    try {
      if (run.phase == ProtocolTaskPhase.notExecuted) return;
      Uint8List? inputBytes;
      if (loadedInput != null) {
        final loaded = await loadedInput;
        if (loaded.error != null) throw loaded.error!;
        inputBytes = loaded.bytes;
      }
      await channel.ready;
      if (!channel.active) {
        run.phase = ProtocolTaskPhase.cancelled;
        run.reason = channel.reason;
        return;
      }

      final lua = runtime.start(
        run.lease.protocol,
        LuaRunContext(
          source: communication.interfaceRegistry
              .driver(channel.connection.definition.driverId)
              .luaSource(channel.connection.definition),
          inbound: channel.rawPackets,
          inputFile: inputBytes,
          inputFileOwned: true,
          inputFileName: inputName,
          outputDirectory: outputDirectory,
          peerIsManaged: true,
          runtimeSchema: channel.runtimeSchema,
          readRuntime: channel.readRuntime,
          writeRuntime: channel.writeRuntime,
          target: {
            'connection_id': channel.connection.id,
            'name': channel.connection.name,
            'epoch': channel.connection.epoch,
            'task_id': channel.taskId,
          },
          isClosed: () => !channel.active,
          send: (bytes) async => _writeToChannel(channel, bytes, 5000),
          sendWithTimeout: (bytes, timeoutMs) async =>
              _writeToChannel(channel, bytes, timeoutMs),
        ),
      );
      run.lua = lua;
      subscription = lua.events.listen((event) {
        if (run.phase != ProtocolTaskPhase.running) return;
        if (event.progress != null) {
          run.progress = event.progress! / 100;
          run.hasTotalProgress = true;
        } else if (event.transferredBytes != null) {
          run.hasTotalProgress = false;
        }
        if (event.transferredBytes != null) {
          run.transferredBytes = event.transferredBytes;
        }
        if (event.log != null) {
          final now = DateTime.now();
          if (run.logs.length >= 200) run.logs.removeFirst();
          run.logs.addLast(event.log!);
          if (run.logEntries.length >= 200) run.logEntries.removeFirst();
          run.logEntries.addLast(
            ProtocolLogEntry(timestamp: now, message: event.log!),
          );
        }
        var terminalReached = false;
        if (event.terminal != null) {
          terminalReached = true;
          run.finishedAt ??= DateTime.now();
          run.phase = switch (event.terminal!) {
            ProtocolRunTerminal.done => ProtocolTaskPhase.succeeded,
            ProtocolRunTerminal.cancelled => ProtocolTaskPhase.cancelled,
            ProtocolRunTerminal.failed => ProtocolTaskPhase.failed,
          };
          run.reason = event.error;
          final data = lua.resultData;
          if (data != null) {
            if (data['file_name'] is String) {
              run.fileName = data['file_name'] as String;
            }
            if (data['saved_path'] is String) {
              run.savedPath = data['saved_path'] as String;
            }
          }
          if (run.phase == ProtocolTaskPhase.succeeded) {
            run.progress = 1;
          }
        }
        run.invalidateSnapshot();
        _notifyTask(run.start.connection.id, lifecycle: terminalReached);
      });

      try {
        await lua.released;
      } catch (error) {
        releaseError = error;
        run.releaseFailure = '$error';
      }
      if (run.phase == ProtocolTaskPhase.running) {
        run.phase = channel.active
            ? ProtocolTaskPhase.failed
            : ProtocolTaskPhase.cancelled;
        run.reason ??= releaseError?.toString() ?? channel.reason ?? '协议进程异常结束';
      }
    } catch (error) {
      if (run.phase == ProtocolTaskPhase.running) {
        run.phase = channel.active
            ? ProtocolTaskPhase.failed
            : ProtocolTaskPhase.cancelled;
        run.reason = '$error';
      }
    } finally {
      await subscription?.cancel();
      if (!run.ownerReleased.isCompleted) {
        if (releaseError == null) {
          run.ownerReleased.complete();
        } else {
          run.ownerReleased.completeError(releaseError);
        }
      }
      try {
        await channel.finish();
        run.released = true;
      } catch (error) {
        run.releaseFailure ??= '$error';
      } finally {
        run.lease.release();
      }
      run.invalidateSnapshot();
      _notifyTask(run.start.connection.id, lifecycle: true);
    }
  }

  Future<void> _writeToChannel(
    ProtocolTaskChannel channel,
    Uint8List bytes,
    int timeoutMs,
  ) async {
    final result = await channel.write(bytes, timeoutMs: timeoutMs);
    if (!result.succeeded) {
      final count = result.acceptedBytes;
      throw LuaHostError(
        count == null ? 'OutcomeUnknown' : 'WriteFailed',
        '${result.reason ?? '本地写入未完整接受'}；${count == null ? '接受数量未知' : '本地接受 $count/${bytes.length} 字节'}',
        {
          'write_state': count == null
              ? 'unknown'
              : count == 0
              ? 'none'
              : 'partial',
          'accepted_bytes': count,
        },
      );
    }
    await result.settled;
  }

  Future<void> cancel(String connectionId, {String reason = '用户已取消协议任务'}) async {
    final active = _runs
        .where(
          (r) =>
              r.start.connection.id == connectionId &&
              r.channel != null &&
              !r.released,
        )
        .toList();
    for (final run in active) {
      if (run.phase == ProtocolTaskPhase.running) {
        run.phase = ProtocolTaskPhase.cancelled;
        run.reason = reason;
        run.invalidateSnapshot();
      }
      await run.channel!.cancel(reason);
    }
    _notifyTask(connectionId, lifecycle: true);
  }

  void clearFinished(String connectionId) {
    final before = _runs.length;
    _runs.removeWhere(
      (r) => r.start.connection.id == connectionId && r.released,
    );
    if (_runs.length != before) {
      _notifyTask(connectionId, lifecycle: true);
    }
  }

  void discard(String connectionId) {
    final before = _runs.length;
    _runs.removeWhere((r) => r.start.connection.id == connectionId);
    if (_runs.length != before) {
      _notifyTask(connectionId, lifecycle: true);
    }
  }
}
