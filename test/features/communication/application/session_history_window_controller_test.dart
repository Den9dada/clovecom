import 'dart:async';

import 'package:clovecom/features/communication/application/session_history.dart';
import 'package:clovecom/features/communication/application/session_history_window_controller.dart';
import 'package:flutter_test/flutter_test.dart';

class _PendingHistory extends SessionHistory {
  _PendingHistory() : super(() async => throw StateError('此测试不读取文件'), () {});

  final page = Completer<SessionHistoryCursorPage>();

  @override
  Future<SessionHistoryCursorPage> readPage({
    int? before,
    int? after,
    int limit = 160,
    int byteLimit = 512 * 1024,
    bool skipReceiveEdge = false,
  }) => page.future;
}

void main() {
  test('切换会话后，旧历史页不会覆盖新会话的实时记录', () async {
    final first = _PendingHistory();
    final next = _PendingHistory();
    final window = SessionHistoryWindowController();
    const earlier = SessionRecord(null, sequence: 3);
    const current = SessionRecord(null, sequence: 2);

    window.reset(
      first,
      latest: () => const [earlier],
      liveRange: () => (first: 3, last: 3),
    );
    final oldRestore = window.restore(3);
    window.reset(
      next,
      latest: () => const [current],
      liveRange: () => (first: 2, last: 2),
    );
    first.page.complete(const SessionHistoryCursorPage([earlier], 3));
    expect(await oldRestore, isNull);
    expect(window.records, [current]);
    expect(window.range, (first: 2, last: 2));
  });
}
