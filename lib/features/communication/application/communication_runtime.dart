import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' show max, min;

import 'communication_configuration_store.dart';
import 'network/interface_scan.dart';
import 'communication_send.dart';
import 'communication_protocol_task.dart';
import 'connection_configuration_persister.dart';
import 'physical_resource_lock.dart';
export 'communication_protocol_task.dart';
export 'communication_send.dart';

import 'package:flutter/foundation.dart';

import '../../../shared/transport/recording.dart';
import '../../../shared/platform/windows_async_wait.dart';
import 'communication_transport.dart';
export 'communication_transport.dart' show ConnectionDefinition;

part 'communication_connection_lifecycle.dart';
part 'communication_loop.dart';
part 'communication_task.dart';
part 'communication_write_scheduler.dart';

enum ConnectionPhase {
  closed,
  opening,
  open,
  listening,
  reconnecting,
  closing,
  failed,
}

class ConnectionSnapshot {
  const ConnectionSnapshot({
    required this.definition,
    required this.phase,
    required this.epoch,
    required this.writable,
    this.detail,
    this.peer,
    this.operationsSettled = true,
    this.disconnecting = false,
    this.interfaceAvailable,
    this.availabilityDetail,
  });
  final ConnectionDefinition definition;
  String get id => definition.id;
  String get name => definition.name;
  final ConnectionPhase phase;
  final int epoch;
  final bool writable;
  final String? detail;
  final String? peer;
  final bool? interfaceAvailable;
  final String? availabilityDetail;
  final bool operationsSettled;
  final bool disconnecting;
  bool get connected => phase == ConnectionPhase.open;
  bool get completelyClosed =>
      operationsSettled &&
      (phase == ConnectionPhase.closed || phase == ConnectionPhase.failed);
}

class CommunicationSnapshot {
  CommunicationSnapshot(Iterable<ConnectionSnapshot> connections)
    : connections = List.unmodifiable(connections);
  final List<ConnectionSnapshot> connections;
}

/// 应用根拥有并释放此对象；视图收起不改变连接寿命。
class CommunicationRuntime extends ChangeNotifier {
  CommunicationRuntime({
    CommunicationTransportFactory? transportFactory,
    this.interfaceRegistry = InterfaceRegistry.standard,
    this.configurationStore,
    this.interfaceScanner,
    this.sendBudget = const SendBudget(),
    this.taskInputBudget = const TaskInputBudget(),
    this.retryBase = const Duration(seconds: 1),
    Stopwatch Function()? createLoopStopwatch,
  }) : _factory = transportFactory,
       _createLoopStopwatch = createLoopStopwatch ?? Stopwatch.new,
       _nativeLoopTimer = Platform.isWindows && createLoopStopwatch == null;

  final bool _nativeLoopTimer;

  final Stopwatch Function() _createLoopStopwatch;
  final InterfaceRegistry interfaceRegistry;
  final Future<InterfaceScanResult> Function()? interfaceScanner;
  InterfaceScanResult? _interfaceScan;

  /// 管理编辑器与可用性判断共享最近一次本机接口扫描，不另外枚举或替换目标。
  InterfaceScanResult? get interfaceScan => _interfaceScan;
  Future<void>? _interfaceRefresh;
  Future<void> refreshInterfaceAvailability() =>
      _interfaceRefresh ??= _refreshInterfaceAvailability().whenComplete(
        () => _interfaceRefresh = null,
      );

  Future<void> _refreshInterfaceAvailability() async {
    final scan = interfaceScanner;
    if (scan == null || _disposed) return;
    try {
      final interfaces = await scan();
      if (_disposed) return;
      _interfaceScan = InterfaceScanResult(
        serialPorts: List.unmodifiable(interfaces.serialPorts),
        nics: List.unmodifiable(interfaces.nics),
        serialWarning: interfaces.serialWarning,
        nicWarning: interfaces.nicWarning,
      );
      for (final c in _connections.values) {
        // 扫描期间实际打开成功的链路，不被迟到的枚举快照降为不可用。
        if (c.transport != null && c.phase != ConnectionPhase.closing) {
          c.interfaceAvailable = true;
          c.availabilityDetail = null;
          continue;
        }
        final definition = c.definition;
        final (:key, :found, :warning) = interfaceRegistry
            .driver(definition.driverId)
            .availability(definition, interfaces);
        c.interfaceAvailable = found
            ? true
            : warning == null
            ? false
            : null;
        c.availabilityDetail = found ? null : warning ?? '通信接口 $key 不可用，保留原配置';
      }
    } catch (error) {
      if (_disposed) return;
      _interfaceScan = InterfaceScanResult(
        serialPorts: _interfaceScan?.serialPorts ?? const [],
        nics: _interfaceScan?.nics ?? const [],
        serialWarning: '接口扫描失败：$error',
        nicWarning: '接口扫描失败：$error',
      );
      for (final c in _connections.values) {
        c.interfaceAvailable = null;
        c.availabilityDetail = '接口扫描失败：$error';
      }
    }
    notifyListeners();
  }

  final CommunicationConfigurationStore? configurationStore;
  late final _configuration = ConnectionConfigurationPersister(
    store: configurationStore,
    interfaces: interfaceRegistry,
    definitions: () =>
        _connections.values.map((connection) => connection.definition),
    onErrorChanged: () {
      if (!_disposed) notifyListeners();
    },
  );
  Future<void>? _initializing;
  String? get configurationError => _configuration.error;
  bool get configurationReady => _configuration.ready;

  /// 可重复等待；晚到载入不会覆盖用户的配置改动。
  Future<void> initialize() => _initializing ??= _initialize();

  Future<void> _initialize() async {
    await _configuration.restore((definitions) {
      for (final definition in definitions) {
        _connections[definition.id] = _Connection(definition, sendBudget);
      }
    });
    await refreshInterfaceAvailability();
    if (!_disposed) notifyListeners();
  }

  Future<void> flushConfiguration() async {
    if (!configurationReady) await initialize();
    await _configuration.flush();
  }

  final Duration retryBase;
  final SendBudget sendBudget;
  final TaskInputBudget taskInputBudget;
  final _sessionWriters = <String, _SessionWriteObserver>{};
  Future<void> Function()? _closeSessions;
  void Function(String id, String reason)? _receiveGap;

  VoidCallback attachSessionWorkspace(
    Future<void> Function() close, {
    required void Function(String id, String reason) onReceiveGap,
  }) {
    if (_closeSessions != null) throw StateError('通信工作台已绑定');
    _closeSessions = close;
    _receiveGap = onReceiveGap;
    return () {
      if (identical(_closeSessions, close)) {
        _closeSessions = null;
        _receiveGap = null;
      }
    };
  }

  // 入队时保留当时的记录器，旧写入不会进入重新打开的会话。
  VoidCallback observeSessionWrites(
    String id,
    void Function(Uint8List, int) onWritten,
  ) => observeTimedSessionWrites(
    id,
    (bytes, epoch, _) => onWritten(bytes, epoch),
  );

  VoidCallback observeTimedSessionWrites(
    String id,
    void Function(Uint8List, int, DateTime) onWritten,
  ) {
    _sessionWriters[id] = onWritten;
    return () {
      if (identical(_sessionWriters[id], onWritten)) _sessionWriters.remove(id);
    };
  }

  Stream<RawPacket> get packets => _packets.stream;

  late final protocolTasks = ProtocolTaskController(this, _bindingsChanged);
  final _loops = <String, _LoopRun>{};
  int _nextTaskId = 0;

  LoopTargetSnapshot? loopFor(String id) => _loops[id]?.snapshot;
  bool isLoopActive(String id) => _loops[id]?.active ?? false;

  /// 仅通知指定连接当前循环的变化，使用 [loopFor] 读取最新状态。
  /// 删除连接会结束此监听，重新添加同 ID 后需重新订阅。
  Listenable? loopChangesFor(String id) => _connections[id]?.loopChanges;

  /// 仅通知指定连接协议任务的日志、进度与状态变化，使用 [protocolTasks.taskFor] 读取快照。
  Listenable taskChangesFor(String id) => protocolTasks.taskChangesFor(id);

  void startLoop(
    String id,
    Uint8List bytes, {
    required Duration interval,
    int timeoutMs = 5000,
    bool immediate = true,
  }) {
    if (interval <= Duration.zero) {
      throw ArgumentError.value(interval, 'interval');
    }
    final c = _connections[id];
    if (_disposed || c == null || !_canWrite(c) || c.task != null) return;
    stopLoop(id, reason: '重新启动循环');
    final run = _LoopRun(
      c.snapshot,
      interval,
      timeoutMs,
      Uint8List.fromList(bytes).asUnmodifiableView(),
      _createLoopStopwatch()..start(),
    );
    _loops[id] = run;
    _beginLoop(c, run, immediate: immediate);
    _notifyLoopProgress(run);
  }

  void updateLoopData(String id, Uint8List bytes) {
    if (_loops[id] case final run?) {
      run.bytes = Uint8List.fromList(bytes).asUnmodifiableView();
      if (run.worker case final worker?) {
        final connection = _connections[id];
        final extra = max(0, bytes.length - run.workerReservedBytes);
        if (connection == null ||
            bytes.length > _workerLoopBudget ||
            !connection.sends.tryIncreaseWorkerReservation(extra)) {
          worker.stop(cancelInFlight: false);
        } else {
          run.workerReservedBytes += extra;
          worker.update(run.bytes);
          if (run.active) {
            run.phase = bytes.isEmpty ? LoopPhase.waiting : LoopPhase.running;
            run.reason = bytes.isEmpty ? '草稿为空，等待有效内容' : null;
            _notifyLoopProgress(run);
          }
        }
      }
    }
  }

  void stopLoop(String id, {String reason = '用户停止'}) {
    if (_loops[id] case final run?) _stopLoopRun(run, reason);
  }

  void discardLoop(String id) {
    final run = _loops.remove(id);
    if (run == null) return;
    _stopLoopRun(run, '会话已关闭');
    if (!_disposed) _connections[id]?.notifyLoopProgress();
  }

  Future<SerialWriteResult> writeTo(
    String id,
    Uint8List bytes, {
    int timeoutMs = 5000,
  }) => _enqueue(id, bytes, timeoutMs);

  ConnectionSnapshot? connectionFor(String id) => _connections[id]?.snapshot;

  void _ingress(RawPacket packet) {
    _connections[packet.connectionId]?.task?._offer(packet);
    _packets.add(packet);
  }

  final CommunicationTransportFactory? _factory;
  final Map<String, _Connection> _connections = {};
  late final _connectionLifecycle = _ConnectionLifecycle(
    interfaces: interfaceRegistry,
    factory: _factory,
    retryBase: retryBase,
    isDisposed: () => _disposed,
    onChanged: notifyListeners,
    onLinkChanged: _validateConnectionOperations,
    onPacket: _ingress,
    onReceiveGap: (connection, reason) {
      if (connection.task case final task?) unawaited(task.cancel(reason));
      _receiveGap?.call(connection.definition.id, reason);
    },
  );
  final _packets = StreamController<RawPacket>.broadcast(sync: true);
  void _bindingsChanged() {
    if (!_disposed) notifyListeners();
  }

  final _workspaceChanges = ValueNotifier(0);

  /// 会话工作区只处理连接和任务等状态变化，循环的单轮进度另行通知。
  Listenable get workspaceChanges => _workspaceChanges;

  void _notifyLoopProgress(_LoopRun run) {
    final id = run.connection.id;
    if (!_disposed && identical(_loops[id], run)) {
      _connections[id]?.notifyLoopProgress();
    }
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    _workspaceChanges.value++;
  }

  void _validateConnectionOperations(_Connection c) {
    if (_loops[c.definition.id] case final run?) _validateLoop(run, c);
    final task = c.task;
    if (task != null &&
        task.active &&
        (_disposed || c.epoch != task.connection.epoch || !_canWrite(c))) {
      unawaited(task.cancel('连接已断开或链路轮次已变化'));
    }
  }

  bool _disposed = false;
  CommunicationSnapshot get snapshot =>
      CommunicationSnapshot(_connections.values.map((c) => c.snapshot));
  ConnectionSnapshot connection(String id) => _connections[id]!.snapshot;
  void addConnection(ConnectionDefinition definition) {
    if (_disposed || _connections.containsKey(definition.id)) {
      throw StateError('连接标识已存在或内核已释放');
    }
    interfaceRegistry.driver(definition.driverId);
    _connections[definition.id] = _Connection(definition, sendBudget);
    _configuration.changed();
    if (configurationReady) unawaited(refreshInterfaceAvailability());
    notifyListeners();
  }

  void updateConnection(ConnectionDefinition definition) {
    final c = _connections[definition.id]!;
    if (!c.snapshot.completelyClosed) throw StateError('请先完全断开连接');
    interfaceRegistry.driver(definition.driverId);
    c.definition = definition;
    c.epoch++;
    c.interfaceAvailable = null;
    c.availabilityDetail = null;
    _configuration.changed();
    if (configurationReady) unawaited(refreshInterfaceAvailability());
    notifyListeners();
  }

  void removeConnection(String id) {
    if (!connection(id).completelyClosed) throw StateError('请先完全断开连接');
    discardLoop(id);
    protocolTasks.discard(id);
    _connections.remove(id)?.loopChanges.dispose();
    _configuration.changed();
    notifyListeners();
  }

  Future<void> openConnection(String id) =>
      _connectionLifecycle.open(_connections[id]!);

  Future<void> closeConnection(String id) =>
      _connectionLifecycle.close(_connections[id]!);

  Future<SerialWriteResult> _enqueue(
    String id,
    Uint8List bytes,
    int timeoutMs, {
    VoidCallback? onStarted,
    int? expectedEpoch,
    Object? scope,
  }) {
    final c = _connections[id];
    if (c == null ||
        _disposed ||
        (expectedEpoch != null && expectedEpoch != c.epoch)) {
      return Future.value(
        SerialWriteResult.failure('连接或链路轮次已失效', acceptedBytes: 0),
      );
    }
    if (c.task != null && !identical(c.task, scope)) {
      return Future.value(
        SerialWriteResult.failure('连接正在执行协议任务', acceptedBytes: 0),
      );
    }
    if (!_canWrite(c)) {
      return Future.value(
        SerialWriteResult.failure('连接当前不可发送', acceptedBytes: 0),
      );
    }
    if (!c.sends.canAccept(bytes.length)) {
      return Future.value(
        SerialWriteResult.failure('发送队列已满或内容超出预算', acceptedBytes: 0),
      );
    }
    final entry = _QueuedWrite(
      c.epoch,
      scope is _LoopRun ? bytes : Uint8List.fromList(bytes),
      timeoutMs,
      onStarted,
      scope,
      _sessionWriters[id],
    );
    c.sends.enqueue(entry);
    _pump(c);
    return entry.result.future;
  }

  bool _canWrite(_Connection c) =>
      c.transport != null && c.writable && c.phase == ConnectionPhase.open;

  void _clearQueue(_Connection c, String reason) =>
      c.sends.rejectPending(reason);

  void _pump(_Connection c) {
    if (c.sends.busy) {
      if (c.sends.hasPending) c.workerLoop?.stop(cancelInFlight: false);
      return;
    }
    if (!c.sends.hasPending) {
      final run = _loops[c.definition.id];
      if (run != null && run.active && run.waitingForWorker) {
        _startWorkerLoop(c, run);
      }
      return;
    }
    final entry = c.sends.next();
    if (!_canWrite(c) ||
        c.epoch != entry.epoch ||
        (c.task != null && !identical(c.task, entry.scope)) ||
        (entry.scope is ProtocolTaskChannel &&
            !(entry.scope as ProtocolTaskChannel).active)) {
      c.sends.retire(entry);
      entry.result.complete(
        SerialWriteResult.failure('连接或链路轮次已失效，未执行', acceptedBytes: 0),
      );
      _pump(c);
      return;
    }
    c.sends.execute(
      entry,
      c.transport!,
      onRetired: () => _pump(c),
      onUnconfirmed: () {
        c.detail = '写入结束无法确认，请明确断开连接';
        _bindingsChanged();
      },
    );
  }

  Future<void>? _disposing;
  @override
  Future<void> dispose() async {
    if (_disposing != null) {
      await _disposing;
      return;
    }
    _disposing = _disposeRuntime();
    await _disposing;
    for (final connection in _connections.values) {
      connection.loopChanges.dispose();
    }
    _workspaceChanges.dispose();
    super.dispose();
  }

  Future<void> _disposeRuntime() async {
    if (!configurationReady) await initialize();
    _disposed = true;
    try {
      await _disposeResources();
    } catch (_) {
      // 关闭或刷盘失败仍可重试；不能让一次失败永久跳过资源回收。
      _disposed = false;
      _disposing = null;
      rethrow;
    }
  }

  Future<void> _disposeResources() async {
    final tasks = _connections.values
        .map((c) => c.task)
        .whereType<ProtocolTaskChannel>()
        .toList();
    await flushConfiguration();
    for (final run in _loops.values.toList()) {
      _stopLoopRun(run, '应用已关闭');
    }
    await Future.wait(_connections.keys.map(closeConnection));
    await Future.wait(tasks.map((task) => task._waitReleasedOrFailure()));
    await _closeSessions?.call();
    protocolTasks.dispose();
    await _packets.close();
  }
}

class SendBudget {
  const SendBudget({
    this.bytes = 1024 * 1024,
    this.entries = 128,
    this.maxWriteBytes = 1024 * 1024,
    this.queueTimeout = const Duration(seconds: 5),
  });
  final int bytes, entries, maxWriteBytes;
  final Duration queueTimeout;
}

typedef _SessionWriteObserver = void Function(Uint8List, int, DateTime);

class _Connection {
  _Connection(this.definition, SendBudget budget)
    : sends = _WriteScheduler(budget);
  ConnectionDefinition definition;
  final loopChanges = ValueNotifier(0);
  void notifyLoopProgress() => loopChanges.value++;
  ProtocolTaskChannel? task;
  SerialWorkerLoop? workerLoop;
  ConnectionPhase phase = ConnectionPhase.closed;
  final _WriteScheduler sends;
  int epoch = 0;
  final lifecycle = _ConnectionLifecycleState();
  String? peer;
  bool writable = false;
  String? detail;
  bool? interfaceAvailable;
  String? availabilityDetail;
  CommunicationTransport? transport;
  ConnectionSnapshot get snapshot => ConnectionSnapshot(
    definition: definition,
    phase: phase,
    epoch: epoch,
    writable: writable,
    detail: detail,
    peer: peer,
    interfaceAvailable: interfaceAvailable,
    availabilityDetail: availabilityDetail,
    disconnecting: lifecycle.disconnecting,
    operationsSettled:
        lifecycle.settled && transport == null && !sends.busy && task == null,
  );
}
