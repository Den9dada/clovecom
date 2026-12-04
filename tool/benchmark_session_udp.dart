part of 'benchmark_session_view.dart';

const _udpDuration = Duration(seconds: 5);
const _udpPayloadBytes = 1200;

class _MeasuredUdpTransport implements CommunicationTransport {
  _MeasuredUdpTransport(this._inner);

  final WindowsUdpTransport _inner;
  final dispatchMicros = <int>[];

  @override
  CommunicationTransportState get state => _inner.state;

  @override
  Stream<CommunicationTransportState> get states => _inner.states;

  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) =>
      _inner.write(bytes, timeoutMs);

  @override
  Future<void> close() => _inner.close();

  @override
  Stream<TransportInput> get incoming => _inner.incoming.transform(
    StreamTransformer.fromHandlers(
      handleData: (input, sink) {
        final started = Timeline.now;
        sink.add(input);
        dispatchMicros.add(Timeline.now - started);
      },
    ),
  );
}

Future<({int sent, int port, int elapsedMicros, int wouldBlock})>
_startUdpSource(int port, int rate) =>
    Isolate.run(() => _sendUdpBenchmarkPackets(port, rate));

Future<({int sent, int port, int elapsedMicros, int wouldBlock})>
_sendUdpBenchmarkPackets(int port, int rate) async {
  final socket = await WindowsUdpTransport.open(
    UdpPrefs(nicKey: '127.0.0.1', unicastHost: '127.0.0.1', unicastPort: port),
  );
  final payload = Uint8List(_udpPayloadBytes)
    ..fillRange(4, _udpPayloadBytes, 65);
  final header = ByteData.sublistView(payload);
  final total = rate * _udpDuration.inSeconds;
  final clock = Stopwatch()..start();
  var sent = 0, wouldBlock = 0;
  try {
    while (sent < total) {
      if (clock.elapsed > const Duration(seconds: 15)) {
        throw StateError('本机 UDP 发包超时，已发送 $sent/$total，缓冲等待 $wouldBlock 次');
      }
      final due = min(total, clock.elapsedMicroseconds * rate ~/ 1000000);
      final end = min(due, sent + 64);
      if (sent == end) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
        continue;
      }
      while (sent < end) {
        header.setUint32(0, sent + 1);
        try {
          await socket.send(payload);
        } on SocketException catch (error) {
          if (error.osError?.errorCode != 10035) rethrow;
          wouldBlock++;
          await Future<void>.delayed(const Duration(milliseconds: 2));
          break;
        }
        sent++;
      }
      if (due > end) await Future<void>.delayed(Duration.zero);
    }
    return (
      sent: sent,
      port: socket.boundPort,
      elapsedMicros: clock.elapsedMicroseconds,
      wouldBlock: wouldBlock,
    );
  } finally {
    await socket.close();
  }
}

Future<void> _measureUdpSession(int rate, {required bool showSession}) async {
  RangeError.checkValueInInterval(rate, 100, 10000, '报文/秒');
  final root = await Directory.systemTemp.createTemp('clovecom-udp-view-');
  const prefs = UdpPrefs(nicKey: '127.0.0.1');
  final socket = await WindowsUdpTransport.open(prefs);
  final transport = _MeasuredUdpTransport(socket);
  final runtime = CommunicationRuntime(
    transportFactory: (_) async => transport,
  );
  final sessions = CommunicationSessions(
    runtime: runtime,
    defaults: DisplayConfig.new,
    historyRoot: () async => root,
    historyMaxBytes: 96 * 1024 * 1024,
  );
  final frames = <FrameTiming>[];
  final binding = SchedulerBinding.instance;
  StreamSubscription<RawPacket>? received;
  StreamSubscription<RawPacket>? tasks;
  Timer? historySampler;
  try {
    const id = 'udp-benchmark';
    await sessions.ready;
    runtime.addConnection(
      ConnectionDefinition.network(
        id: id,
        name: 'UDP 回环基准',
        protocol: InterfaceProtocol.udp,
        udp: prefs,
      ),
    );
    await sessions.connect(id, sessions.layout.groups.first);
    final session = sessions[id]!;
    final channel = runtime
        .beginProtocolTask(id, ProtocolTaskKind.fileSend)!
        .channel!;
    await channel.ready;
    final ingress = <int>[];
    final taskSequences = <int>[];
    String? peer;
    var peakPending = 0;
    String? invalid;
    tasks = channel.rawPackets.listen((packet) {
      taskSequences.add(packet.sequence);
    });
    received = runtime.packets.listen((packet) {
      peer ??= packet.peer;
      if (!packet.datagram ||
          packet.peer != peer ||
          packet.epoch != channel.connection.epoch ||
          packet.bytes.length != _udpPayloadBytes) {
        invalid ??=
            '报文=${packet.datagram}，来源=${packet.peer}，'
            '轮次=${packet.epoch}/${channel.connection.epoch}，长度=${packet.bytes.length}';
        return;
      }
      ingress.add(ByteData.sublistView(packet.bytes as Uint8List).getUint32(0));
      peakPending = max(peakPending, sessions.pendingInputBytes);
    });

    runApp(
      MaterialApp(
        home: Scaffold(
          body: showSession
              ? CommunicationSessionDataView(
                  session: session,
                  saveDisplay: () {},
                  layoutMenu: const [],
                )
              : const SizedBox.expand(),
        ),
      ),
    );
    await binding.endOfFrame;
    binding.addTimingsCallback(frames.addAll);
    final sampleClock = Stopwatch()..start();
    var peakHistoryPending = 0;
    int? firstHistoryGapMs;
    historySampler = Timer.periodic(const Duration(milliseconds: 20), (_) {
      peakHistoryPending = max(
        peakHistoryPending,
        session.history.pendingWriteBytes,
      );
      if (session.history.truncated) {
        firstHistoryGapMs ??= sampleClock.elapsedMilliseconds;
      }
    });
    final sent = await _startUdpSource(socket.boundPort, rate);
    await Future<void>.delayed(const Duration(milliseconds: 750));
    historySampler.cancel();
    binding.removeTimingsCallback(frames.addAll);
    await session.history.flush();

    if (invalid != null ||
        ingress.isEmpty ||
        peer != '127.0.0.1:${sent.port}' ||
        taskSequences.length != ingress.length ||
        (showSession && frames.isEmpty) ||
        transport.dispatchMicros.isEmpty) {
      throw StateError(
        'UDP 样本不完整，发送=${sent.sent}，入队=${ingress.length}，'
        '任务=${taskSequences.length}，来源=$peer/127.0.0.1:${sent.port}，'
        '帧=${frames.length}，投递计时=${transport.dispatchMicros.length}，'
        '首个异常报文=$invalid',
      );
    }
    for (var i = 0; i < ingress.length; i++) {
      if (taskSequences[i] != i + 1 ||
          ingress[i] > sent.sent ||
          (i > 0 && ingress[i] <= ingress[i - 1])) {
        throw StateError('UDP 交付的顺序或连接内序号不一致');
      }
    }
    var checked = 0;
    var historyGaps = 0;
    var cursor = 0;
    final historyGapNotice = RegExp(r'^历史缺口：(\d+) 条记录未能保存$');
    while (cursor < session.history.publishedSequence) {
      final page = await session.history.readPage(after: cursor);
      if (page.records.isEmpty) throw StateError('历史页缺失');
      for (final record in page.records) {
        final packet = record.packet;
        if (packet == null) {
          final gap = historyGapNotice.firstMatch(record.notice ?? '');
          if (gap != null) historyGaps += int.parse(gap.group(1)!);
          continue;
        }
        if (!packet.datagram ||
            packet.peer != peer ||
            packet.epoch != channel.connection.epoch ||
            packet.bytes.length != _udpPayloadBytes ||
            ingress[packet.sequence - 1] !=
                ByteData.sublistView(packet.bytes as Uint8List).getUint32(0)) {
          throw StateError('UDP 历史报文与接收内容不同');
        }
        checked++;
      }
      cursor = page.records.last.sequence;
    }
    if (session.history.error != null ||
        session.history.truncated != (historyGaps > 0) ||
        checked + historyGaps != session.receivedPackets ||
        session.receivedPackets + session.missedInputPackets !=
            ingress.length) {
      throw StateError(
        'UDP 历史校验不完整：$checked/${ingress.length}，'
        '历史缺口 $historyGaps，应用队列缺口 ${session.missedInputPackets}，'
        '历史错误 ${session.history.error}',
      );
    }
    transport.dispatchMicros.sort();
    stdout.writeln(
      'UDP 本机回环（${showSession ? '会话视图' : '空视图'}）$rate 报/秒目标，'
      '实际 ${(sent.sent * 1000000 / sent.elapsedMicros).toStringAsFixed(0)} 报/秒，'
      '发送 ${sent.sent}，投递 ${ingress.length}，历史 $checked，'
      '接收前缺口 ${sent.sent - ingress.length}，'
      '应用队列缺口 ${session.missedInputPackets}，历史缺口 $historyGaps，'
      '发送缓冲等待 ${sent.wouldBlock} 次，接收队列峰值 $peakPending B',
    );
    stdout.writeln(
      '同步投递 P50/P95/P99 ${_percentiles(transport.dispatchMicros)} µs',
    );
    stdout.writeln(
      '历史待写采样峰值 $peakHistoryPending/${session.history.pendingLimit} B，'
      '首次观察到历史缺口 ${firstHistoryGapMs == null ? '无' : '$firstHistoryGapMs ms'}',
    );
    if (showSession) {
      _reportUdpFrames(frames);
    }
  } finally {
    historySampler?.cancel();
    binding.removeTimingsCallback(frames.addAll);
    await tasks?.cancel();
    await received?.cancel();
    runApp(const SizedBox());
    await binding.endOfFrame;
    await runtime.dispose();
    sessions.dispose();
    await transport.close();
    await root.delete(recursive: true);
  }
}

void _reportUdpFrames(List<FrameTiming> frames) {
  int vsync(FrameTiming frame) =>
      frame.timestampInMicroseconds(FramePhase.vsyncStart);
  final origin = frames.map(vsync).reduce(min);
  final firstSecond = origin + Duration.microsecondsPerSecond;
  final fourthSecond = origin + 4 * Duration.microsecondsPerSecond;
  for (final (phase, samples) in [
    ('全程', frames),
    ('首帧起第 1 秒', frames.where((frame) => vsync(frame) < firstSecond).toList()),
    (
      '首帧后第 1–4 秒',
      frames.where((frame) {
        final start = vsync(frame);
        return start >= firstSecond && start < fourthSecond;
      }).toList(),
    ),
  ]) {
    if (samples.isEmpty) {
      stdout.writeln('UDP 帧 $phase：无样本');
      continue;
    }
    List<int> measure(Duration Function(FrameTiming) timing) =>
        samples.map((frame) => timing(frame).inMicroseconds).toList()..sort();
    final span = measure((frame) => frame.totalSpan);
    final build = measure((frame) => frame.buildDuration);
    final raster = measure((frame) => frame.rasterDuration);
    final overhead = measure((frame) => frame.vsyncOverhead);
    stdout.writeln(
      'UDP 帧 $phase：${samples.length} 帧，P50/P95/P99（µs）'
      '垂直同步至光栅化完成 ${_percentiles(span)}，构建 ${_percentiles(build)}，'
      '光栅化 ${_percentiles(raster)}，构建前等待 ${_percentiles(overhead)}，'
      '超过 16.67 ms 的帧 ${span.where((us) => us > 16667).length}',
    );
  }
}
