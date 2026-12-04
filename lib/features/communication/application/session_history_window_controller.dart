import 'dart:math' as math;

import 'communication_history_window.dart';
import 'session_history.dart';

typedef HistoryAnchorPage = ({
  List<SessionRecord> records,
  bool anchorFound,
  bool expired,
});

typedef HistorySeekPage = ({
  List<SessionRecord> records,
  int sequence,
  bool fromDisk,
});

typedef HistoryWindowPage = ({
  List<SessionRecord> records,
  bool expired,
  bool skippedReceive,
  bool atOldest,
});

/// 管理调试视图保留的记录以及跨页读取的有效期。
class SessionHistoryWindowController {
  static const _pageSize = 160;
  static const _seekPageBytes = 64 * 1024;

  final _window = SessionHistoryWindow();
  late SessionHistory _history;
  late List<SessionRecord> Function() _latest;
  late ({int? first, int? last}) Function() _liveRange;
  int _historyGeneration = 0;
  int _revision = 0;
  int? _oldestRead;
  int? _waitingCursor;
  bool _skippedReceive = false;
  bool _preloading = false;

  int get revision => _revision;
  List<SessionRecord> get records => _window.records;
  bool get skippedReceive => _skippedReceive;
  bool get historyChanged => _historyGeneration != _history.generation;

  bool isCurrent(int revision) => _revision == revision && !historyChanged;

  void reset(
    SessionHistory history, {
    required List<SessionRecord> Function() latest,
    required ({int? first, int? last}) Function() liveRange,
  }) {
    _history = history;
    _historyGeneration = history.generation;
    _latest = latest;
    _liveRange = liveRange;
    invalidateReads();
    replace(latest());
  }

  void invalidateReads() {
    _revision++;
    _oldestRead = null;
    _waitingCursor = null;
  }

  void replace(List<SessionRecord> records) {
    _window.replace(records);
    _skippedReceive = false;
  }

  bool containsSequence(int sequence) => _window.containsSequence(sequence);

  ({int first, int last})? get range {
    final diskFirst = _history.oldestPublishedSequence;
    final live = _liveRange();
    final first = diskFirst == null
        ? live.first
        : math.min(diskFirst, live.first ?? diskFirst);
    if (first == null) return null;
    return (
      first: first,
      last: math.max(_history.publishedSequence, live.last ?? first),
    );
  }

  int? pageCursor({required bool older}) {
    final cursor = older
        ? records.firstOrNull?.sequence
        : records.lastOrNull?.sequence;
    if (cursor == (older ? _oldestRead : _liveRange().last)) return null;
    return cursor;
  }

  bool consumePublicationAdvance() {
    final waiting = _waitingCursor;
    if (waiting == null ||
        (_history.publishedSequence == waiting && _history.hasPending)) {
      return false;
    }
    _waitingCursor = null;
    return true;
  }

  Future<HistoryAnchorPage?> restore(int sequence) async {
    final revision = _revision;
    final live = _latest();
    final retained = live.any((record) => record.sequence == sequence);
    final page = await _history.readPage(after: sequence - 1);
    if (!isCurrent(revision)) return null;
    final onDisk = page.records.any((record) => record.sequence == sequence);
    return (
      records: page.records.isEmpty || (retained && !onDisk)
          ? live
          : page.records,
      anchorFound: retained || onDisk,
      expired: page.oldest != null && sequence < page.oldest!,
    );
  }

  Future<HistorySeekPage?> seek(int target, {required bool hideReceive}) async {
    final revision = _revision;
    final history = _history;
    var cursor = target - 1;
    while (isCurrent(revision)) {
      final live = _latest();
      var searchDisk = false;
      if (hideReceive) {
        final written = history.firstSentOrNoticeAtOrAfter(cursor + 1);
        final recent = live
            .where(
              (record) => record.sequence > cursor && _isSentOrNotice(record),
            )
            .firstOrNull
            ?.sequence;
        final candidate = written == null
            ? recent
            : math.min(written, recent ?? written);
        if (candidate == null) return null;
        cursor = candidate - 1;
        searchDisk = candidate == written && candidate != recent;
      }
      var fromDisk = false;
      var source = live;
      if (searchDisk || live.isEmpty || cursor < live.first.sequence - 1) {
        final page = await history.readPage(
          after: cursor,
          limit: _pageSize,
          byteLimit: _seekPageBytes,
        );
        if (!isCurrent(revision)) return null;
        fromDisk = page.records.isNotEmpty;
        if (fromDisk) source = page.records;
      }
      for (final record in source) {
        if (record.sequence > cursor &&
            (!hideReceive || _isSentOrNotice(record))) {
          return (
            records: source,
            sequence: record.sequence,
            fromDisk: fromDisk,
          );
        }
      }
      final end = source.lastOrNull?.sequence;
      if (end == null || end <= cursor) return null;
      cursor = end;
    }
    return null;
  }

  Future<HistoryWindowPage?> readAdjacent({
    required int cursor,
    required bool older,
    required bool hideReceive,
    required bool Function() stillBrowsing,
  }) async {
    final revision = _revision;
    final history = _history;
    final page = await history.readPage(
      before: older ? cursor : null,
      after: older ? null : cursor,
      limit: _pageSize,
      skipReceiveEdge: hideReceive,
    );
    if (!isCurrent(revision) || !stillBrowsing()) return null;
    var source = page.records;
    if (source.isEmpty) {
      final live = older ? const <SessionRecord>[] : _latest();
      final connectsToLive =
          live.isNotEmpty && live.first.sequence <= cursor + 1;
      final published = history.publishedSequence;
      if (history.hasPending &&
          !connectsToLive &&
          (!older || cursor - 1 > published)) {
        _waitingCursor = published;
        return null;
      }
      if (older) {
        _oldestRead = cursor;
        return (
          records: const <SessionRecord>[],
          expired: false,
          skippedReceive: false,
          atOldest: true,
        );
      }
      final recent = live.where((record) => record.sequence > cursor);
      source =
          (hideReceive
                  ? recent.skipWhile((record) => !_isSentOrNotice(record))
                  : recent)
              .take(_pageSize)
              .toList();
      if (source.isEmpty) return null;
    }
    return (
      records: source,
      expired: !older && page.oldest != null && cursor + 1 < page.oldest!,
      skippedReceive:
          hideReceive &&
          (older
              ? source.last.sequence + 1 < cursor
              : source.first.sequence > cursor + 1),
      atOldest: false,
    );
  }

  void extend(
    HistoryWindowPage page, {
    required bool older,
    required int? anchorSequence,
  }) {
    _skippedReceive |= page.skippedReceive;
    _window.extend(page.records, older: older, anchorSequence: anchorSequence);
  }

  Future<void> preloadOldest({required bool hideReceive}) async {
    final oldest = _history.oldestPublishedSequence;
    final windowStart = records.firstOrNull?.sequence;
    if (_preloading ||
        oldest == null ||
        windowStart == null ||
        oldest >= windowStart) {
      return;
    }
    _preloading = true;
    try {
      await _history.readPage(
        after: oldest - 1,
        limit: _pageSize,
        byteLimit: _seekPageBytes,
        skipReceiveEdge: hideReceive,
      );
    } catch (_) {
      // 实际定位会重读，并负责向用户提示错误。
    } finally {
      _preloading = false;
    }
  }

  bool _isSentOrNotice(SessionRecord record) =>
      record.sent || record.packet == null;
}
