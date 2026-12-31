import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' show max, min;
import 'dart:typed_data';

import 'communication_configuration_store.dart';
import 'connection_channel.dart';
import 'network/interface_scan.dart';
import 'communication_send.dart';
import 'communication_protocol_task.dart';
import 'connection_configuration_persister.dart';
import 'physical_resource_lock.dart';
export 'communication_protocol_task.dart';
export 'communication_send.dart';
export 'connection_channel.dart'
    show ConnectionChannel, ConnectionPhase, ConnectionSnapshot, SendBudget;

import '../../../shared/platform/observable.dart';

import '../../../shared/transport/comm_gateway.dart';
import '../../../shared/transport/connections.dart';
import '../../../shared/transport/recording.dart';
import '../../../shared/platform/windows_async_wait.dart';
import '../domain/interface_params.dart';
import 'communication_transport.dart';
export 'communication_transport.dart' show ConnectionDefinition;

part 'communication_connection_lifecycle.dart';
part 'communication_gateway.dart';
part 'communication_loop.dart';
part 'communication_task.dart';
part 'communication_rtt.dart';

class CommunicationSnapshot {
  CommunicationSnapshot(Iterable<ConnectionSnapshot> connections)
    : connections = List.unmodifiable(connections);
  final List<ConnectionSnapshot> connections;
}

/// 应用根拥有并释放此对象；视图收起不改变连接寿命。
class CommunicationRuntime extends CoreChangeNotifier implements CommGateway {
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
        rtt: interfaces.rtt,
        serialWarning: interfaces.serialWarning,
        nicWarning: interfaces.nicWarning,
      );
      for (final c in _connections.values) {
        // 扫描期间实际打开成功的链路，不被迟到的枚举快照降为不可用。
        if (c.transport != null && c.phase != ConnectionPhase.closing) {
          c.setAvailability(available: true, detail: null);
          continue;
        }
        final definition = c.definition;
        final (:key, :found, :warning) = interfaceRegistry
            .driver(definition.driverId)
            .availability(definition, interfaces);
        c.setAvailability(
          available: found
              ? true
              : warning == null
              ? false
              : null,
          detail: found ? null : warning ?? '通信接口 $key 不可用，保留原配置',
        );
      }
    } catch (error) {
      if (_disposed) return;
      _interfaceScan = InterfaceScanResult(
        serialPorts: _interfaceScan?.serialPorts ?? const [],
        nics: _interfaceScan?.nics ?? const [],
        rtt: _interfaceScan?.rtt ?? const RttEnvironmentScan.empty(),
        serialWarning: '接口扫描失败：$error',
        nicWarning: '接口扫描失败：$error',
      );
      for (final c in _connections.values) {
        c.setAvailability(available: null, detail: '接口扫描失败：$error');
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
        _connections[definition.id] = ConnectionChannel(definition, sendBudget);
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
  final _sessionWriters = <String, List<SessionWriteObserver>>{};
  Future<void> Function()? _closeSessions;
  void Function(String id, String reason)? _receiveGap;
  void Function(String id)? _ensureSessionOpen;
  ({int txBytes, int rxBytes})? Function(String id)? _readSessionStats;

  CoreVoidCallback attachSessionWorkspace(
    Future<void> Function() close, {
    required void Function(String id, String reason) onReceiveGap,
    void Function(String id)? onEnsureSessionOpen,
    ({int txBytes, int rxBytes})? Function(String id)? readSessionStats,
  }) {
    if (_closeSessions != null) throw StateError('通信工作台已绑定');
    _closeSessions = close;
    _receiveGap = onReceiveGap;
    _ensureSessionOpen = onEnsureSessionOpen;
    _readSessionStats = readSessionStats;
    return () {
      if (identical(_closeSessions, close)) {
        _closeSessions = null;
        _receiveGap = null;
        _ensureSessionOpen = null;
        _readSessionStats = null;
      }
    };
  }

  /// 若当前已绑定会话工作台（如 GUI），确保指定连接对应的通信会话标签已打开并激活。
  void ensureSessionOpen(String id) => _ensureSessionOpen?.call(id);

  /// 读取已绑定会话工作台中指定连接的实时收发字节统计（若存在）。
  ({int txBytes, int rxBytes})? sessionStatsFor(String id) =>
      _readSessionStats?.call(id);

  // 入队时保留当时的记录器快照，旧写入不会进入重新打开的会话；支持多观察者共存（如 GUI 会话 + RPC）。
  CoreVoidCallback observeSessionWrites(
    String id,
    void Function(Uint8List, int) onWritten,
  ) => observeTimedSessionWrites(
    id,
    (bytes, epoch, _) => onWritten(bytes, epoch),
  );

  CoreVoidCallback observeTimedSessionWrites(
    String id,
    void Function(Uint8List, int, DateTime) onWritten,
  ) {
    final observers = _sessionWriters.putIfAbsent(id, () => []);
    observers.add(onWritten);
    return () {
      final current = _sessionWriters[id];
      if (current == null) return;
      current.removeWhere((item) => identical(item, onWritten));
      if (current.isEmpty) _sessionWriters.remove(id);
    };
  }

  SessionWriteObserver? _writeObserverFor(String id) {
    final observers = _sessionWriters[id];
    if (observers == null || observers.isEmpty) return null;
    if (observers.length == 1) return observers.first;
    final snapshot = List<SessionWriteObserver>.of(observers);
    return (Uint8List bytes, int epoch, DateTime timestamp) {
      for (final observer in snapshot) {
        try {
          observer(bytes, epoch, timestamp);
        } catch (error, stack) {
          Zone.current.handleUncaughtError(error, stack);
        }
      }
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
  CoreListenable? loopChangesFor(String id) => _connections[id]?.loopChanges;

  /// 仅通知指定连接协议任务的日志、进度与状态变化，使用 [protocolTasks.taskFor] 读取快照。
  CoreListenable taskChangesFor(String id) => protocolTasks.taskChangesFor(id);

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
    if (_disposed || c == null || !c.canWrite || c.task != null) return;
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
            !connection.tryIncreaseWorkerReservation(extra)) {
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

  /// 单连接精准接收流，避免多会话下订阅全局流再按 connectionId 过滤。
  Stream<RawPacket> packetsFor(String id) =>
      _connections[id]?.packets ?? const Stream.empty();

  void _ingress(RawPacket packet) {
    final channel = _connections[packet.connectionId];
    // 来源未确认的 RTT 字节仅供会话原始记录使用，禁止进入协议或通信网关。
    if (!packet.sourceUnconfirmed) {
      (channel?.task as ProtocolTaskChannel?)?._offer(packet);
      channel?.deliverPacket(packet);
    }
    if (_packets.hasListener) _packets.add(packet);
  }

  final CommunicationTransportFactory? _factory;
  final Map<String, ConnectionChannel> _connections = {};
  final Set<_EphemeralCommLinkLease> _ephemeralLeases = {};

  @override
  List<CommConnectionInfo> listConnections() => List.unmodifiable([
    for (final c in _connections.values)
      CommConnectionInfo(
        id: c.definition.id,
        name: c.definition.name,
        kind: _kindOfDefinition(c.definition),
        connected: c.phase == ConnectionPhase.open,
        writable: c.writable,
        detail: c.detail,
      ),
  ]);

  @override
  Future<CommLinkLease> openEphemeral(
    ConnectionDefinition definition, {
    required String holder,
  }) async {
    if (_disposed) throw StateError('通信内核已释放');
    final driver = interfaceRegistry.driver(definition.driverId);
    final resource = driver.physicalResource(definition);
    void Function()? releaseLock;
    if (resource != null) {
      releaseLock = _connectionLifecycle._physicalResources.acquire(
        resource,
        holder,
      );
    }
    try {
      final createTransport = _factory;
      final transport = await (createTransport != null
          ? createTransport(definition)
          : interfaceRegistry.open(definition));
      late final _EphemeralCommLinkLease lease;
      lease = _EphemeralCommLinkLease(
        connectionId: definition.id,
        holder: holder,
        transport: transport,
        onRelease: () {
          _ephemeralLeases.remove(lease);
          releaseLock?.call();
        },
      );
      _ephemeralLeases.add(lease);
      return lease;
    } catch (_) {
      releaseLock?.call();
      rethrow;
    }
  }
  late final _connectionLifecycle = _ConnectionLifecycle(
    interfaces: interfaceRegistry,
    factory: _factory,
    retryBase: retryBase,
    isDisposed: () => _disposed,
    onChanged: notifyListeners,
    onLinkChanged: _validateConnectionOperations,
    onPacket: _ingress,
    onReceiveGap: (connection, reason) {
      if (connection.task case final ProtocolTaskChannel task) {
        unawaited(task.cancel(reason));
      }
      _receiveGap?.call(connection.definition.id, reason);
    },
  );
  final _packets = StreamController<RawPacket>.broadcast(sync: true);
  void _bindingsChanged() {
    if (!_disposed) notifyListeners();
  }

  final _workspaceChanges = CoreValueNotifier(0);

  /// 会话工作区只处理连接和任务等状态变化，循环的单轮进度另行通知。
  CoreListenable get workspaceChanges => _workspaceChanges;

  void _notifyLoopProgress(_LoopRun run) {
    final id = run.connection.id;
    if (!_disposed && identical(_loops[id], run)) {
      _connections[id]?.notifyLoopProgress();
      if (!run.active && _connections[id]?.definition.rtt != null) {
        _bindingsChanged();
      }
    }
  }

  @override
  void notifyListeners() {
    super.notifyListeners();
    _workspaceChanges.value++;
  }

  void _validateConnectionOperations(ConnectionChannel c) {
    if (_loops[c.definition.id] case final run?) _validateLoop(run, c);
    final task = c.task;
    if (task is ProtocolTaskChannel &&
        task.active &&
        (_disposed || c.isStaleEpoch(task.connection.epoch) || !c.canWrite)) {
      unawaited(task.cancel('连接已断开或链路轮次已变化'));
    }
  }

  bool _disposed = false;
  CommunicationSnapshot get snapshot =>
      CommunicationSnapshot(_connections.values.map((c) => c.snapshot));
  ConnectionSnapshot connection(String id) => _connections[id]!.snapshot;
  void addConnection(ConnectionDefinition definition, {bool persist = true}) {
    if (_disposed || _connections.containsKey(definition.id)) {
      throw StateError('连接标识已存在或内核已释放');
    }
    interfaceRegistry.driver(definition.driverId);
    _connections[definition.id] = ConnectionChannel(definition, sendBudget);
    if (persist) _configuration.changed();
    if (configurationReady && persist) unawaited(refreshInterfaceAvailability());
    notifyListeners();
  }

  void updateConnection(ConnectionDefinition definition) {
    final c = _connections[definition.id]!;
    interfaceRegistry.driver(definition.driverId);
    c.updateDefinition(definition);
    _configuration.changed();
    if (configurationReady) unawaited(refreshInterfaceAvailability());
    notifyListeners();
  }

  void removeConnection(String id, {bool persist = true}) {
    if (!connection(id).completelyClosed) throw StateError('请先完全断开连接');
    discardLoop(id);
    protocolTasks.discard(id);
    _connections.remove(id)?.dispose();
    if (persist) _configuration.changed();
    notifyListeners();
  }

  Future<void> openConnection(String id) {
    final c = _connections[id]!;
    c.lifecycle.releasedForBlur = false;
    return _connectionLifecycle.open(c);
  }

  Future<void> closeConnection(String id) {
    final c = _connections[id]!;
    c.forgetRttSession();
    return _connectionLifecycle.close(c);
  }

  /// 读取底层传输适配器暴露的运行时状态（如 RTT 控制块地址、通道、Halt 状态）。
  Future<Map<String, dynamic>?> readConnectionRuntime(String id) async {
    final transport = _connections[id]?.transport;
    if (transport case final RuntimeControlCommunicationTransport ctrl) {
      return ctrl.readRuntime();
    }
    return null;
  }

  /// 向底层传输适配器下发运行时控制指令（如 RTT 通道切换、虚拟终端过滤、Reset/Halt）。
  Future<Map<String, dynamic>?> writeConnectionRuntime(
    String id,
    Map<String, dynamic> patch,
  ) async {
    final c = _connections[id];
    final transport = c?.transport;
    if (transport case final RuntimeControlCommunicationTransport ctrl) {
      if (c != null && c.definition.rtt != null) {
        return _writeRttRuntime(c, ctrl, patch);
      }
      return ctrl.writeRuntime(patch);
    }
    return null;
  }

  /// 订阅底层传输适配器上报的实时运行时操作日志（如 RTT 固件烧录进度日志）。
  Stream<String> runtimeLogsFor(String id) {
    final transport = _connections[id]?.transport;
    if (transport case final RuntimeLogCommunicationTransport logTransport) {
      return logTransport.runtimeLogs;
    }
    return const Stream.empty();
  }

  Future<SerialWriteResult> _enqueue(
    String id,
    Uint8List bytes,
    int timeoutMs, {
    CoreVoidCallback? onStarted,
    int? expectedEpoch,
    Object? scope,
    bool bytesOwned = false,
  }) {
    final c = _connections[id];
    if (c == null || _disposed) {
      return Future.value(
        SerialWriteResult.failure('连接或链路轮次已失效', acceptedBytes: 0),
      );
    }
    return c.enqueueWrite(
      bytes,
      timeoutMs,
      copyBytes: !bytesOwned && scope is! _LoopRun,
      onStarted: onStarted,
      expectedEpoch: expectedEpoch,
      scope: scope,
      onWritten: _writeObserverFor(id),
      onIdleForWorkerLoop: () {
        _notifyRttIdle(c);
        final run = _loops[c.definition.id];
        if (run != null && run.active && run.waitingForWorker) {
          _startWorkerLoop(c, run);
        }
      },
      onUnconfirmed: _bindingsChanged,
    );
  }

  bool _canWrite(ConnectionChannel c) => c.canWrite;

  void _clearQueue(ConnectionChannel c, String reason) =>
      c.rejectPendingWrites(reason);

  void _pump(ConnectionChannel c) => c.pumpWrites(
    onIdleForWorkerLoop: () {
      _notifyRttIdle(c);
      final run = _loops[c.definition.id];
      if (run != null && run.active && run.waitingForWorker) {
        _startWorkerLoop(c, run);
      }
    },
    onUnconfirmed: _bindingsChanged,
  );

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
      connection.dispose();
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
    await Future.wait(_ephemeralLeases.toList().map((lease) => lease.release()));
    await Future.wait(_connections.keys.map(closeConnection));
    await Future.wait(tasks.map((task) => task._waitReleasedOrFailure()));
    await _closeSessions?.call();
    protocolTasks.dispose();
    await _packets.close();
  }
}
