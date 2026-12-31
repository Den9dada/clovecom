import 'dart:io';
import 'dart:typed_data';

import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/application/debug_session_controller.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom_core/features/protocol_editor/protocol_editor.dart';
import 'package:clovecom_core/shared/transport/recording.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../src/application/communication_runtime_test.dart'
    show eventually;
import '../../../support/communication_transports.dart'
    show add, RecordingTransport;

void main() {
  late Directory root;
  setUp(
    () async =>
        root = await Directory.systemTemp.createTemp('debug-ctrl-test-'),
  );
  tearDown(() async => root.delete(recursive: true));

  Future<
    ({
      RecordingTransport transport,
      CommunicationRuntime runtime,
      CommunicationSessions sessions,
      OpenCommunicationSession session,
      DebugSessionController controller,
    })
  >
  openSession({ProtocolLibrary? protocolLibrary}) async {
    final transport = RecordingTransport()..finish();
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport,
    );
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
      historyRoot: () async => root,
      protocolLibrary: protocolLibrary,
    );
    addTearDown(() async {
      await runtime.dispose();
      sessions.dispose();
    });
    await sessions.ready;
    add(runtime, 'a');
    await sessions.connect('a', sessions.layout.groups.first);
    final session = sessions['a']!;
    final controller = DebugSessionController.of(session);
    return (
      transport: transport,
      runtime: runtime,
      sessions: sessions,
      session: session,
      controller: controller,
    );
  }

  test('实时刷新、暂停积压与恢复跟随均通过控制器接口完成', () async {
    final env = await openSession();
    final ctrl = env.controller;
    ctrl.resetWindow(follow: true);

    env.transport.input.add(TransportInput(Uint8List.fromList([0x01, 0x02])));
    await eventually(() => env.session.latestSequence != null);
    expect(ctrl.refreshLiveWindow(hexAsciiStride: 16), isTrue);
    expect(ctrl.windowRecords.length, 1);

    ctrl.pause();
    env.transport.input.add(TransportInput(Uint8List.fromList([0x03, 0x04])));
    env.transport.input.add(TransportInput(Uint8List.fromList([0x05, 0x06])));
    await eventually(() => env.session.latestSequence! >= 3);
    expect(ctrl.pausedBacklog, 2);
    expect(ctrl.refreshLiveWindow(hexAsciiStride: 16), isFalse);

    ctrl.enterLiveFollow();
    expect(ctrl.paused, isFalse);
    expect(ctrl.following, isTrue);
    expect(ctrl.windowRecords.last.sequence, env.session.latestSequence);
  });

  test('跟底需要向下滚动或全历史松手，并在帧后复核窗口版本', () async {
    final env = await openSession();
    final ctrl = env.controller;
    env.transport.input.add(TransportInput(Uint8List.fromList([1])));
    await eventually(() => env.session.latestSequence != null);
    ctrl.enterLiveFollow();
    ctrl.enterBrowseMode();
    DebugTailAction action({bool drag = false}) =>
        ctrl.tailAction(extentAfter: 0, towardsLatest: false, dragEnded: drag);
    expect(action(), DebugTailAction.none);
    expect(action(drag: true), DebugTailAction.follow);
    final revision = ctrl.windowRevision;
    expect(ctrl.recheckTail(revision), DebugTailAction.follow);
    env.session.display.follow = false;
    expect(ctrl.recheckTail(revision), DebugTailAction.none);
    env.session.display.follow = true;
    final latest = env.session.latestSequence;
    env.transport.input.add(TransportInput(Uint8List.fromList([2])));
    await eventually(() => env.session.latestSequence != latest);
    expect(ctrl.recheckTail(revision), DebugTailAction.checkEdges);
    ctrl.resetWindow(follow: false);
    expect(ctrl.recheckTail(revision), DebugTailAction.none);
  });

  test('拖动使旧跟底和跳转失效，明确拖到末端仅在松手时恢复', () async {
    final env = await openSession();
    final ctrl = env.controller;
    ctrl.enterLiveFollow();
    ctrl.requestSeek(1);
    final old = ctrl.windowRevision;
    ctrl.beginHistoryDrag();
    expect(ctrl.seekTarget, isNull);
    expect(ctrl.viewportMode, DebugViewportMode.dragging);
    expect(ctrl.recheckTail(old), DebugTailAction.none);
    expect(
      ctrl.tailAction(extentAfter: 0, towardsLatest: true),
      DebugTailAction.none,
    );
    expect(ctrl.endHistoryDrag(atTail: true), DebugTailAction.follow);
    expect(ctrl.recheckTail(old), DebugTailAction.none);
    env.session.display.follow = false;
    ctrl.beginHistoryDrag();
    expect(ctrl.endHistoryDrag(atTail: true), DebugTailAction.none);
  });

  test('局部与跨页定位区分完成、预览、取消和暂停，旧操作不能恢复跟底', () async {
    final env = await openSession();
    final ctrl = env.controller;
    DebugSeekAction end({bool local = false}) => ctrl.beginSeekToFraction(
      1, first: 1, last: 900, local: local,
    );
    ctrl.enterLiveFollow();
    ctrl.enterBrowseMode();
    expect(end(), DebugSeekAction.follow);
    expect(end(local: true), DebugSeekAction.follow);
    ctrl.beginHistoryDrag();
    ctrl.requestSeek(100);
    final pending = ctrl.windowRevision;
    expect(end(), DebugSeekAction.preview);
    expect(ctrl.seekTarget, isNull);
    expect(ctrl.isCurrentWindow(pending), isFalse);
    ctrl.cancelHistoryDrag();
    expect(ctrl.endHistoryDrag(atTail: true), DebugTailAction.none);
    expect(ctrl.following, isFalse);
    ctrl.pause();
    expect(end(), DebugSeekAction.seek);
    expect(end(local:true), DebugSeekAction.move);
    expect(ctrl.canResumeFollow, isFalse);
    expect(ctrl.paused, isTrue);
    ctrl.resume();
    env.session.display.follow = false;
    expect(end(), DebugSeekAction.seek);
    ctrl.returnToLatest();
    expect(ctrl.following, isTrue);
  });

  group('向下补齐近期记录', () {
    Future<DebugSessionController> browse(
      OpenCommunicationSession session,
    ) async {
      await session.write(Uint8List.fromList([1]));
      await eventually(() => session.latestSequence == 1);
      final ctrl = DebugSessionController.of(session);
      ctrl.enterLiveFollow();
      ctrl.enterBrowseMode();
      return ctrl;
    }

    Future<HistoryAdjacentOutcome?> newer(DebugSessionController ctrl) =>
        ctrl.loadAdjacentPage(
          older: false,
          visibleAnchorSequence: () => ctrl.windowRecords.first.sequence,
          stillBrowsing: () => true,
        );

    test('已落盘的连续记录复用内存，反向滚动取消旧请求，每页最多 160 条', () async {
      final env = await openSession();
      final ctrl = await browse(env.session);
      for (var i = 0; i < 170; i++) {
        env.transport.input.add(TransportInput(Uint8List.fromList([i])));
      }
      await eventually(() => env.session.latestSequence == 171);
      await env.session.history.flush();
      expect(env.session.history.publishedSequence, 171);

      var down = true;
      final pending = ctrl.loadAdjacentPage(
        older: false,
        visibleAnchorSequence: () => fail('反向后不应再取旧锚点'),
        stillBrowsing: () => down,
      );
      down = false;
      expect(await pending, isNull);
      expect(ctrl.windowRecords.single.sequence, 1);

      expect((await newer(ctrl))?.advanced, isTrue);
      expect(ctrl.windowRecords.last, same(env.session.latest[160]));
      expect((await newer(ctrl))?.advanced, isTrue);
      expect(ctrl.windowRecords, env.session.latest);
      expect(await newer(ctrl), isNull);
    });

    test('长报文按页字节预算拆开，下一页紧接前一页', () async {
      final env = await openSession();
      final ctrl = await browse(env.session);
      for (var i = 0; i < 18; i++) {
        env.transport.input.add(TransportInput(Uint8List(32 * 1024)));
      }
      await eventually(() => env.session.latestSequence == 19);
      expect((await newer(ctrl))?.advanced, isTrue);
      final count = ctrl.windowRecords.length;
      final bytes = ctrl.windowRecords
          .skip(1)
          .fold<int>(0, (total, record) => total + record.cost);
      expect(bytes, lessThanOrEqualTo(512 * 1024));
      expect(bytes + env.session.latest[count].cost, greaterThan(512 * 1024));
      expect((await newer(ctrl))?.advanced, isTrue);
      expect(ctrl.windowRecords, env.session.latest);
    });

    test('隐藏接收时跳过连续接收记录，直接加载下一条发送记录', () async {
      final env = await openSession();
      final ctrl = await browse(env.session);
      env.session.display.hideReceive = true;
      env.transport.input.add(TransportInput(Uint8List.fromList([2])));
      await eventually(() => env.session.latestSequence == 2);
      await env.session.write(Uint8List.fromList([3]));
      await eventually(() => env.session.latestSequence == 3);
      await env.session.history.flush();
      expect((await newer(ctrl))?.advanced, isTrue);
      expect(ctrl.windowRecords.map((record) => record.sequence), [1, 3]);
      expect(ctrl.skippedReceive, isTrue);
    });
  });

  test('跨磁盘历史翻页、检索与代际重置守卫在控制器接口上工作正常', () async {
    final env = await openSession();
    final ctrl = env.controller;

    for (var i = 0; i < 900; i++) {
      env.transport.input.add(
        TransportInput(Uint8List.fromList([i & 0xFF, (i >> 8) & 0xFF])),
      );
    }
    await eventually(
      () =>
          env.session.latestSequence != null &&
          env.session.latestSequence! >= 900 &&
          env.session.history.publishedSequence >= 900,
    );

    ctrl.enterLiveFollow();
    ctrl.enterBrowseMode();
    for (final drag in [true, false]) {
      expect(
        ctrl.tailAction(extentAfter: 0, towardsLatest: true, dragEnded: drag),
        drag ? DebugTailAction.none : DebugTailAction.follow,
      );
    }

    // 通过磁盘检索定位到较早序号（超出内存最新缓冲，真实命中磁盘页）
    ctrl.requestSeek(400);
    HistorySeekLanding? landed;
    await ctrl.runSeekLoop(
      tryJumpInMemory: (_, _) => false,
      onSeekPageLoaded: (landing) => landed = landing,
      onSeekStepFinished: (_, _) {},
      onSeekError: (error, _) => fail('unexpected seek error: $error'),
    );
    expect(landed, isNotNull);
    expect(landed!.fromDisk, isTrue);
    expect(landed!.sequence, 400);
    expect(ctrl.containsSequence(400), isTrue);

    // 发起读页后立即反向。旧请求不能重排窗口或消耗新方向的锚点。
    final originalFirst = ctrl.windowRecords.first.sequence;
    var older = true;
    final pending = ctrl.loadAdjacentPage(
      older: true,
      visibleAnchorSequence: () => fail('已反向，不应再采集旧方向的锚点'),
      stillBrowsing: () => older,
    );
    older = false;
    expect(await pending, isNull);
    expect(ctrl.windowRecords.first.sequence, originalFirst);

    // 向更旧方向补页并最终触达历史起点
    final olderOutcome = await ctrl.loadAdjacentPage(
      older: true,
      visibleAnchorSequence: () => ctrl.windowRecords.first.sequence,
      stillBrowsing: () => true,
    );
    expect(olderOutcome, isNotNull);
    expect(olderOutcome!.advanced, isTrue);

    HistoryAdjacentOutcome? atStart;
    for (var step = 0; step < 5; step++) {
      final next = await ctrl.loadAdjacentPage(
        older: true,
        visibleAnchorSequence: () => ctrl.windowRecords.first.sequence,
        stillBrowsing: () => true,
      );
      if (next?.atOldest == true) {
        atStart = next;
        break;
      }
    }
    expect(atStart?.atOldest, isTrue);

    // 恢复锚点且代际重置后旧恢复不会覆盖窗口
    final restored = await ctrl.restoreHistoryAnchor(150);
    expect(restored?.anchorFound, isTrue);
    expect(ctrl.containsSequence(150), isTrue);
  });

  test('绑定协议库后解析协议选择与目录更新自动通知控制器监听方', () async {
    final library = ProtocolLibrary();
    await library.initialize(
      file: File('${root.path}/protocols/library-v7.json'),
      scriptsDirectory: Directory('${root.path}/scripts'),
    );
    addTearDown(library.dispose);

    final draft = library.createProtocol('DemoFrame');
    draft.addField(
      ProtocolField(name: '头', size: 1, role: FieldRole.header, fixed: [0xAA]),
    );
    draft.addField(
      ProtocolField(
        name: '尾',
        size: 1,
        role: FieldRole.tail,
        fromEnd: true,
        fixed: [0x55],
      ),
    );
    await library.saveProtocol(draft.id);
    final saved = library.savedProtocol(draft.id)!;

    final env = await openSession(protocolLibrary: library);
    final ctrl = env.controller;
    var notifications = 0;
    ctrl.addListener(() => notifications++);

    ctrl.selectFrameProtocol(saved);
    expect(ctrl.activeFrameProtocol?.id, saved.id);
    expect(notifications, greaterThanOrEqualTo(1));

    final beforeDelete = notifications;
    await library.deleteProtocol(saved.id);
    expect(ctrl.activeFrameProtocol, isNull);
    expect(notifications, greaterThan(beforeDelete));
  });

  test('视口状态机统一处理实时/浏览/跳转/恢复与会话事件裁决', () async {
    final env = await openSession();
    final ctrl = env.controller;

    expect(ctrl.viewportMode, DebugViewportMode.liveTail);

    // 暂停态下发起按序号跳转自动恢复并进入 seeking 状态
    ctrl.pause();
    expect(ctrl.onSessionEvent(isLoading: false), DebugSessionEventAction.none);
    expect(ctrl.beginSeekToSequence(5), isTrue);
    expect(ctrl.paused, isFalse);
    expect(ctrl.viewportMode, DebugViewportMode.seeking);

    // 比例跳转：重复目标去重，fraction >= 1 指示返回末尾
    final dup = ctrl.beginSeekToFraction(0.5, first: 0, last: 10);
    expect(dup, DebugSeekAction.none);
    final tail = ctrl.beginSeekToFraction(1.0, first: 0, last: 10);
    expect(tail, DebugSeekAction.follow);

    env.session.display.follow = false;
    final browse = ctrl.beginSeekToFraction(1, first: 0, last: 10);
    expect(browse, DebugSeekAction.seek);
    expect(ctrl.seekTarget, 10);
    expect(ctrl.following, isFalse);

    ctrl.returnToLatest();
    expect(ctrl.viewportMode, DebugViewportMode.liveTail);

    // 存在历史锚点时 prepareOpenView 切换到 restoring 状态
    env.session.historyAnchor = (sequence: 1, byteOffset: 0, offset: 0);
    final plan = ctrl.prepareOpenView();
    expect(plan.shouldRestore, isTrue);
    expect(ctrl.viewportMode, DebugViewportMode.restoring);
  });

  test('DebugLiveFramePacer 在非密集态直刷、密集态按每帧单视图错峰刷新', () {
    final frames = <void Function()>[];
    final postFrames = <void Function()>[];
    final pacer = DebugLiveFramePacer(
      scheduleFrame: frames.add,
      schedulePostFrame: postFrames.add,
    );

    final log = <String>[];
    final v1 = Object();
    final v2 = Object();
    pacer.register(
      v1,
      isActiveSplitFollower: () => true,
      onFlush: () => log.add('v1'),
    );
    pacer.register(
      v2,
      isActiveSplitFollower: () => true,
      onFlush: () => log.add('v2'),
    );

    expect(pacer.hasOtherActiveSplitFollower(v1), isTrue);

    // 非密集刷新立即执行
    pacer.requestRefresh(v1, dense: false);
    expect(log, ['v1']);
    expect(frames, isEmpty);

    // 密集刷新入队，每帧仅刷一个视图
    pacer.requestRefresh(v1, dense: true);
    pacer.requestRefresh(v2, dense: true);
    expect(frames, hasLength(1));

    frames.removeAt(0)();
    expect(log, ['v1', 'v1']);
    expect(postFrames, hasLength(1));

    postFrames.removeAt(0)();
    expect(frames, hasLength(1));
    frames.removeAt(0)();
    expect(log, ['v1', 'v1', 'v2']);
    expect(postFrames, isEmpty);

    // 取消挂起刷新返回 true
    pacer.requestRefresh(v2, dense: true);
    expect(pacer.cancelPending(v2), isTrue);
    expect(pacer.cancelPending(v2), isFalse);
  });
}
