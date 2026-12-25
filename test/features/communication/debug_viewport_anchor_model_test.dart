import 'dart:convert';

import 'package:clovecom/features/communication/application/communication_session_rows.dart';
import 'package:clovecom/features/communication/application/debug_viewport_anchor_model.dart';
import 'package:clovecom/features/communication/application/session_history.dart';
import 'package:clovecom_core/shared/transport/recording.dart';
import 'package:flutter_test/flutter_test.dart';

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
  const model = DebugViewportAnchorModel();

  group('DebugViewportAnchorModel', () {
    test('detects overflow for few multi-line RTT packets exceeding viewport', () {
      final rows = SessionDisplayRows();
      final block = List.generate(12, (i) => 'line $i').join('\n');
      rows.replace(
        [for (var i = 1; i <= 10; i++) _record(i, '$block\n')],
        hideReceive: false,
      );

      // 10 包 × 单行高 (~20px) = 200px < 500px，但实际 120 行 > 2000px，必须判为溢出
      expect(
        model.estimateOverflow(
          rows: rows,
          fontSize: 13,
          hex: false,
          viewportHeight: 500,
        ),
        isTrue,
      );
    });

    test('returns false when few single-line packets fit inside viewport', () {
      final rows = SessionDisplayRows();
      rows.replace(
        [for (var i = 1; i <= 5; i++) _record(i, 'short line $i')],
        hideReceive: false,
      );

      expect(
        model.estimateOverflow(
          rows: rows,
          fontSize: 13,
          hex: false,
          viewportHeight: 500,
        ),
        isFalse,
      );
    });

    test('evaluates tail layout promote and demote transitions deterministically', () {
      expect(
        model.evaluateTailTransition(
          tailLayout: false,
          following: true,
          hasSelection: false,
          minScrollExtent: 0,
          maxScrollExtent: 120,
        ),
        TailLayoutAction.promote,
      );
      expect(
        model.evaluateTailTransition(
          tailLayout: true,
          following: true,
          hasSelection: false,
          minScrollExtent: 0,
          maxScrollExtent: 0,
        ),
        TailLayoutAction.demote,
      );
      expect(
        model.evaluateTailTransition(
          tailLayout: false,
          following: true,
          hasSelection: true,
          minScrollExtent: 0,
          maxScrollExtent: 120,
        ),
        TailLayoutAction.none,
      );
    });
  });
}
