import 'dart:isolate';
import 'dart:typed_data';

import 'windows_text_encoding.dart';
import 'communication_sessions.dart';
import 'session_history.dart';
import 'session_send_codec.dart';

/// 调试模式搜索匹配类型。
enum SessionSearchKind {
  text('文本'),
  hex('HEX'),
  regex('正则');

  const SessionSearchKind(this.label);
  final String label;
}

/// 调试模式搜索方向筛选。
enum SessionSearchDirection {
  all('全部'),
  rxOnly('仅RX'),
  txOnly('仅TX');

  const SessionSearchDirection(this.label);
  final String label;
}

/// 单条历史搜索命中结果。
class SessionSearchHit {
  const SessionSearchHit({
    required this.sequence,
    required this.sent,
    required this.byteOffset,
  });

  final int sequence;
  final bool sent;
  final int byteOffset;
}

/// 跨磁盘历史与内存热区的异步搜索。
///
/// 磁盘历史按页流式读取并交给后台 `Isolate.run` 匹配，避免阻塞 UI 线程。
Future<List<SessionSearchHit>> searchSessionHistory(
  OpenCommunicationSession session, {
  required String query,
  required SessionSearchKind kind,
  SessionSearchDirection direction = SessionSearchDirection.all,
  SessionTextEncoding encoding = SessionTextEncoding.utf8,
  bool caseSensitive = false,
  int maxHits = 2000,
  bool Function()? isCancelled,
}) async {
  if (query.isEmpty) return const [];
  List<int>? hexNeedle;
  if (kind == SessionSearchKind.hex) {
    hexNeedle = tryParseHexBytes(normalizeHexInput(query));
    if (hexNeedle == null || hexNeedle.isEmpty) return const [];
  } else if (kind == SessionSearchKind.regex) {
    // 提前校验正则合法性
    try {
      RegExp(query, caseSensitive: caseSensitive);
    } on FormatException {
      return const [];
    }
  }

  final hits = <SessionSearchHit>[];
  final seenSeq = <int>{};

  Future<void> scanBatch(List<SessionRecord> records) async {
    if (records.isEmpty || (isCancelled?.call() ?? false)) return;
    // 打包为轻量可跨 Isolate 传输的记录列表
    final packed = <(int, bool, Uint8List)>[];
    for (final r in records) {
      if (r.packet == null || r.notice != null) continue;
      if (direction == SessionSearchDirection.rxOnly && r.sent) continue;
      if (direction == SessionSearchDirection.txOnly && !r.sent) continue;
      if (!seenSeq.add(r.sequence)) continue;
      final b = r.packet!.bytes;
      packed.add((
        r.sequence,
        r.sent,
        b is Uint8List ? b : Uint8List.fromList(b),
      ));
    }
    if (packed.isEmpty) return;

    final remaining = maxHits - hits.length;
    if (remaining <= 0) return;

    final batchHits = await Isolate.run(
      () => _matchBatchInIsolate(
        packed: packed,
        query: query,
        kindIndex: kind.index,
        encodingIndex: encoding.index,
        caseSensitive: caseSensitive,
        hexNeedle: hexNeedle,
        maxHits: remaining,
      ),
    );
    if (isCancelled?.call() ?? false) return;
    hits.addAll(batchHits);
  }

  // 1. 若存在磁盘历史，分页流式扫描
  if (session.history.hasHistory) {
    const pageSize = 256;
    var nextFrom = 0;
    while (hits.length < maxHits) {
      if (isCancelled?.call() ?? false) return const [];
      final page = await session.history.read(from: nextFrom, limit: pageSize);
      if (page == null || page.records.isEmpty) break;
      await scanBatch(page.records);
      if (page.after <= 0) break;
      nextFrom = page.before + page.records.length;
    }
  }

  // 2. 补充扫描尚未落盘的内存热区
  if (hits.length < maxHits && !(isCancelled?.call() ?? false)) {
    await scanBatch(session.latest);
  }

  return hits;
}

/// 在磁盘历史与内存热区中查找与目标时间戳最接近的记录序号。
///
/// 会话记录按时间单调写入；优先返回与 `target` 绝对毫秒差最小的一条记录，
/// 供协议日志双击时间戳时将调试数据区定位到同一时刻。
Future<int?> findSessionSequenceAtTimestamp(
  OpenCommunicationSession session,
  DateTime target, {
  bool hideReceive = false,
}) async {
  final targetMs = target.millisecondsSinceEpoch;
  int? bestSeq;
  var bestDiff = 1 << 62;
  final seenSeq = <int>{};

  void inspect(List<SessionRecord> records) {
    for (final record in records) {
      final packet = record.packet;
      if (packet == null || record.notice != null) continue;
      if (hideReceive && !record.sent) continue;
      if (!seenSeq.add(record.sequence)) continue;
      final diff = (packet.receivedAt.millisecondsSinceEpoch - targetMs).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        bestSeq = record.sequence;
      }
    }
  }

  if (session.history.hasHistory) {
    const pageSize = 256;
    var nextFrom = 0;
    while (true) {
      final page = await session.history.read(from: nextFrom, limit: pageSize);
      if (page == null || page.records.isEmpty) break;
      inspect(page.records);
      if (page.after <= 0) break;
      nextFrom = page.before + page.records.length;
    }
  }
  inspect(session.latest);
  return bestSeq;
}

List<SessionSearchHit> _matchBatchInIsolate({
  required List<(int, bool, Uint8List)> packed,
  required String query,
  required int kindIndex,
  required int encodingIndex,
  required bool caseSensitive,
  required List<int>? hexNeedle,
  required int maxHits,
}) {
  final kind = SessionSearchKind.values[kindIndex];
  final encoding = SessionTextEncoding.values[encodingIndex];
  final needleLower = caseSensitive ? query : query.toLowerCase();
  final regex = kind == SessionSearchKind.regex
      ? RegExp(query, caseSensitive: caseSensitive)
      : null;

  final results = <SessionSearchHit>[];
  for (final (seq, sent, bytes) in packed) {
    if (results.length >= maxHits) break;
    if (kind == SessionSearchKind.hex) {
      final idx = _indexOfBytes(bytes, hexNeedle!);
      if (idx >= 0) {
        results.add(SessionSearchHit(sequence: seq, sent: sent, byteOffset: idx));
      }
      continue;
    }

    final decoded = decodeSessionBytes(bytes, encoding: encoding);
    if (kind == SessionSearchKind.text) {
      final hay = caseSensitive ? decoded : decoded.toLowerCase();
      final idx = hay.indexOf(needleLower);
      if (idx >= 0) {
        results.add(SessionSearchHit(sequence: seq, sent: sent, byteOffset: idx));
      }
    } else if (regex != null) {
      final match = regex.firstMatch(decoded);
      if (match != null) {
        results.add(
          SessionSearchHit(sequence: seq, sent: sent, byteOffset: match.start),
        );
      }
    }
  }
  return results;
}

int _indexOfBytes(Uint8List haystack, List<int> needle) {
  final nLen = needle.length;
  final limit = haystack.length - nLen;
  if (nLen == 0 || limit < 0) return -1;
  final first = needle[0];
  for (var i = 0; i <= limit; i++) {
    if (haystack[i] != first) continue;
    var ok = true;
    for (var j = 1; j < nLen; j++) {
      if (haystack[i + j] != needle[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return i;
  }
  return -1;
}
