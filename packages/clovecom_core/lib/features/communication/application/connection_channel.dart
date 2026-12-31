import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import '../../../shared/platform/observable.dart';

import '../../../shared/transport/recording.dart';
import 'communication_transport.dart';

/// 可绑定到 [ConnectionChannel] 的独占任务作用域（如协议任务）。
abstract interface class ConnectionTaskScope {
  bool get active;
}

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
    this.releasedForBlur = false,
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
  final bool releasedForBlur;
  bool get connected => phase == ConnectionPhase.open;
  bool get completelyClosed =>
      operationsSettled &&
      (phase == ConnectionPhase.closed || phase == ConnectionPhase.failed);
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

typedef SessionWriteObserver = void Function(Uint8List, int, DateTime);

/// 单条连接的生命周期状态（内部协调使用，不暴露给调用方）。
class ConnectionLifecycleState {
  int sequence = 0;
  int generation = 0;
  int retryAttempt = 0;
  bool transientReconnecting = false;
  bool releasedForBlur = false;
  bool notifyWhenIdle = false;
  bool rttControlBusy = false;
  bool switchingRtt = false;
  RttChannelSelection? rttSelection;
  Timer? retry;
  Future<void>? opening;
  Future<void>? closing;
  Future<void>? teardown;
  TcpConnectCancellation? openCancellation;
  StreamSubscription<TransportInput>? inputSub;
  StreamSubscription<CommunicationTransportState>? stateSub;
  CoreVoidCallback? releasePhysicalResource;

  bool get disconnecting => closing != null || teardown != null;
  bool get settled =>
      opening == null && closing == null && teardown == null && retry == null;
}

/// 封装单条通信连接的代际轮次（epoch）、阶段迁移与有界写入队列。
///
/// 外部协调器（生命周期、循环发送、协议任务）只能通过本模块的窄接口推进状态，
/// 避免跨文件直接篡改 epoch、phase 与写入队列不变量。
class ConnectionChannel {
  ConnectionChannel(this._definition, SendBudget budget)
    : _sends = _WriteScheduler(budget);

  ConnectionDefinition _definition;
  final _WriteScheduler _sends;
  final loopChanges = CoreValueNotifier(0);
  final lifecycle = ConnectionLifecycleState();
  StreamController<RawPacket>? _packets;
  bool _disposed = false;

  ConnectionTaskScope? task;
  SerialWorkerLoop? workerLoop;

  Stream<RawPacket> get packets {
    if (_disposed) return const Stream.empty();
    return (_packets ??= StreamController<RawPacket>.broadcast(sync: true))
        .stream;
  }

  void deliverPacket(RawPacket packet) {
    final controller = _packets;
    if (controller != null && !controller.isClosed && controller.hasListener) {
      controller.add(packet);
    }
  }

  ConnectionPhase _phase = ConnectionPhase.closed;
  int _epoch = 0;
  String? _peer;
  bool _writable = false;
  String? _detail;
  bool? _interfaceAvailable;
  String? _availabilityDetail;
  CommunicationTransport? _transport;

  ConnectionDefinition get definition => _definition;
  ConnectionPhase get phase => _phase;
  int get epoch => _epoch;
  String? get peer => _peer;
  bool get writable => _writable && !lifecycle.switchingRtt;
  String? get detail => _detail;
  bool? get interfaceAvailable => _interfaceAvailable;
  String? get availabilityDetail => _availabilityDetail;
  CommunicationTransport? get transport => _transport;

  bool get _linkWritable =>
      _transport != null && _writable && _phase == ConnectionPhase.open;
  bool get canWrite => _linkWritable && !lifecycle.switchingRtt;
  bool get isWriteBusy => _sends.busy;
  bool get hasPendingWrites => _sends.hasPending;
  bool isStaleEpoch(int expectedEpoch) => _epoch != expectedEpoch;

  void notifyLoopProgress() => loopChanges.value++;

  void dispose() {
    _disposed = true;
    final controller = _packets;
    _packets = null;
    if (controller != null && !controller.isClosed) {
      unawaited(controller.close());
    }
    loopChanges.dispose();
  }

  ConnectionSnapshot get snapshot => ConnectionSnapshot(
    definition: _definition,
    phase: _phase,
    epoch: _epoch,
    writable: writable,
    releasedForBlur: lifecycle.releasedForBlur,
    detail: _detail,
    peer: _peer,
    interfaceAvailable: _interfaceAvailable,
    availabilityDetail: _availabilityDetail,
    disconnecting: lifecycle.disconnecting,
    operationsSettled:
        lifecycle.settled && _transport == null && !_sends.busy && task == null,
  );

  /// 在线只改失焦偏好，保留链路轮次、已排队写入以及接口可用性。
  void setReleaseProbeOnBlur(bool value) {
    final params = _definition.rtt;
    if (params == null || params.backend != RttBackendKind.probeRs) {
      throw StateError('仅 probe-rs 支持失焦释放');
    }
    _definition = _definition.withRttParams(
      _definition.name, params.copyWith(releaseProbeOnBlur: value),
    );
    if (!value) lifecycle.releasedForBlur = false;
  }

  /// 仅用于打开驱动。原配置仍由 [definition] 提供给持久化与配置编辑器。
  ConnectionDefinition get definitionForOpen {
    final rtt = _definition.rtt;
    final selected = lifecycle.rttSelection;
    if (rtt == null || selected == null) return _definition;
    return _definition.withRttParams(_definition.name, rtt.copyWith(
      upChannel: selected.up, downChannel: selected.down,
    ));
  }

  void forgetRttSession() {
    lifecycle.releasedForBlur = false;
    lifecycle.notifyWhenIdle = false;
    lifecycle.rttSelection = null;
  }

  void updateDefinition(ConnectionDefinition next) {
    if (!snapshot.completelyClosed) throw StateError('请先完全断开连接');
    forgetRttSession();
    _definition = next;
    _epoch++;
    _interfaceAvailable = null;
    _availabilityDetail = null;
  }

  void setAvailability({required bool? available, required String? detail}) {
    _interfaceAvailable = available;
    _availabilityDetail = detail;
  }

  void setDetail(String? detail) {
    _detail = detail;
  }

  void beginOpening({String? detail}) {
    _phase = ConnectionPhase.opening;
    _detail = detail;
  }

  void setPendingTransport(CommunicationTransport transport) {
    _transport = transport;
  }

  CommunicationTransport? takeTransportForTeardown() {
    final current = _transport;
    _transport = null;
    return current;
  }

  void restoreTransportOnTeardownError(CommunicationTransport? transport) {
    _transport = transport;
  }

  void markOpened(
    CommunicationTransport transport,
    CommunicationTransportState state,
  ) {
    _transport = transport;
    _interfaceAvailable = true;
    _availabilityDetail = null;
    lifecycle.retryAttempt = 0;
    _epoch++;
    _peer = state.peer;
    _detail = state.detail ?? state.peer;
    _writable = state.writable;
    _phase = state.listening && !_writable
        ? ConnectionPhase.listening
        : ConnectionPhase.open;
  }

  /// 更新运行中的传输状态；若对端或可写性变化则递增轮次并拒绝排队写入。
  bool updateTransportState(CommunicationTransportState state) {
    final linkChanged = _peer != state.peer || _writable != state.writable;
    if (linkChanged) {
      _epoch++;
      _sends.rejectPending('链路轮次已变化，未执行');
    }
    _peer = state.peer;
    _writable = state.writable;
    _phase = state.listening && !state.writable
        ? ConnectionPhase.listening
        : ConnectionPhase.open;
    _detail = state.detail ?? state.peer;
    return linkChanged;
  }

  void beginClosing({
    String? detail,
    String? rejectReason,
  }) {
    if (rejectReason != null) {
      _sends.rejectPending(rejectReason);
    }
    _writable = false;
    if (detail != null) {
      _detail = detail;
    }
    _phase = ConnectionPhase.closing;
  }

  void markFailed(String detail) {
    _writable = false;
    _detail = detail;
    _phase = ConnectionPhase.failed;
  }

  void markReconnecting() {
    _writable = false;
    _phase = ConnectionPhase.reconnecting;
  }

  void markClosed() {
    _writable = false;
    _phase = ConnectionPhase.closed;
  }

  bool canAcceptWrite(int bytes) => _sends.canAccept(bytes);
  bool hasActiveWriteFor(Object scope) => _sends.activeFor(scope);
  void rejectPendingWrites(String reason, {Object? scope}) =>
      _sends.rejectPending(reason, scope: scope);
  void confirmTransportClosed() => _sends.confirmTransportClosed();
  Future<void> waitForInFlightWrites() => _sends.waitForInFlight();

  Future<void> drainWrites() async {
    while (_sends.busy) {
      await _sends.waitForInFlight();
    }
    if (_sends.hasPending) throw StateError('发送队列尚未排空');
  }

  Completer<void> reserveWorkerWrite(int bytes) => _sends.reserveWorker(bytes);
  bool tryIncreaseWorkerReservation(int extra) =>
      _sends.tryIncreaseWorkerReservation(extra);
  void releaseWorkerWrite(Completer<void> barrier, int bytes) =>
      _sends.releaseWorker(barrier, bytes);

  Future<SerialWriteResult> enqueueWrite(
    Uint8List bytes,
    int timeoutMs, {
    required bool copyBytes,
    CoreVoidCallback? onStarted,
    int? expectedEpoch,
    Object? scope,
    SessionWriteObserver? onWritten,
    required void Function() onIdleForWorkerLoop,
    required void Function() onUnconfirmed,
  }) {
    if (expectedEpoch != null && expectedEpoch != _epoch) {
      return Future.value(
        SerialWriteResult.failure('连接或链路轮次已失效', acceptedBytes: 0),
      );
    }
    if (task != null && !identical(task, scope)) {
      return Future.value(
        SerialWriteResult.failure('连接正在执行协议任务', acceptedBytes: 0),
      );
    }
    if (!canWrite) {
      return Future.value(
        SerialWriteResult.failure('连接当前不可发送', acceptedBytes: 0),
      );
    }
    if (!_sends.canAccept(bytes.length)) {
      return Future.value(
        SerialWriteResult.failure('发送队列已满或内容超出预算', acceptedBytes: 0),
      );
    }
    final entry = _QueuedWrite(
      _epoch,
      copyBytes ? Uint8List.fromList(bytes) : bytes,
      timeoutMs,
      onStarted,
      scope,
      onWritten,
    );
    _sends.enqueue(entry);
    pumpWrites(
      onIdleForWorkerLoop: onIdleForWorkerLoop,
      onUnconfirmed: onUnconfirmed,
    );
    return entry.result.future;
  }

  void pumpWrites({
    required void Function() onIdleForWorkerLoop,
    required void Function() onUnconfirmed,
  }) {
    if (_sends.busy) {
      if (_sends.hasPending) workerLoop?.stop(cancelInFlight: false);
      return;
    }
    if (!_sends.hasPending) {
      onIdleForWorkerLoop();
      return;
    }
    final entry = _sends.next();
    // 换道只关闭新写入入口，旧队列仍用原通道排空。
    if (!_linkWritable ||
        _epoch != entry.epoch ||
        (task != null && !identical(task, entry.scope)) ||
        (entry.scope is ConnectionTaskScope &&
            !(entry.scope as ConnectionTaskScope).active)) {
      _sends.retire(entry);
      entry.result.complete(
        SerialWriteResult.failure('连接或链路轮次已失效，未执行', acceptedBytes: 0),
      );
      pumpWrites(
        onIdleForWorkerLoop: onIdleForWorkerLoop,
        onUnconfirmed: onUnconfirmed,
      );
      return;
    }
    _sends.execute(
      entry,
      _transport!,
      onRetired: () => pumpWrites(
        onIdleForWorkerLoop: onIdleForWorkerLoop,
        onUnconfirmed: onUnconfirmed,
      ),
      onUnconfirmed: () {
        _detail = '写入结束无法确认，请明确断开连接';
        onUnconfirmed();
      },
    );
  }
}

void recordAcceptedWrite(
  SessionWriteObserver? observer,
  Uint8List bytes,
  int epoch,
  int? accepted, {
  int? timestampMicros,
  bool takeOwnedPayload = false,
}) {
  if (observer == null ||
      accepted == null ||
      accepted <= 0 ||
      accepted > bytes.length) {
    return;
  }
  try {
    final prefix = accepted == bytes.length
        ? bytes
        : Uint8List.sublistView(bytes, 0, accepted);
    // worker 回执由独立 isolate 交付。普通适配器的缓冲可能被重用，仍须取快照。
    final snapshot = takeOwnedPayload ? prefix : Uint8List.fromList(prefix);
    observer(
      snapshot.asUnmodifiableView(),
      epoch,
      timestampMicros == null
          ? DateTime.now()
          : DateTime.fromMicrosecondsSinceEpoch(timestampMicros),
    );
  } catch (error, stack) {
    Zone.current.handleUncaughtError(error, stack);
  }
}

/// 单条连接的发送预算、FIFO 与原生写入屏障。
class _WriteScheduler {
  _WriteScheduler(this.budget);

  final SendBudget budget;
  final _pending = Queue<_QueuedWrite>();
  final _active = <Completer<void>, _QueuedWrite>{};
  final _inFlight = <Future<void>>{};
  int _entries = 0, _bytes = 0;

  bool get hasPending => _pending.isNotEmpty;
  bool get busy => _inFlight.isNotEmpty;
  Future<void> waitForInFlight() =>
      Future.wait(_inFlight.toList()).then((_) {});

  bool canAccept(int bytes) =>
      _entries < budget.entries &&
      _bytes + bytes <= budget.bytes &&
      bytes <= budget.maxWriteBytes;

  void enqueue(_QueuedWrite entry) {
    final queued = busy || hasPending;
    _entries++;
    _bytes += entry.bytes.length;
    _pending.addLast(entry);
    if (queued) {
      entry.timer = Timer(budget.queueTimeout, () {
        if (!_pending.remove(entry)) return;
        _reject(entry, '排队等待超时，未执行');
      });
    }
  }

  _QueuedWrite next() {
    final entry = _pending.removeFirst();
    entry.timer?.cancel();
    return entry;
  }

  void retire(_QueuedWrite entry) {
    entry.timer?.cancel();
    _entries--;
    _bytes -= entry.bytes.length;
  }

  void _reject(_QueuedWrite entry, String reason) {
    retire(entry);
    entry.result.complete(SerialWriteResult.failure(reason, acceptedBytes: 0));
  }

  void rejectPending(String reason, {Object? scope}) {
    if (scope == null) {
      while (hasPending) {
        _reject(_pending.removeFirst(), reason);
      }
      return;
    }
    for (final entry in _pending.toList()) {
      if (identical(entry.scope, scope)) {
        _pending.remove(entry);
        _reject(entry, reason);
      }
    }
  }

  bool activeFor(Object scope) =>
      _active.values.any((entry) => identical(entry.scope, scope));

  void execute(
    _QueuedWrite entry,
    CommunicationTransport transport, {
    required CoreVoidCallback onRetired,
    required CoreVoidCallback onUnconfirmed,
  }) {
    entry.onStarted?.call();
    final finished = _begin(entry);
    unawaited(
      finished.future.then((_) {
        retire(entry);
        onRetired();
      }),
    );
    final deadline = entry.deadline = Timer(
      Duration(milliseconds: entry.timeoutMs),
      () {
        if (!entry.result.isCompleted) {
          entry.result.complete(
            SerialWriteResult.failure(
              '写入等待超时，接受数量未知',
              settled: finished.future,
            ),
          );
        }
      },
    );
    unawaited(() async {
      var confirmed = false;
      try {
        final result = await transport.write(entry.bytes, entry.timeoutMs);
        deadline.cancel();
        final accepted = result.acceptedBytes;
        recordAcceptedWrite(
          entry.onWritten,
          entry.bytes,
          entry.epoch,
          accepted,
        );
        if (!entry.result.isCompleted) {
          final full =
              result.succeeded && result.acceptedBytes == entry.bytes.length;
          entry.result.complete(
            SerialWriteResult(
              succeeded: full,
              acceptedBytes: result.acceptedBytes,
              reason: result.reason ?? (full ? null : '未完整写入'),
              settled: finished.future,
            ),
          );
        }
        if (result.needsSettlement) await result.settled;
        confirmed = true;
      } catch (error) {
        deadline.cancel();
        if (!entry.result.isCompleted) {
          entry.result.complete(
            SerialWriteResult.failure('$error', settled: finished.future),
          );
        }
      } finally {
        if (confirmed) {
          _settle(finished);
        } else if (!finished.isCompleted) {
          onUnconfirmed();
        }
      }
    }());
  }

  Completer<void> _begin(_QueuedWrite entry) {
    final barrier = Completer<void>();
    _inFlight.add(barrier.future);
    _active[barrier] = entry;
    return barrier;
  }

  void _settle(Completer<void> barrier) {
    _inFlight.remove(barrier.future);
    _active.remove(barrier);
    if (!barrier.isCompleted) barrier.complete();
  }

  void confirmTransportClosed() {
    for (final item in _active.entries.toList()) {
      final entry = item.value;
      entry.deadline?.cancel();
      if (!entry.result.isCompleted) {
        entry.result.complete(
          SerialWriteResult.failure('连接已关闭，接受数量未知', settled: item.key.future),
        );
      }
      _settle(item.key);
    }
  }

  Completer<void> reserveWorker(int bytes) {
    final barrier = Completer<void>();
    _inFlight.add(barrier.future);
    _entries++;
    _bytes += bytes;
    return barrier;
  }

  bool tryIncreaseWorkerReservation(int extra) {
    if (_bytes + extra > budget.bytes) return false;
    _bytes += extra;
    return true;
  }

  void releaseWorker(Completer<void> barrier, int bytes) {
    _entries--;
    _bytes -= bytes;
    _settle(barrier);
  }
}

class _QueuedWrite {
  _QueuedWrite(
    this.epoch,
    this.bytes,
    this.timeoutMs,
    this.onStarted,
    this.scope,
    this.onWritten,
  );

  final SessionWriteObserver? onWritten;
  final Object? scope;
  final int epoch, timeoutMs;
  final CoreVoidCallback? onStarted;
  final Uint8List bytes;
  final result = Completer<SerialWriteResult>();
  Timer? timer, deadline;
}
