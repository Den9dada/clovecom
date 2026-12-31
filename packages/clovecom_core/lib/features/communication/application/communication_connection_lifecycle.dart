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
  final CoreVoidCallback onChanged;
  final void Function(ConnectionChannel) onLinkChanged;
  final void Function(RawPacket) onPacket;
  final void Function(ConnectionChannel, String) onReceiveGap;
  final _physicalResources = PhysicalResourceLock();

  Future<void> open(ConnectionChannel c) {
    final lifecycle = c.lifecycle;
    return lifecycle.opening ??= _open(c).whenComplete(() {
      lifecycle.opening = null;
      if (!isDisposed()) onChanged();
    });
  }

  Future<void> _open(ConnectionChannel c) async {
    final lifecycle = c.lifecycle;
    if (isDisposed()) throw StateError('内核已释放');
    final id = c.definition.id;
    if (!c.snapshot.completelyClosed &&
        c.phase != ConnectionPhase.reconnecting) {
      return;
    }
    final definition = c.definitionForOpen;
    final driver = interfaces.driver(definition.driverId);
    final resource = driver.physicalResource(definition);
    if (resource != null) {
      lifecycle.releasePhysicalResource ??= _physicalResources.acquire(
        resource,
        id,
      );
    }
    final generation = ++lifecycle.generation;
    c.beginOpening();
    onChanged();
    try {
      final cancellation = lifecycle.openCancellation =
          TcpConnectCancellation();
      final createTransport = factory;
      final transport = await (createTransport != null
          ? createTransport(definition)
          : interfaces.open(definition, cancellation: cancellation));
      c.setPendingTransport(transport);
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
          unawaited(
            _transportFailed(
              c,
              transport,
              state.error ?? '链路已断开',
              disconnectKind: state.disconnectKind,
            ),
          );
          return;
        }
        c.updateTransportState(state);
        onLinkChanged(c);
        onChanged();
      });
      lifecycle.retryAttempt = 0;
      lifecycle.transientReconnecting = false;
      c.markOpened(transport, transport.state);
      onChanged();
    } catch (error) {
      if (generation != lifecycle.generation) return;
      c.beginClosing();
      try {
        await _teardown(c);
      } catch (closeError) {
        c.setDetail('关闭未完成：$closeError');
        onChanged();
        rethrow;
      }
      if (generation != lifecycle.generation || isDisposed()) return;
      c.setDetail('$error');
      if (lifecycle.transientReconnecting) {
        final ready = await driver.isReconnectReady(definition);
        if (generation != lifecycle.generation || isDisposed()) return;
        // 烧录期间（如 Keil 使用 CMSIS-DAP）探针可能短暂被占用或重枚举：
        // 前 3 次重试宽容继续等待，避免烧录中途过早放弃自动续接。
        if (ready || lifecycle.retryAttempt < 3) {
          _scheduleRetry(c);
          return;
        }
        lifecycle.transientReconnecting = false;
        if (driver.autoReconnect(definition)) {
          _enterWaitForDevice(c);
          return;
        }
      } else if (driver.autoReconnect(definition)) {
        final ready = await driver.isReconnectReady(definition);
        if (generation != lifecycle.generation || isDisposed()) return;
        if (ready) {
          _scheduleRetry(c);
        } else {
          _enterWaitForDevice(c);
        }
        return;
      }
      c.markFailed('$error');
      _releasePhysical(c);
      onChanged();
      rethrow;
    }
  }

  Future<void> _teardown(ConnectionChannel c) =>
      c.lifecycle.teardown ??= _performTeardown(c)
          .whenComplete(() => c.lifecycle.teardown = null);
  Future<void> _performTeardown(ConnectionChannel c) async {
    final lifecycle = c.lifecycle;
    c.rejectPendingWrites('连接已断开，未执行');
    final transport = c.takeTransportForTeardown();
    try {
      await lifecycle.inputSub?.cancel();
      await lifecycle.stateSub?.cancel();
      lifecycle.inputSub = null;
      lifecycle.stateSub = null;
      await transport?.close();
      // close 成功是独立的结束证明，settled 异常会保留写入屏障。
      c.confirmTransportClosed();
      await c.waitForInFlightWrites();
    } catch (_) {
      c.restoreTransportOnTeardownError(transport);
      rethrow;
    }
  }

  Future<void> _transportFailed(
    ConnectionChannel c,
    CommunicationTransport transport,
    String reason, {
    TransportDisconnectKind disconnectKind = TransportDisconnectKind.normal,
  }) async {
    final lifecycle = c.lifecycle;
    if (!identical(c.transport, transport)) return;
    final generation = lifecycle.generation;
    c.beginClosing(detail: reason);
    onLinkChanged(c);
    onChanged();
    try {
      await _teardown(c);
    } catch (error) {
      c.setDetail('关闭未完成：$error');
      onChanged();
      return;
    }
    if (generation != lifecycle.generation || isDisposed()) return;
    final driver = interfaces.driver(c.definition.driverId);
    switch (disconnectKind) {
      case TransportDisconnectKind.transientTarget:
        // 烧录/复位引起的目标瞬时中断：作为默认行为直接快速自动续接。
        lifecycle.transientReconnecting = true;
        _scheduleRetry(c);
      case TransportDisconnectKind.usbRemoved:
        // USB 物理断开：仅当用户开启“USB 断开后自动重连”时进入轻量等待态，
        // 未重新接入 USB 前不发起 open() 重连尝试。
        if (driver.autoReconnect(c.definition)) {
          _enterWaitForDevice(c);
        } else {
          c.markFailed(reason);
          _releasePhysical(c);
          onChanged();
        }
      case TransportDisconnectKind.normal:
        if (driver.autoReconnect(c.definition)) {
          _scheduleRetry(c);
        } else {
          c.markFailed(reason);
          _releasePhysical(c);
          onChanged();
        }
    }
  }

  void _enterWaitForDevice(ConnectionChannel c) {
    c.setDetail('USB 探针已断开，等待重新接入…');
    _scheduleWaitForDevice(c);
  }

  /// 轻量等待 USB 探针重新接入：仅只读检测探针是否重新出现，未接入前不发起真实连接；
  /// 检测到重新接入后额外留出 1.5s 驱动稳定冷静期，避开 Windows USB PnP 驱动初始化竞态。
  void _scheduleWaitForDevice(ConnectionChannel c) {
    final lifecycle = c.lifecycle;
    final generation = lifecycle.generation;
    c.markReconnecting();
    lifecycle.retry?.cancel();
    lifecycle.retry = Timer(const Duration(milliseconds: 1500), () async {
      lifecycle.retry = null;
      if (isDisposed() || lifecycle.generation != generation) return;
      final driver = interfaces.driver(c.definition.driverId);
      final ready = await driver.isReconnectReady(c.definition);
      if (isDisposed() || lifecycle.generation != generation) return;
      if (ready) {
        c.setDetail('检测到 USB 探针接入，等待驱动就绪…');
        onChanged();
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        if (isDisposed() || lifecycle.generation != generation) return;
        final stillReady = await driver.isReconnectReady(c.definition);
        if (isDisposed() || lifecycle.generation != generation) return;
        if (stillReady) {
          lifecycle.retryAttempt = 0;
          unawaited(open(c));
        } else {
          _enterWaitForDevice(c);
        }
      } else {
        _scheduleWaitForDevice(c);
      }
    });
    onChanged();
  }

  void _releasePhysical(ConnectionChannel c) {
    final lifecycle = c.lifecycle;
    lifecycle.releasePhysicalResource?.call();
    lifecycle.releasePhysicalResource = null;
  }

  void _scheduleRetry(ConnectionChannel c) {
    final lifecycle = c.lifecycle;
    c.markReconnecting();
    final maxMs = interfaces
        .driver(c.definition.driverId)
        .reconnectMaxDelay(c.definition)
        .inMilliseconds;
    // 烧录/复位引起的瞬时断连首次重连礼让至 maxMs（生产默认 2s），
    // 为任意外部烧录工具留出完整下载窗口，避免中途抢占探针。
    final politeFirstTransient =
        lifecycle.transientReconnecting &&
        lifecycle.retryAttempt == 0 &&
        retryBase.inMilliseconds >= 200;
    final delayMs = politeFirstTransient
        ? maxMs
        : (retryBase.inMilliseconds *
                  (1 << lifecycle.retryAttempt.clamp(0, 16)))
              .clamp(retryBase.inMilliseconds, maxMs);
    final delay = Duration(milliseconds: delayMs);
    lifecycle.retryAttempt++;
    lifecycle.retry?.cancel();
    lifecycle.retry = Timer(delay, () {
      lifecycle.retry = null;
      unawaited(open(c));
    });
    onChanged();
  }

  Future<void> close(ConnectionChannel c) {
    final lifecycle = c.lifecycle;
    return lifecycle.closing ??= _close(c).whenComplete(() {
      lifecycle.closing = null;
      if (!isDisposed()) onChanged();
    });
  }

  Future<void> _close(ConnectionChannel c) async {
    final lifecycle = c.lifecycle;
    if (c.phase == ConnectionPhase.closed) return;
    lifecycle.transientReconnecting = false;
    lifecycle.retry?.cancel();
    lifecycle.retry = null;
    ++lifecycle.generation;
    lifecycle.openCancellation?.cancel();
    c.beginClosing(rejectReason: '连接已断开，未执行');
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
      c.setDetail('关闭未完成：$error');
      onChanged();
      rethrow;
    }
    _releasePhysical(c);
    c.markClosed();
    onChanged();
  }
}
