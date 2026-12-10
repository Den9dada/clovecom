import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom_core/features/communication/application/communication_transport.dart';
import 'package:clovecom/features/communication/application/debug_session_controller.dart';
import 'package:clovecom/features/communication/application/session_history_search.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/communication_transports.dart' show add, RecordingTransport;

void main() {
  test('DebugSessionController 附着于会话，支持暂停积压计算并在模式切换间复用同一实例', () async {
    final transport = RecordingTransport()..finish();
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport,
    );
    add(runtime, 'd1');
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    await sessions.ready;
    await sessions.connect('d1', sessions.layout.groups.first);
    final session = sessions['d1']!;
    addTearDown(() async {
      sessions.dispose();
      await runtime.dispose();
    });

    final c1 = DebugSessionController.of(session);
    final c2 = DebugSessionController.of(session);
    expect(identical(c1, c2), isTrue);

    transport.input.add(TransportInput(Uint8List.fromList(utf8.encode('p1'))));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(c1.paused, isFalse);
    c1.pause();
    expect(c1.paused, isTrue);
    expect(c1.pausedBacklog, 0);

    transport.input.add(TransportInput(Uint8List.fromList(utf8.encode('p2'))));
    transport.input.add(TransportInput(Uint8List.fromList(utf8.encode('p3'))));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(c1.pausedBacklog, 2);

    c1.resume();
    expect(c1.paused, isFalse);
    expect(c1.pausedBacklog, 0);
  });

  test('DebugSessionController 异步搜索支持世代取消、循环步进与关闭清空', () async {
    final transport = RecordingTransport()..finish();
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport,
    );
    add(runtime, 'd2');
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    await sessions.ready;
    await sessions.connect('d2', sessions.layout.groups.first);
    final session = sessions['d2']!;
    addTearDown(() async {
      sessions.dispose();
      await runtime.dispose();
    });

    final firstGate = Completer<void>();
    var callCount = 0;
    final controller = DebugSessionController.of(
      session,
      searchRunner: (
        session, {
        required String query,
        required SessionSearchKind kind,
        required SessionSearchDirection direction,
        required SessionTextEncoding encoding,
        bool Function()? isCancelled,
      }) async {
        callCount++;
        if (callCount == 1) {
          await firstGate.future;
          return const [
            SessionSearchHit(sequence: 999, byteOffset: 0, sent: false),
          ];
        }
        return const [
          SessionSearchHit(sequence: 10, byteOffset: 0, sent: false),
          SessionSearchHit(sequence: 20, byteOffset: 0, sent: true),
        ];
      },
    );

    expect(controller.toggleSearch(), isTrue);
    final staleFuture = controller.executeSearchNow('old');
    expect(controller.searching, isTrue);

    // 新一轮搜索应取消上一轮结果
    await controller.executeSearchNow('new');
    firstGate.complete();
    await staleFuture;

    expect(controller.searching, isFalse);
    expect(controller.searchHits.map((h) => h.sequence), [10, 20]);
    expect(controller.searchCounterText, '1/2');
    expect(controller.isActiveHitSequence(10), isTrue);

    controller.stepSearchHit(1);
    expect(controller.searchCounterText, '2/2');
    expect(controller.isActiveHitSequence(20), isTrue);

    controller.stepSearchHit(1);
    expect(controller.searchCounterText, '1/2');

    // 关闭查找清空状态
    expect(controller.toggleSearch(), isFalse);
    expect(controller.searchHits, isEmpty);
    expect(controller.searchCounterText, '0/0');

    // 异步跳转状态机合并重复目标并退出跟随态
    controller.enterLiveFollow();
    expect(controller.following, isTrue);
    controller.requestSeek(1);
    controller.requestSeek(5);
    expect(controller.following, isFalse);
    expect(controller.seekTarget, 5);
    expect(controller.isActiveSeekTarget(5), isTrue);

    final jumped = <int>[];
    await controller.runSeekLoop(
      tryJumpInMemory: (target, _) {
        jumped.add(target);
        return true;
      },
      onSeekPageLoaded: (_) {},
      onSeekStepFinished: (_, _) {},
      onSeekError: (_, _) {},
    );
    expect(jumped, [5]);
    expect(controller.isSeeking, isFalse);
    expect(controller.seekTarget, isNull);
  });
}
