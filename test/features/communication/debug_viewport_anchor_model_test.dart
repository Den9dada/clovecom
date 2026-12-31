import 'dart:convert';
import 'dart:io';

import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/application/debug_session_controller.dart';
import 'package:clovecom/features/communication/application/session_history.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom_core/shared/transport/recording.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/communication_transports.dart'
    show add, RecordingTransport;

SessionRecord _record(int seq, String text) => SessionRecord(
  RawPacket(
    connectionId: 'rtt-1',
    receivedAt: DateTime(2026, 12, 25),
    epoch: 1,
    sequence: seq,
    bytes: utf8.encode(text),
  ),
  sequence: seq,
);

void main() {
  group('DebugSessionController viewport tail-layout invariants', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('debug_viewport_test_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    Future<DebugSessionController> openController() async {
      final transport = RecordingTransport()..finish();
      final runtime = CommunicationRuntime(
        transportFactory: (_) async => transport,
      );
      final sessions = CommunicationSessions(
        runtime: runtime,
        defaults: DisplayConfig.new,
        historyRoot: () async => tempDir,
      );
      addTearDown(() async {
        await runtime.dispose();
        sessions.dispose();
      });
      await sessions.ready;
      add(runtime, 'rtt-1');
      await sessions.connect('rtt-1', sessions.layout.groups.first);
      return DebugSessionController.of(sessions['rtt-1']!);
    }

    test('detects overflow for few multi-line RTT packets exceeding viewport', () async {
      final controller = await openController();
      final block = List.generate(12, (i) => 'line $i').join('\n');
      controller.syncProjection(
        hexAsciiStride: 16,
        liveTail: true,
        sourceRecords: [for (var i = 1; i <= 10; i++) _record(i, '$block\n')],
      );

      // 10 包 × 单行高 (~20px) = 200px < 500px，但实际 120 行 > 2000px，必须判为溢出
      expect(
        controller.estimateViewportOverflow(
          fontSize: 13,
          hex: false,
          viewportHeight: 500,
        ),
        isTrue,
      );
    });

    test('returns false when few single-line packets fit inside viewport', () async {
      final controller = await openController();
      controller.syncProjection(
        hexAsciiStride: 16,
        liveTail: true,
        sourceRecords: [for (var i = 1; i <= 5; i++) _record(i, 'short line $i')],
      );

      expect(
        controller.estimateViewportOverflow(
          fontSize: 13,
          hex: false,
          viewportHeight: 500,
        ),
        isFalse,
      );
    });

    test('evaluates tail layout promote/demote and resets on drag/seek', () async {
      final controller = await openController();
      expect(controller.following, isTrue);
      expect(controller.tailLayout, isFalse);

      expect(
        controller.evaluateTailTransition(
          minScrollExtent: 0,
          maxScrollExtent: 120,
        ),
        TailLayoutAction.promote,
      );

      controller.setTailLayout(true);
      expect(
        controller.evaluateTailTransition(
          minScrollExtent: 0,
          maxScrollExtent: 0,
        ),
        TailLayoutAction.demote,
      );

      // 开始拖拽或跨页寻址必须原子清除 tailLayout 并退出跟底
      controller.beginHistoryDrag();
      expect(controller.following, isFalse);
      expect(controller.tailLayout, isFalse);
      expect(
        controller.evaluateTailTransition(
          minScrollExtent: 0,
          maxScrollExtent: 120,
        ),
        TailLayoutAction.none,
      );
    });
  });
}
