part of 'communication_runtime.dart';

class _ConnectionLifecycle {
  _ConnectionLifecycle({
    required this.interfaces,
    required this.factory,
    required this.retryBase,
    required this.isDisposed,
    required this.onChanged,
    required this.onLinkChanged,
    required this.onPacket,
    required this.onReceiveGap,
  });

  final InterfaceRegistry interfaces;
  final CommunicationTransportFactory? factory;
  final Duration retryBase;
  final bool Function() isDisposed;
  final VoidCallback onChanged;
  final void Function(_Connection) onLinkChanged;
  final void Function(RawPacket) onPacket;
  final void Function(_Connection, String) onReceiveGap;
  final _physicalResources = PhysicalResourceLock();

  Future<void> open(_Connection c) {
    final lifecycle = c.lifecycle;
    return lifecycle.opening ??= _open(c).whenComplete(() {
      lifecycle.opening = null;
      if (!isDisposed()) onChanged();
    });
  }

  Future<void> _open(_Connection c) async {
    final lifecycle = c.lifecycle;
    if (isDisposed()) throw StateError('内核已释放');
    final id = c.definition.id;
    if (!c.snapshot.completelyClosed &&
        c.phase != ConnectionPhase.reconnecting) {
      return;
    }
    final definition = c.definition;
    final driver = interfaces.driver(definition.driverId);
    final resource = driver.physicalResource(definition);
    if (resource != null) {
      lifecycle.releasePhysicalResource ??= _physicalResources.acquire(
        resource,
        id,
      );
    }
    final generation = ++lifecycle.generation;
    c.phase = ConnectionPhase.opening;
    c.detail = null;
    onChanged();
    try {
      final cancellation = lifecycle.openCancellation =
          TcpConnectCancellation();
      final createTransport = factory;
      final transport = await (createTransport != null
          ? createTransport(definition)
          : interfaces.open(definition, cancellation: cancellation));
      c.transport = transport;
      if (generation != lifecycle.generation || isDisposed()) {
        await _teardown(c);
        return;
      }
      if (transport.state.closed || transport.state.error != null) {
        throw StateError(transport.state.error ?? '链路在打开期间结束');
      }
      lifecycle.inputSub = transport.incoming.listen(
        (input) {
          if (!identical(c.transport, transport) ||
              lifecycle.generation != generation) {
            return;
          }
          onPacket(
            RawPacket.fromInput(
              input,
              connectionId: id,
              receivedAt: DateTime.now(),
              epoch: c.epoch,
              sequence: ++lifecycle.sequence,
              peer: c.peer,
            ),
          );
        },
        onError: (Object error) {
          if (error is SerialReceiveOverrun) {
            if (identical(c.transport, transport) &&
                lifecycle.generation == generation &&
                !isDisposed()) {
              final reason = error.toString();
              onReceiveGap(c, reason);
            }
            return;
          }
          unawaited(_transportFailed(c, transport, '$error'));
        },
        onDone: () => _transportFailed(c, transport, '接收已结束'),
      );
      lifecycle.stateSub = transport.states.listen((state) {
        if (!identical(c.transport, transport) ||
            lifecycle.generation != generation) {
          return;
        }
        if (state.closed || state.error != null) {
          unawaited(_transportFailed(c, transport, state.error ?? '链路已断开'));
          return;
        }
        if (c.peer != state.peer || c.writable != state.writable) {
          c.epoch++;
          c.sends.rejectPending('链路轮次已变化，未执行');
        }
        c.peer = state.peer;
        c.writable = state.writable;
        c.phase = state.listening && !state.writable
            ? ConnectionPhase.listening
            : ConnectionPhase.open;
        c.detail = state.detail ?? state.peer;
        onLinkChanged(c);
        onChanged();
      });
      c.interfaceAvailable = true;
      c.availabilityDetail = null;
      lifecycle.retryAttempt = 0;
      c.epoch++;
      c.peer = transport.state.peer;
      c.detail = transport.state.detail ?? transport.state.peer;
      c.writable = transport.state.writable;
      c.phase = transport.state.listening && !c.writable
          ? ConnectionPhase.listening
          : ConnectionPhase.open;
      onChanged();
    } catch (error) {
      if (generation != lifecycle.generation) return;
      c.writable = false;
      c.phase = ConnectionPhase.closing;
      try {
        await _teardown(c);
      } catch (closeError) {
        c.detail = '关闭未完成：$closeError';
        onChanged();
        rethrow;
      }
      if (generation != lifecycle.generation || isDisposed()) return;
      c.detail = '$error';
      if (driver.autoReconnect(definition)) {
        _scheduleRetry(c);
        return;
      }
      c.phase = ConnectionPhase.failed;
      c.detail = '$error';
      _releasePhysical(c);
      onChanged();
      rethrow;
    }
  }

  Future<void> _teardown(_Connection c) =>
      c.lifecycle.teardown ??= _performTeardown(c)
          .whenComplete(() => c.lifecycle.teardown = null);
  Future<void> _performTeardown(_Connection c) async {
    final lifecycle = c.lifecycle;
    c.sends.rejectPending('连接已断开，未执行');
    final transport = c.transport;
    c.transport = null;
    try {
      await lifecycle.inputSub?.cancel();
      await lifecycle.stateSub?.cancel();
      lifecycle.inputSub = null;
      lifecycle.stateSub = null;
      await transport?.close();
      // close 成功是独立的结束证明，settled 异常会保留写入屏障。
      c.sends.confirmTransportClosed();
      await c.sends.waitForInFlight();
    } catch (_) {
      c.transport = transport;
      rethrow;
    }
  }

  Future<void> _transportFailed(
    _Connection c,
    CommunicationTransport transport,
    String reason,
  ) async {
    final lifecycle = c.lifecycle;
    if (!identical(c.transport, transport)) return;
    final generation = lifecycle.generation;
    c.writable = false;
    c.detail = reason;
    c.phase = ConnectionPhase.closing;
    onLinkChanged(c);
    onChanged();
    try {
      await _teardown(c);
    } catch (error) {
      c.detail = '关闭未完成：$error';
      onChanged();
      return;
    }
    if (generation != lifecycle.generation || isDisposed()) return;
    if (interfaces.driver(c.definition.driverId).autoReconnect(c.definition)) {
      _scheduleRetry(c);
    } else {
      c.phase = ConnectionPhase.failed;
      _releasePhysical(c);
      onChanged();
    }
  }

  void _releasePhysical(_Connection c) {
    final lifecycle = c.lifecycle;
    lifecycle.releasePhysicalResource?.call();
    lifecycle.releasePhysicalResource = null;
  }

  void _scheduleRetry(_Connection c) {
    final lifecycle = c.lifecycle;
    c.phase = ConnectionPhase.reconnecting;
    c.writable = false;
    final delay = Duration(
      milliseconds:
          (retryBase.inMilliseconds *
                  (1 << lifecycle.retryAttempt.clamp(0, 16)))
              .clamp(retryBase.inMilliseconds, 30000),
    );
    lifecycle.retryAttempt++;
    lifecycle.retry?.cancel();
    lifecycle.retry = Timer(delay, () {
      lifecycle.retry = null;
      unawaited(open(c));
    });
    onChanged();
  }

  Future<void> close(_Connection c) {
    final lifecycle = c.lifecycle;
    return lifecycle.closing ??= _close(c).whenComplete(() {
      lifecycle.closing = null;
      if (!isDisposed()) onChanged();
    });
  }

  Future<void> _close(_Connection c) async {
    final lifecycle = c.lifecycle;
    if (c.phase == ConnectionPhase.closed) return;
    lifecycle.retry?.cancel();
    lifecycle.retry = null;
    ++lifecycle.generation;
    lifecycle.openCancellation?.cancel();
    c.sends.rejectPending('连接已断开，未执行');
    c.phase = ConnectionPhase.closing;
    c.writable = false;
    onLinkChanged(c);
    onChanged();
    try {
      await lifecycle.opening;
    } catch (_) {
      /* 打开失败仍继续回收残留资源。 */
    }
    try {
      await _teardown(c);
    } catch (error) {
      c.detail = '关闭未完成：$error';
      onChanged();
      rethrow;
    }
    _releasePhysical(c);
    c.phase = ConnectionPhase.closed;
    onChanged();
  }
}

class _ConnectionLifecycleState {
  int sequence = 0;
  int generation = 0;
  int retryAttempt = 0;
  Timer? retry;
  Future<void>? opening;
  Future<void>? closing;
  Future<void>? teardown;
  TcpConnectCancellation? openCancellation;
  StreamSubscription<TransportInput>? inputSub;
  StreamSubscription<CommunicationTransportState>? stateSub;
  VoidCallback? releasePhysicalResource;

  bool get disconnecting => closing != null || teardown != null;
  bool get settled =>
      opening == null && closing == null && teardown == null && retry == null;
}
