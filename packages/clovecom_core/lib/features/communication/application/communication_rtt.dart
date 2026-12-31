part of 'communication_runtime.dart';

/// 连接持有临时通道和失焦释放资格。仅用户偏好进入持久配置。
extension RttConnections on CommunicationRuntime {
  /// 当前 RTT 连接是否正处于通道切换或运行时控制忙碌状态。
  bool isRttControlBusy(String id) =>
      _connections[id]?.lifecycle.rttControlBusy ?? false;

  /// 读取强类型 RTT 运行时快照（供 GUI 消费，避免跨 seam 手工反序列化 Map）。
  Future<RttRuntimeSnapshot?> readRttRuntime(String id) async {
    final c = _connections[id];
    final params = c?.definition.rtt;
    if (c == null || params == null) return null;
    final state = await readConnectionRuntime(id);
    if (state == null) return null;
    return RttRuntimeSnapshot.fromMap(state, fallbackParams: params);
  }

  /// 下发强类型 RTT 运行时补丁并返回最新快照。
  Future<RttRuntimeSnapshot?> writeRttRuntime(
    String id,
    RttRuntimePatch patch,
  ) async {
    final c = _connections[id];
    final params = c?.definition.rtt;
    if (c == null || params == null) return null;
    final next = await writeConnectionRuntime(id, patch.toMap());
    if (next == null) return null;
    return RttRuntimeSnapshot.fromMap(next, fallbackParams: params);
  }

  Future<void> setReleaseProbeOnBlur(String id, bool enabled) async {
    final c = _connections[id];
    if (_disposed || c == null) throw StateError('连接已关闭');
    c.setReleaseProbeOnBlur(enabled);
    _configuration.changed();
    notifyListeners();
    await flushConfiguration();
  }

  void _notifyRttIdle(ConnectionChannel c) {
    if (!c.lifecycle.notifyWhenIdle) return;
    c.lifecycle.notifyWhenIdle = false;
    _bindingsChanged();
  }

  /// 只要有一项尚未结束，就等下一次占用状态变化再复核焦点。
  Future<void> releaseProbeForBlur(String id) async {
    final c = _connections[id];
    if (_disposed || c == null) return;
    final rtt = c.definition.rtt;
    final life = c.lifecycle;
    if (rtt == null || rtt.backend != RttBackendKind.probeRs ||
        !rtt.releaseProbeOnBlur || life.releasedForBlur || life.disconnecting ||
        (c.phase != ConnectionPhase.open &&
         c.phase != ConnectionPhase.opening &&
         c.phase != ConnectionPhase.reconnecting)) {
      return;
    }
    if (life.rttControlBusy || c.task != null || isLoopActive(id)) return;
    if (c.isWriteBusy || c.hasPendingWrites) {
      life.notifyWhenIdle = true;
      return;
    }
    final transport = c.transport;
    if (transport is RttSessionTransport && transport.busy) return;
    life.releasedForBlur = true;
    try {
      // 复用同一条关闭路径，取消可能重新占用探针的自动重试。
      await _connectionLifecycle.close(c);
    } catch (_) {
      life.releasedForBlur = false;
      rethrow;
    }
  }

  Future<void> resumeProbeAfterBlur(String id) async {
    final c = _connections[id];
    if (_disposed || c == null || !c.lifecycle.releasedForBlur ||
        !c.snapshot.completelyClosed || c.definition.rtt?.releaseProbeOnBlur != true) {
      return;
    }
    c.lifecycle.releasedForBlur = false;
    await _connectionLifecycle.open(c);
  }

  Future<Map<String,dynamic>> _writeRttRuntime(
    ConnectionChannel c,
    RuntimeControlCommunicationTransport ctrl,
    Map<String,dynamic> patch,
  ) async {
    final life = c.lifecycle;
    final switching = patch['upChannel'] != null || patch['downChannel'] != null;
    if (_disposed || c.phase != ConnectionPhase.open) throw StateError('RTT 已断开');
    if (life.rttControlBusy || (switching && (c.task != null ||
        isLoopActive(c.definition.id) || (ctrl is RttSessionTransport && ctrl.hasBridgeClients)))) {
      throw StateError('RTT 通道正在使用');
    }
    final generation = life.generation;
    life.rttControlBusy = true;
    life.switchingRtt = switching;
    bool current() => !_disposed && identical(c.transport, ctrl) &&
        c.phase == ConnectionPhase.open && life.generation == generation;
    try {
      if (switching) {
        notifyListeners();
        // 先拒绝新写入。已被接收的 FIFO 和在途原生写入保持原来的目标。
        await c.drainWrites().timeout(sendBudget.queueTimeout);
        if (!current()) throw StateError('连接已关闭');
      }
      final result = await ctrl.writeRuntime(patch);
      if (!current()) throw StateError('连接已关闭');
      if (switching) {
        final snapshot = RttRuntimeSnapshot.fromMap(result, fallbackParams: c.definition.rtt!);
        if (snapshot.channelStatus == RttChannelStatus.confirmed && snapshot.hasUpChannel) {
          life.rttSelection = (up: snapshot.upChannel, down: snapshot.downChannel);
        }
      }
      return result;
    } finally {
      life.rttControlBusy = false;
      life.switchingRtt = false;
      _bindingsChanged();
    }
  }
}
