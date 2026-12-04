part of 'communication_runtime.dart';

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
    required VoidCallback onRetired,
    required VoidCallback onUnconfirmed,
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
        _recordAccepted(entry.onWritten, entry.bytes, entry.epoch, accepted);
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
  final _SessionWriteObserver? onWritten;
  final Object? scope;
  final int epoch, timeoutMs;
  final VoidCallback? onStarted;
  final Uint8List bytes;
  final result = Completer<SerialWriteResult>();
  Timer? timer, deadline;
}

void _recordAccepted(
  _SessionWriteObserver? observer,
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
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    );
  }
}
