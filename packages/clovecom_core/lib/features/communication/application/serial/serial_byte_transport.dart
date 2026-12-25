import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:win32/win32.dart' show ERROR_OPERATION_ABORTED, ERROR_TIMEOUT;

import '../../../../shared/transport/connection_definition.dart'
    show SerialInterfaceParams;
import '../../../../shared/platform/windows_async_wait.dart';
import '../../../../shared/transport/recording.dart' show TransportInput;
import 'native_serial_loop.dart';
import 'serial_native_driver.dart';
import 'serial_write_result.dart';
import 'win32_serial_driver.dart';
import '../transport_contract.dart';
export 'serial_native_driver.dart' show SerialReceiveOverrun;
export 'serial_write_result.dart';

part 'serial_worker_loop.dart';

/// 可选短周期 worker 写循环能力（串口 isolate 专用）。
abstract interface class WorkerLoopCommunicationTransport
    implements CommunicationTransport {
  bool supportsWorkerLoop(Duration interval);
  SerialWorkerLoop? startWorkerLoop(
    Uint8List bytes, {
    required Duration interval,
    required int timeoutMs,
    required bool immediate,
    required void Function(List<SerialWorkerRound>, SerialWorkerTiming)
    onRounds,
  });
}

/// 每连接一个真实 isolate；主 isolate 不接触任何原生句柄。
class Win32SerialTransport
    implements
        CommunicationTransport,
        CancellableCommunicationTransport,
        WorkerLoopCommunicationTransport,
        RuntimeControlCommunicationTransport {
  Win32SerialTransport(
    SerialInterfaceParams config, {
    SerialNativeDriverFactory? driverFactory,
  }) : _flowControl = config.flowControl {
    _chunks = StreamController<Uint8List>(
      sync: true,
      onListen: _deliverRead,
      onPause: () => _paused = true,
      onResume: () {
        _paused = false;
        _deliverRead();
      },
      onCancel: () {
        _listening = false;
      },
    );
    _messages.listen(_receive);
    // 遗留构造入口可能只观察 chunks；静态 open 仍可 await 原始错误。
    unawaited(_ready.future.then((_) {}, onError: (Object _) {}));
    unawaited(_spawn(config, driverFactory ?? createWin32SerialDriver));
  }
  static Future<Win32SerialTransport> open(
    SerialInterfaceParams config, {
    SerialNativeDriverFactory? driverFactory,
  }) async {
    final transport = Win32SerialTransport(
      config,
      driverFactory: driverFactory,
    );
    await transport._ready.future;
    return transport;
  }

  static const maxWriteBytes = 1024 * 1024;
  static const readBatchBytes = 16 * 1024;
  final _messages = ReceivePort();
  final _ready = Completer<void>();
  final _closed = Completer<void>();
  final String _flowControl;
  final Map<int, Completer<Map<String, dynamic>>> _runtimeRequests = {};
  late final StreamController<Uint8List> _chunks;
  SendPort? _commands;
  bool _nativeLoopAvailable = false;
  _HostWrite? _write;
  SerialWorkerLoop? _loop;
  int _nextId = 0;
  bool _closing = false;
  bool _paused = false;
  bool _listening = true;
  bool _purgePending = false;
  bool _readCreditOwed = false;
  Uint8List? _read;
  int _readOverrun = 0;
  Object? _failure;
  Stream<Uint8List> get chunks => _chunks.stream;

  /// 同一个单订阅流。串口 worker 已独立复制缓冲，宿主直接移交给会话。
  Stream<TransportInput> get inputs => chunks.map(TransportInput.takeOwned);

  @override
  CommunicationTransportState get state =>
      const CommunicationTransportState(writable: true);

  @override
  Stream<TransportInput> get incoming => inputs;

  @override
  Stream<CommunicationTransportState> get states => const Stream.empty();

  Future<void> _spawn(
    SerialInterfaceParams config,
    SerialNativeDriverFactory factory,
  ) async {
    try {
      await Isolate.spawn(_serialWorker, (_messages.sendPort, config, factory));
    } catch (error, stack) {
      _openFailed(error, stack);
    }
  }

  void _receive(dynamic raw) {
    if (raw is TransferableTypedData) {
      _acceptRead(raw.materialize().asUint8List(), 0);
      return;
    }
    if (raw is Uint8List) {
      _acceptRead(raw, 0);
      return;
    }
    final m = raw as List;
    switch (m[0]) {
      case 'ready':
        _commands = m[1] as SendPort;
        _nativeLoopAvailable = m[2] as bool;
        _ready.complete();
        if (_closing) _commands!.send(['close']);
      case 'openError':
        _openFailed(StateError(m[1] as String), StackTrace.current);
      case 'rx':
        final payload = m[1];
        final bytes = payload is TransferableTypedData
            ? payload.materialize().asUint8List()
            : payload as Uint8List?;
        _acceptRead(bytes, m[2] as int);
      case 'result':
        final w = _write;
        if (w == null || w.id != m[1] || w.result.isCompleted) return;
        final terminal = m[5] == true;
        w.result.complete(
          SerialWriteResult(
            succeeded: m[2] as bool,
            acceptedBytes: m[3] as int?,
            reason: m[4] as String?,
            settled: terminal ? null : w.settled.future,
          ),
        );
        if (terminal) _settleWrite(w);
      case 'settled':
        final w = _write;
        if (w != null && w.id == m[1]) _settleWrite(w);
      case 'loopRounds':
        final loop = _loop;
        if (loop == null || loop._id != m[1]) return;
        try {
          loop._onRounds(
            m[2] as List<SerialWorkerRound>,
            m[3] as SerialWorkerTiming,
          );
        } finally {
          loop._commands.send(['loopCredit', loop._id]);
        }
      case 'loopStopped':
        final loop = _loop;
        if (loop != null && loop._id == m[1]) {
          _loop = null;
          loop._done.complete((
            reason: m[2] as String?,
            unavailable: m[3] as bool,
          ));
        }
      case 'fault':
        _failure = StateError(m[1] as String);
        _closing = true;
        // 故障最多一项；无监听者时在订阅建立后再投递。
        _deliverRead();
      case 'purged':
        _purgePending = false;
      case 'runtimeResult':
        final pending = _runtimeRequests.remove(m[1] as int);
        if (pending != null && !pending.isCompleted) {
          if (m[2] == true) {
            pending.complete(Map<String, dynamic>.from(m[3] as Map));
          } else {
            pending.completeError(
              m[4] == true
                  ? UnsupportedError(m[3] as String)
                  : StateError(m[3] as String),
            );
          }
        }
      case 'closed':
        _closing = true;
        _failRuntimeRequests('串口已关闭');
        if (_loop case final loop?) {
          _loop = null;
          loop._done.complete((reason: '串口已关闭', unavailable: false));
        }
        _messages.close();
        _closed.complete();
        _finishStream();
    }
  }

  void _settleWrite(_HostWrite write) {
    _write = null;
    write.settled.complete();
  }

  void _failRuntimeRequests(String reason) {
    final pending = _runtimeRequests.values.toList();
    _runtimeRequests.clear();
    for (final completer in pending) {
      if (!completer.isCompleted) completer.completeError(StateError(reason));
    }
  }

  void _openFailed(Object error, StackTrace stack) {
    _closing = true;
    _failRuntimeRequests('$error');
    _failure = error;
    _ready.completeError(error, stack);
    _messages.close();
    _closed.complete();
    _deliverRead();
    _finishStream();
  }

  void _finishStream() {
    // 迟订阅也只能保留最后一个有界批次和一项故障；close 后不再 add。
    final error = _failure;
    _failure = null;
    if (error != null) _chunks.addError(error);
    _emitRead();
    _readCreditOwed = false;
    unawaited(_chunks.close());
  }

  void _acceptRead(Uint8List? bytes, int overrun) {
    _readCreditOwed = true;
    _read = bytes;
    _readOverrun = overrun;
    _deliverRead();
  }

  void _deliverRead() {
    if (!_listening || !_chunks.hasListener || _paused) return;
    final failure = _failure;
    if (failure != null) {
      _failure = null;
      _chunks.addError(failure);
    }
    _emitRead();
    // 同步交付后才给一个 credit；暂停不向 StreamController 堆积数据。
    if (!_paused && _readCreditOwed) {
      _readCreditOwed = false;
      _commands?.send(const ['credit']);
    }
  }

  void _emitRead() {
    final overrun = _readOverrun;
    final bytes = _read;
    _readOverrun = 0;
    _read = null;
    if (overrun != 0) _chunks.addError(SerialReceiveOverrun(overrun));
    if (bytes != null) _chunks.add(bytes);
  }

  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) =>
      send(bytes, timeoutMs);

  Future<SerialWriteResult> send(Uint8List bytes, int timeoutMs) {
    if (_closing) {
      return Future.value(
        SerialWriteResult.failure('串口正在关闭', acceptedBytes: 0),
      );
    }
    if (_write != null || _loop != null) {
      return Future.value(
        SerialWriteResult.failure('当前写入尚未结束', acceptedBytes: 0),
      );
    }
    if (bytes.length > maxWriteBytes) {
      return Future.value(
        SerialWriteResult.failure('串口单次写入超过 1 MiB 上限', acceptedBytes: 0),
      );
    }
    if (bytes.isEmpty) return Future.value(SerialWriteResult.success(0));
    final w = _HostWrite(++_nextId);
    _write = w;
    final commands = _commands;
    if (commands != null) {
      // SendPort 立即复制可变数据，只在等待打开时需要提前保留快照。
      commands.send(['write', w.id, bytes, timeoutMs]);
      return w.result.future;
    }
    final snapshot = Uint8List.fromList(bytes);
    _ready.future.then(
      (_) {
        _commands!.send(['write', w.id, snapshot, timeoutMs]);
      },
      onError: (Object error) {
        _write = null;
        w.result.complete(
          SerialWriteResult.failure('$error', acceptedBytes: 0),
        );
        w.settled.complete();
      },
    );
    return w.result.future;
  }

  @override
  bool supportsWorkerLoop(Duration interval) {
    final period = interval.inMicroseconds;
    return period > 0 &&
        (period < SerialWorkerLoop._dartPeriodLimit ||
            (_nativeLoopAvailable && NativeSerialLoop.supportsPeriod(period)));
  }

  /// 在持有本连接发送权期间，由串口 isolate 独立安排短周期写入。
  @override
  SerialWorkerLoop? startWorkerLoop(
    Uint8List bytes, {
    required Duration interval,
    required int timeoutMs,
    required bool immediate,
    required void Function(List<SerialWorkerRound>, SerialWorkerTiming)
    onRounds,
  }) {
    if (!supportsWorkerLoop(interval) ||
        bytes.length > SerialWorkerLoop.maxPayloadBytes) {
      return null;
    }
    final commands = _commands;
    if (_closing || commands == null || _write != null || _loop != null) {
      return null;
    }
    final loop = _loop = SerialWorkerLoop._(++_nextId, commands, onRounds);
    commands.send([
      'loopStart',
      loop._id,
      bytes,
      interval.inMicroseconds,
      timeoutMs,
      immediate,
    ]);
    return loop;
  }

  @override
  Future<void> cancelWrite() {
    final w = _write;
    if (w == null) return Future.value();
    if (!w.cancelRequested) {
      w.cancelRequested = true;
      _ready.future.then(
        (_) => _commands!.send(['cancel', w.id]),
        onError: (Object _) {},
      );
    }
    return w.settled.future;
  }

  void purge() {
    if (_closing || _purgePending) return;
    _purgePending = true;
    _ready.future.then(
      (_) => _commands!.send(['purge']),
      onError: (Object _) {},
    );
  }

  @override
  Map<String, dynamic> get runtimeSchema => {
    'serial.cts': const {'supported': true, 'access': 'read_only'},
    'serial.dsr': const {'supported': true, 'access': 'read_only'},
    'serial.ri': const {'supported': true, 'access': 'read_only'},
    'serial.cd': const {'supported': true, 'access': 'read_only'},
    'serial.rts': {
      'supported': true,
      'access': _flowControl == 'rts_cts' ? 'managed_by_driver' : 'read_write',
    },
    'serial.dtr': {
      'supported': true,
      'access': _flowControl == 'dtr_dsr' ? 'managed_by_driver' : 'read_write',
    },
  };

  @override
  Future<Map<String, dynamic>> readRuntime() => _requestRuntime(['readRuntime']);

  @override
  Future<Map<String, dynamic>> writeRuntime(Map<String, dynamic> patch) {
    final serial = patch['serial'];
    final map = serial is Map ? serial : const <String, dynamic>{};
    return _requestRuntime(['writeRuntime', map['rts'], map['dtr']]);
  }

  Future<Map<String, dynamic>> _requestRuntime(List<Object?> payload) async {
    if (_closing) throw StateError('串口正在关闭');
    await _ready.future;
    if (_closing || _commands == null) throw StateError('串口已关闭');
    final id = ++_nextId;
    final completer = _runtimeRequests[id] = Completer<Map<String, dynamic>>();
    _commands!.send([payload.first, id, ...payload.skip(1)]);
    return completer.future;
  }

  @override
  Future<void> close() {
    if (!_closing) {
      _closing = true;
      _commands?.send(['close']);
    }
    return _closed.future;
  }
}

class _HostWrite {
  _HostWrite(this.id);
  final int id;
  final result = Completer<SerialWriteResult>();
  final settled = Completer<void>();
  bool cancelRequested = false;
}

void _serialWorker(
  (SendPort, SerialInterfaceParams, SerialNativeDriverFactory) args,
) {
  final (host, config, factory) = args;
  SerialNativeDriver? driver;
  try {
    driver = factory();
    driver.open(config);
  } catch (error) {
    // 打开失败也由同一 worker 回收；失败时保留所有权并重试关闭。
    void cleanup() {
      try {
        driver?.close();
        host.send(['openError', '$error']);
      } catch (_) {
        Timer(const Duration(milliseconds: 20), cleanup);
      }
    }

    cleanup();
    return;
  }
  _SerialWorker(host, driver).start();
}

class _SerialWorker {
  _SerialWorker(this.host, this.driver);
  static const _activePollMs = 5;
  static const _maxIdlePollMs = 20;

  final SendPort host;
  final SerialNativeDriver driver;
  final commands = ReceivePort();
  final clock = Stopwatch()..start();
  Timer? _pollTimer, _fastWritePoll;
  int _idlePollMs = _activePollMs, _scheduledPollMs = _activePollMs;
  bool _receivedDuringPoll = false;
  _WorkerWrite? write;
  _WorkerLoop? loop;
  SerialReadCompletionSignals? _readSignals;
  Uint8List? _receivePrefix;
  int _receiveOverrun = 0;
  bool reading = false, _readWatching = false, _purgeAfterRead = false;
  bool readCancel = false;
  bool credit = true;
  bool closing = false;
  bool faulted = false;
  bool closed = false;
  void start() {
    commands.listen((dynamic raw) {
      final m = raw as List;
      try {
        switch (m[0]) {
          case 'write':
            final id = m[1] as int;
            if (closing || write != null || loop != null) {
              host.send(['result', id, false, 0, '串口不可写', true]);
              return;
            }
            beginWrite(id, m[2] as Uint8List, m[3] as int);
          case 'loopStart':
            final id = m[1] as int;
            if (closing || write != null || loop != null) {
              host.send(['loopStopped', id, '串口不可写', false]);
              return;
            }
            final run = loop = _WorkerLoop(
              this,
              id,
              m[2] as Uint8List,
              m[3] as int,
              m[4] as int,
            );
            run.start(immediate: m[5] as bool);
          case 'loopUpdate':
            final run = loop;
            if (run != null && run.id == m[1]) run.update(m[2] as Uint8List);
          case 'loopStop':
            final run = loop;
            if (run != null && run.id == m[1]) {
              run.stop(cancelInFlight: m[2] as bool);
            }
          case 'loopCredit':
            final run = loop;
            if (run != null && run.id == m[1]) run.acknowledge();
          case 'cancel':
            final w = write;
            if (w != null && w.id == m[1]) cancel(w, '串口写入已取消');
          case 'credit':
            credit = true;
          case 'close':
            beginClose();
          case 'purge':
            if (_readSignals != null && reading && !closing) {
              _purgeAfterRead = true;
              if (!readCancel) {
                readCancel = true;
                driver.cancelRead();
              }
            } else {
              _purge();
            }
          case 'readRuntime':
            final reqId = m[1] as int;
            final modem = driver;
            if (modem is SerialModemLineDriver) {
              try {
                final lines = (modem as SerialModemLineDriver).readModemLines();
                host.send([
                  'runtimeResult',
                  reqId,
                  true,
                  <String, dynamic>{'serial': lines},
                ]);
              } catch (error) {
                host.send(['runtimeResult', reqId, false, '$error', false]);
              }
            } else {
              host.send(['runtimeResult', reqId, false, '当前串口驱动不支持控制线读取', true]);
            }
          case 'writeRuntime':
            final reqId = m[1] as int;
            final modem = driver;
            if (modem is SerialModemLineDriver) {
              try {
                final applied = (modem as SerialModemLineDriver)
                    .writeModemLines(rts: m[2] as bool?, dtr: m[3] as bool?);
                host.send([
                  'runtimeResult',
                  reqId,
                  true,
                  <String, dynamic>{
                    'applied': <String, dynamic>{'serial': applied},
                  },
                ]);
              } catch (error) {
                host.send(['runtimeResult', reqId, false, '$error', false]);
              }
            } else {
              host.send(['runtimeResult', reqId, false, '当前串口驱动不支持控制线写入', true]);
            }
        }
      } catch (error) {
        fault(error);
      }
      pump();
      _ensurePoll();
    });
    final source = driver;
    if (source is SerialReadCompletionSignals) {
      final signals = source as SerialReadCompletionSignals;
      if (signals.enableReadCompletion(_receiveReady)) _readSignals = signals;
    }
    host.send([
      'ready',
      commands.sendPort,
      driver is Win32SerialDriver && NativeSerialLoop.available,
    ]);
    if (_readSignals != null) pump();
    _ensurePoll();
  }

  bool get _needsFastPoll =>
      closing ||
      write != null ||
      loop != null ||
      readCancel ||
      (reading && !_readWatching);

  void _ensurePoll() {
    if (closed) return;
    final delay = _needsFastPoll ? _activePollMs : _idlePollMs;
    // 已安排的更早查询可继续使用。新写入、接收或取消可以提前下一次查询。
    if (_pollTimer != null && _scheduledPollMs <= delay) return;
    _pollTimer?.cancel();
    _scheduledPollMs = delay;
    _pollTimer = Timer(Duration(milliseconds: delay), _poll);
  }

  void _poll() {
    _pollTimer = null;
    _receivedDuringPoll = false;
    _pumpReadCompletion();
    loop?.collectAndPublishRounds();
    if (!_needsFastPoll && !_receivedDuringPoll) {
      _idlePollMs = math.min(_idlePollMs * 2, _maxIdlePollMs);
    }
    _ensurePoll();
  }

  void beginWrite(
    int id,
    Uint8List bytes,
    int timeoutMs, {
    _WorkerLoop? owner,
  }) {
    _idlePollMs = _activePollMs;
    final startedAt = clock.elapsedMilliseconds;
    final pending = _WorkerWrite(
      id,
      bytes.length,
      startedAt + math.max(0, timeoutMs),
      startedAt + 4,
      owner == null ? null : (owner, bytes),
    );
    write = pending;
    try {
      driver.startWrite(bytes);
    } catch (error) {
      write = null;
      finishWrite(pending, null, error.toString());
      fault(error);
    }
  }

  void finishWrite(_WorkerWrite pending, int? count, String? reason) {
    if (pending.loop case (final owner, final bytes)) {
      owner.onRound(
        bytes,
        count,
        pending.cancelReason ?? reason,
        cancelled: pending.cancelRequested,
      );
    } else {
      result(pending, reason == null, count, reason, settled: true);
    }
  }

  void result(
    _WorkerWrite w,
    bool succeeded,
    int? count,
    String? reason, {
    bool settled = false,
  }) {
    if (w.resultSent) {
      if (settled) host.send(['settled', w.id]);
      return;
    }
    w.resultSent = true;
    host.send(['result', w.id, succeeded, count, reason, settled]);
  }

  void cancel(_WorkerWrite w, String reason) {
    if (w.cancelRequested) return;
    w.cancelRequested = true;
    w.cancelReason = reason;
    if (w.loop == null) result(w, false, null, reason);
    driver.cancelWrite();
  }

  void beginClose() {
    closing = true;
    loop?.stop(cancelInFlight: true, reason: '串口正在关闭');
    final w = write;
    if (w != null) cancel(w, '串口正在关闭');
    if (reading && !readCancel) {
      readCancel = true;
      driver.cancelRead();
    }
  }

  void fault(Object error) {
    if (!faulted) {
      faulted = true;
      host.send(['fault', '$error']);
    }
    try {
      beginClose();
    } catch (_) {
      /* 取消失败仍保留资源并继续查询终态。 */
    }
  }

  void pump({bool pollReceive = true, bool queryPendingRead = false}) {
    if (closed) return;
    try {
      final w = write;
      if (w != null) {
        final done = driver.pollWrite();
        if (!done.pending) {
          write = null;
          final timedOut =
              w.loop != null &&
              !w.cancelRequested &&
              clock.elapsedMilliseconds >= w.deadline;
          finishWrite(
            w,
            done.count,
            done.error ??
                (timedOut
                    ? '串口写入超时'
                    : done.count == w.length
                    ? null
                    : '串口短写'),
          );
          if (done.error != null && !w.cancelRequested) {
            fault(StateError(done.error!));
          }
        } else if (!w.cancelRequested &&
            clock.elapsedMilliseconds >= w.deadline) {
          if (w.loop case (final owner, _)) {
            owner.stop(cancelInFlight: true, reason: '串口写入超时');
          } else {
            cancel(w, '串口写入超时');
          }
        } else if (!w.cancelRequested && !w.watchingCompletion) {
          final source = driver;
          if (source is SerialWriteCompletionSignals) {
            w.watchingCompletion = true;
            (source as SerialWriteCompletionSignals).watchWriteCompletion(() {
              if (identical(write, w)) pump(pollReceive: false);
            });
          }
        }
      }
    } catch (error) {
      fault(error);
    }
    _scheduleFastWritePoll();
    if (pollReceive) _pumpReceive(queryPending: queryPendingRead || closing);
    if (closing && !reading && write == null && loop == null) {
      try {
        driver.close();
        closed = true;
        _pollTimer?.cancel();
        _fastWritePoll?.cancel();
        commands.close();
        host.send(['closed']);
      } catch (error) {
        fault(error);
      }
    }
  }

  void _scheduleFastWritePoll() {
    final pending = write;
    // 短写入优先收集完成回执；持续在途的写入回到常规轮询。
    if (closing ||
        pending == null ||
        pending.cancelRequested ||
        clock.elapsedMilliseconds >= pending.fastPollUntil) {
      _fastWritePoll?.cancel();
      _fastWritePoll = null;
      return;
    }
    _fastWritePoll ??= Timer(const Duration(milliseconds: 1), () {
      _fastWritePoll = null;
      pump(pollReceive: false);
    });
  }

  void _receiveReady() {
    _readWatching = false;
    _pumpReadCompletion();
    _ensurePoll();
  }

  void _pumpReadCompletion() {
    pump(queryPendingRead: true);
    // 完成事件或兜底查询先取得终态后，继续预投递下一次读取。
    if (_readSignals != null && !closing && !reading && credit) {
      _pumpReceive(queryPending: false);
    }
  }

  void _purge() {
    _purgeAfterRead = false;
    _idlePollMs = _activePollMs;
    if (!closing) driver.purge();
    host.send(['purged']);
  }

  void _pumpReceive({required bool queryPending}) {
    try {
      final signals = _readSignals;
      // 每轮最多 16 KiB，缓冲未被宿主消费时不发起下一笔读取。
      if (!closing && !reading && credit) {
        final available = signals == null
            ? math.min(_availableBytes(), Win32SerialTransport.readBatchBytes)
            : Win32SerialTransport.readBatchBytes;
        if (available > 0) {
          driver.startRead(available);
          reading = true;
        } else {
          _publishRead(null);
        }
      }
      if (!reading || (_readWatching && !queryPending)) return;
      final done = driver.pollRead();
      if (done.pending) {
        if (signals != null && !_readWatching && !closing) {
          signals.watchReadCompletion();
          _readWatching = true;
        }
        return;
      }

      reading = false;
      _readWatching = false;
      final cancelled = readCancel;
      readCancel = false;
      final prefix = _receivePrefix;
      _receivePrefix = null;
      if (done.error != null) {
        if (!cancelled) {
          if (!closing) _publishRead(prefix);
          fault(StateError(done.error!));
        }
      } else {
        final source = driver;
        final combined =
            prefix != null &&
            !closing &&
            !cancelled &&
            source is Win32SerialDriver;
        final bytes = combined
            ? source.takeReadBytes(done.count!, prefix: prefix)
            : source.takeReadBytes(done.count!);
        if (!closing && !cancelled) {
          // 到达首字节时读操作可以结束。只追加一次此刻已在驱动内的字节，
          // 避免把同一批到达的数据拆成两条，同时不引入等待窗口。
          final buffered = signals == null ? 0 : _availableBytes();
          if (_receiveOverrun == 0 &&
              prefix == null &&
              bytes.length == 1 &&
              buffered > 0) {
            _receivePrefix = bytes;
            driver.startRead(
              math.min(buffered, Win32SerialTransport.readBatchBytes - 1),
            );
            reading = true;
            _pumpReceive(queryPending: true);
            return;
          }
          if (prefix != null && !combined) {
            final merged = Uint8List(prefix.length + bytes.length)
              ..setAll(0, prefix)
              ..setAll(prefix.length, bytes);
            _publishRead(merged);
          } else {
            _publishRead(bytes.isEmpty ? null : bytes);
          }
        }
      }
      if (_purgeAfterRead) _purge();
    } catch (error) {
      fault(error);
    }
  }

  int _availableBytes() {
    final count = driver.availableBytes;
    if (driver case final SerialReceiveOverrunSignals source) {
      _receiveOverrun |= source.takeReceiveOverrun();
    }
    return count;
  }

  void _publishRead(Uint8List? bytes) {
    if (bytes == null && _receiveOverrun == 0) return;
    _receivedDuringPoll = true;
    _idlePollMs = _activePollMs;
    credit = false;
    // 普通批次经 TransferableTypedData 零拷贝移交所有权；缺口与该批数据共用一个 credit。
    final transferable = bytes == null
        ? null
        : TransferableTypedData.fromList([bytes]);
    host.send(
      _receiveOverrun == 0 ? transferable! : ['rx', transferable, _receiveOverrun],
    );
    _receiveOverrun = 0;
  }
}

class _WorkerWrite {
  _WorkerWrite(
    this.id,
    this.length,
    this.deadline,
    this.fastPollUntil,
    this.loop,
  );
  final int id;
  final int length;
  final int deadline, fastPollUntil;
  final (_WorkerLoop, Uint8List)? loop;
  String? cancelReason;
  bool resultSent = false;
  bool cancelRequested = false;
  bool watchingCompletion = false;
}
