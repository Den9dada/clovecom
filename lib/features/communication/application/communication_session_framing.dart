import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'communication_sessions.dart';
import 'session_history.dart';
import '../../protocol_editor/protocol_editor.dart';
import 'package:clovecom_core/shared/transport/recording.dart';

/// 非破坏性视图层分包器：仅对当前窗口记录做显示投影，绝不修改底层 `RawPacket` 原始事实。
List<SessionRecord> projectSessionRecords(
  List<SessionRecord> records, {
  required SessionFramingMode mode,
  ProtocolDefinition? frameProtocol,
  int frameGapMs = 20,
  int maxFrameBytes = 4096,
}) {
  if (mode == SessionFramingMode.raw) {
    return records;
  }
  if (mode != SessionFramingMode.protocol && records.length <= 1) {
    return records;
  }
  switch (mode) {
    case SessionFramingMode.raw:
      return records;
    case SessionFramingMode.timeout:
      return _projectByTimeout(records, frameGapMs, maxFrameBytes);
    case SessionFramingMode.newline:
      return _projectByNewline(records, maxFrameBytes);
    case SessionFramingMode.protocol:
      if (frameProtocol == null) return records;
      return _projectByProtocol(records, frameProtocol);
  }
}

List<SessionRecord> _projectByProtocol(
  List<SessionRecord> records,
  ProtocolDefinition protocol,
) {
  final result = <SessionRecord>[];
  final streamDecoders = <String, FrameDecoder>{};
  FrameDecoder? datagramDecoder;

  for (final rec in records) {
    final pkt = rec.packet;
    if (pkt?.sourceUnconfirmed == true) {
      streamDecoders.clear();
      result.add(rec);
      continue;
    }
    if (rec.sent || rec.notice != null || pkt == null) {
      result.add(rec);
      continue;
    }
    if (pkt.datagram) {
      final decoder = (datagramDecoder ??= FrameDecoder(protocol))..reset();
      final batch = decoder.add(pkt.bytes, endOfDatagram: true);
      if (batch.frames.isEmpty) {
        result.add(rec);
      } else {
        for (final frame in batch.frames) {
          result.add(_recordFromParsedFrame(rec, pkt, frame));
        }
      }
      continue;
    }
    final key = '${pkt.connectionId}|${pkt.peer ?? ''}';
    final decoder = streamDecoders.putIfAbsent(
      key,
      () => FrameDecoder(protocol),
    );
    final batch = decoder.add(pkt.bytes);
    for (final frame in batch.frames) {
      result.add(_recordFromParsedFrame(rec, pkt, frame));
    }
  }
  return result;
}

/// 增量协议投影结果，供 `SessionDisplayRows` 增量更新行索引并保留已有行缓存。
class ProtocolProjectionStep {
  const ProtocolProjectionStep({
    required this.visible,
    required this.expired,
    required this.firstUnindexed,
    required this.incremental,
  });

  final List<SessionRecord> visible;
  final int expired;
  final int firstUnindexed;
  final bool incremental;
}

/// 绑定单条通信会话的增量流式协议投影模块：
/// - 实时尾部（liveTail）复用长寿命 `FrameDecoder`，每包仅增量解码新增字节，保留跨包未完帧；
/// - 窗口头部淘汰时仅裁剪已滚出的投影记录，不重置流式解码器，消除帧同步漂移；
/// - 历史分页回看走无状态 `projectSessionRecords`，不污染实时解码器状态。
class IncrementalProtocolProjector {
  ProtocolDefinition? _protocol;
  final Map<String, FrameDecoder> _streamDecoders = {};
  FrameDecoder? _datagramDecoder;
  final ListQueue<SessionRecord> _projected = ListQueue<SessionRecord>();
  int _fullRebuildCount = 0;
  int _incrementalFeedCount = 0;

  int get fullRebuildCount => _fullRebuildCount;
  int get incrementalFeedCount => _incrementalFeedCount;

  void reset() {
    _protocol = null;
    _streamDecoders.clear();
    _datagramDecoder = null;
    _projected.clear();
  }

  ProtocolProjectionStep project(
    List<SessionRecord> records, {
    required ProtocolDefinition protocol,
    required int firstUnindexedSource,
    required bool canIncremental,
  }) {
    final sameProtocol = identical(_protocol, protocol);
    if (!canIncremental || !sameProtocol || records.isEmpty) {
      _protocol = protocol;
      _streamDecoders.clear();
      _datagramDecoder = null;
      _projected.clear();
      _fullRebuildCount++;
      for (final rec in records) {
        _feed(rec, protocol);
      }
      return ProtocolProjectionStep(
        visible: List<SessionRecord>.of(_projected, growable: false),
        expired: 0,
        firstUnindexed: 0,
        incremental: false,
      );
    }

    final firstSourceSeq = records.first.sequence;
    var expired = 0;
    while (_projected.isNotEmpty &&
        _projected.first.sequence < firstSourceSeq) {
      _projected.removeFirst();
      expired++;
    }
    final keptCount = _projected.length;
    for (var i = firstUnindexedSource; i < records.length; i++) {
      _feed(records[i], protocol);
      _incrementalFeedCount++;
    }
    final reuseIndex = keptCount > 0;
    return ProtocolProjectionStep(
      visible: List<SessionRecord>.of(_projected, growable: false),
      expired: reuseIndex ? expired : 0,
      firstUnindexed: reuseIndex ? keptCount : 0,
      incremental: reuseIndex,
    );
  }

  void _feed(SessionRecord rec, ProtocolDefinition protocol) {
    final pkt = rec.packet;
    if (pkt?.sourceUnconfirmed == true) {
      _streamDecoders.clear();
      _projected.addLast(rec);
      return;
    }
    if (rec.sent || rec.notice != null || pkt == null) {
      _projected.addLast(rec);
      return;
    }
    if (pkt.datagram) {
      final decoder = (_datagramDecoder ??= FrameDecoder(protocol))..reset();
      final batch = decoder.add(pkt.bytes, endOfDatagram: true);
      if (batch.frames.isEmpty) {
        _projected.addLast(rec);
      } else {
        for (final frame in batch.frames) {
          _projected.addLast(_recordFromParsedFrame(rec, pkt, frame));
        }
      }
      return;
    }
    final key = '${pkt.connectionId}|${pkt.peer ?? ''}';
    final decoder = _streamDecoders.putIfAbsent(
      key,
      () => FrameDecoder(protocol),
    );
    final batch = decoder.add(pkt.bytes);
    for (final frame in batch.frames) {
      _projected.addLast(_recordFromParsedFrame(rec, pkt, frame));
    }
  }
}

/// 绑定单条通信会话的增量超时/换行分包投影模块：
/// - 将已封口记录保存在 `ListQueue` 中，严格维持历史 `SessionRecord` 对象身份不变；
/// - 实时尾部新包到达时仅处理新增片段，最多替换末尾 1 条未封口记录，恢复行缓存与 `Expando<Widget>` 命中率。
class IncrementalFramingProjector {
  SessionFramingMode? _mode;
  int _frameGapMs = 20;
  int _maxFrameBytes = 4096;

  final ListQueue<SessionRecord> _sealed = ListQueue<SessionRecord>();
  // 末尾未封口聚合态（timeout / newline 共用）。
  SessionRecord? _openFirst;
  SessionRecord? _openLast;
  int _openLastTimeMicros = 0;
  int _openSourceCount = 0;
  final List<List<int>> _openChunks = [];
  int _openBytesLen = 0;
  SessionRecord? _openRecord;

  int _fullRebuildCount = 0;
  int _incrementalFeedCount = 0;

  int get fullRebuildCount => _fullRebuildCount;
  int get incrementalFeedCount => _incrementalFeedCount;

  void reset() {
    _mode = null;
    _sealed.clear();
    _clearOpen();
  }

  void _clearOpen() {
    _openFirst = null;
    _openLast = null;
    _openLastTimeMicros = 0;
    _openSourceCount = 0;
    _openChunks.clear();
    _openBytesLen = 0;
    _openRecord = null;
  }

  ProtocolProjectionStep project(
    List<SessionRecord> records, {
    required SessionFramingMode mode,
    required int frameGapMs,
    required int firstUnindexedSource,
    required bool canIncremental,
    int maxFrameBytes = 4096,
  }) {
    final sameConfig =
        _mode == mode &&
        _frameGapMs == frameGapMs &&
        _maxFrameBytes == maxFrameBytes;
    if (!canIncremental || !sameConfig || records.isEmpty) {
      _mode = mode;
      _frameGapMs = frameGapMs;
      _maxFrameBytes = maxFrameBytes;
      _sealed.clear();
      _clearOpen();
      _fullRebuildCount++;
      for (final rec in records) {
        _feed(rec, mode, frameGapMs * 1000, maxFrameBytes);
      }
      final visible = _snapshotVisible();
      return ProtocolProjectionStep(
        visible: visible,
        expired: 0,
        firstUnindexed: 0,
        incremental: false,
      );
    }

    final firstSourceSeq = records.first.sequence;
    var expired = 0;
    while (_sealed.isNotEmpty && _sealed.first.sequence < firstSourceSeq) {
      _sealed.removeFirst();
      expired++;
    }
    if (_openLast != null && _openLast!.sequence < firstSourceSeq) {
      _clearOpen();
      expired++;
    }
    final keptSealedCount = _sealed.length;
    final gapMicros = frameGapMs * 1000;
    for (var i = firstUnindexedSource; i < records.length; i++) {
      _feed(records[i], mode, gapMicros, maxFrameBytes);
      _incrementalFeedCount++;
    }
    final visible = _snapshotVisible();
    final reuseIndex = keptSealedCount > 0;
    return ProtocolProjectionStep(
      visible: visible,
      expired: reuseIndex ? expired : 0,
      firstUnindexed: reuseIndex ? keptSealedCount : 0,
      incremental: reuseIndex,
    );
  }

  List<SessionRecord> _snapshotVisible() {
    if (_openFirst != null && _openRecord == null) {
      _openRecord = _materializeOpen();
    }
    final total = _sealed.length + (_openRecord == null ? 0 : 1);
    if (total == 0) return const [];
    final out = List<SessionRecord>.filled(
      total,
      _sealed.isNotEmpty ? _sealed.first : _openRecord!,
      growable: false,
    );
    var idx = 0;
    for (final rec in _sealed) {
      out[idx++] = rec;
    }
    if (_openRecord != null) {
      out[idx] = _openRecord!;
    }
    return out;
  }

  SessionRecord _materializeOpen() {
    final first = _openFirst!;
    final last = _openLast!;
    if (_mode == SessionFramingMode.timeout && _openSourceCount == 1) {
      return first;
    }
    final merged = Uint8List(_openBytesLen);
    var offset = 0;
    for (final chunk in _openChunks) {
      merged.setAll(offset, chunk);
      offset += chunk.length;
    }
    final firstPkt = first.packet!;
    final pkt = RawPacket.fromInput(
      TransportInput.takeOwned(merged),
      connectionId: firstPkt.connectionId,
      receivedAt: firstPkt.receivedAt,
      epoch: firstPkt.epoch,
      sequence: last.sequence,
      peer: firstPkt.peer,
    );
    return SessionRecord(
      pkt,
      sequence: last.sequence,
      textPrefix: first.textPrefix,
    );
  }

  void _sealOpen() {
    if (_openFirst == null) return;
    if (_openBytesLen > 0) {
      _sealed.addLast(_openRecord ?? _materializeOpen());
    }
    _clearOpen();
  }

  void _feed(
    SessionRecord rec,
    SessionFramingMode mode,
    int gapMicros,
    int maxFrameBytes,
  ) {
    final pkt = rec.packet;
    if (rec.sent || rec.notice != null || pkt == null || pkt.datagram || pkt.sourceUnconfirmed) {
      _sealOpen();
      _sealed.addLast(rec);
      return;
    }
    if (mode == SessionFramingMode.timeout) {
      _feedTimeout(rec, pkt, gapMicros, maxFrameBytes);
    } else {
      _feedNewline(rec, pkt, maxFrameBytes);
    }
  }

  void _feedTimeout(
    SessionRecord rec,
    RawPacket pkt,
    int gapMicros,
    int maxFrameBytes,
  ) {
    final recTime = pkt.receivedAt.microsecondsSinceEpoch;
    if (_openFirst != null) {
      final firstPkt = _openFirst!.packet!;
      final samePeer =
          pkt.peer == firstPkt.peer &&
          pkt.connectionId == firstPkt.connectionId;
      final withinGap = recTime - _openLastTimeMicros <= gapMicros;
      final withinBudget = _openBytesLen + pkt.bytes.length <= maxFrameBytes;
      if (!samePeer || !withinGap || !withinBudget) {
        _sealOpen();
      }
    }
    if (_openFirst == null) {
      _openFirst = rec;
      _openLast = rec;
      _openLastTimeMicros = recTime;
      _openSourceCount = 1;
      _openChunks.add(pkt.bytes);
      _openBytesLen = pkt.bytes.length;
      _openRecord = rec;
    } else {
      _openLast = rec;
      _openLastTimeMicros = recTime;
      _openSourceCount++;
      _openChunks.add(pkt.bytes);
      _openBytesLen += pkt.bytes.length;
      _openRecord = null;
    }
  }

  void _feedNewline(SessionRecord rec, RawPacket pkt, int maxFrameBytes) {
    if (_openFirst != null) {
      final firstPkt = _openFirst!.packet!;
      if (firstPkt.peer != pkt.peer ||
          firstPkt.connectionId != pkt.connectionId) {
        _sealOpen();
      }
    }
    final bytes = pkt.bytes;
    var sliceStart = 0;
    for (var idx = 0; idx < bytes.length; idx++) {
      final isLf = bytes[idx] == 0x0A;
      final atLimit = _openBytesLen + (idx - sliceStart + 1) >= maxFrameBytes;
      if (isLf || atLimit) {
        _openFirst ??= rec;
        _openLast = rec;
        final part = bytes is Uint8List
            ? Uint8List.sublistView(bytes, sliceStart, idx + 1)
            : bytes.sublist(sliceStart, idx + 1);
        _openChunks.add(part);
        _openBytesLen += part.length;
        _openRecord = null;
        _sealOpen();
        sliceStart = idx + 1;
      }
    }
    if (sliceStart < bytes.length) {
      _openFirst ??= rec;
      _openLast = rec;
      final part = sliceStart == 0
          ? bytes
          : (bytes is Uint8List
                ? Uint8List.sublistView(bytes, sliceStart)
                : bytes.sublist(sliceStart));
      _openChunks.add(part);
      _openBytesLen += part.length;
      _openRecord = null;
    }
  }
}

SessionRecord _recordFromParsedFrame(
  SessionRecord source,
  RawPacket pkt,
  ParsedFrame frame,
) {
  final fields = frame.values.entries
      .map((e) => '${e.key}=${e.value}')
      .join(', ');
  final label = frame.messageTypeName;
  final prefix = fields.isEmpty ? '[$label] ' : '[$label] $fields | ';
  final framePacket = RawPacket.fromInput(
    TransportInput.takeOwned(frame.bytes, datagram: pkt.datagram),
    connectionId: pkt.connectionId,
    receivedAt: pkt.receivedAt,
    epoch: pkt.epoch,
    sequence: source.sequence,
    peer: pkt.peer,
  );
  return SessionRecord(
    framePacket,
    sequence: source.sequence,
    textPrefix: [...source.textPrefix, ...utf8.encode(prefix)],
  );
}

List<SessionRecord> _projectByTimeout(
  List<SessionRecord> records,
  int frameGapMs,
  int maxFrameBytes,
) {
  final result = <SessionRecord>[];
  final gapMicros = frameGapMs * 1000;
  var i = 0;
  while (i < records.length) {
    final first = records[i];
    final firstPkt = first.packet;
    if (first.sent ||
        first.notice != null ||
        firstPkt == null ||
        firstPkt.datagram || firstPkt.sourceUnconfirmed) {
      result.add(first);
      i++;
      continue;
    }

    var j = i + 1;
    var totalBytes = firstPkt.bytes.length;
    var prevTime = firstPkt.receivedAt.microsecondsSinceEpoch;
    while (j < records.length) {
      final next = records[j];
      final nextPkt = next.packet;
      if (next.sent ||
          next.notice != null ||
          nextPkt == null ||
          nextPkt.datagram || nextPkt.sourceUnconfirmed ||
          nextPkt.peer != firstPkt.peer ||
          nextPkt.connectionId != firstPkt.connectionId) {
        break;
      }
      final nextTime = nextPkt.receivedAt.microsecondsSinceEpoch;
      if (nextTime - prevTime > gapMicros ||
          totalBytes + nextPkt.bytes.length > maxFrameBytes) {
        break;
      }
      totalBytes += nextPkt.bytes.length;
      prevTime = nextTime;
      j++;
    }

    if (j == i + 1) {
      result.add(first);
    } else {
      final merged = Uint8List(totalBytes);
      var offset = 0;
      for (var k = i; k < j; k++) {
        final b = records[k].packet!.bytes;
        merged.setAll(offset, b);
        offset += b.length;
      }
      final last = records[j - 1];
      final mergedPacket = RawPacket.fromInput(
        TransportInput.takeOwned(merged),
        connectionId: firstPkt.connectionId,
        receivedAt: firstPkt.receivedAt,
        epoch: firstPkt.epoch,
        sequence: last.sequence,
        peer: firstPkt.peer,
      );
      result.add(
        SessionRecord(
          mergedPacket,
          sequence: last.sequence,
          textPrefix: first.textPrefix,
        ),
      );
    }
    i = j;
  }
  return result;
}

List<SessionRecord> _projectByNewline(
  List<SessionRecord> records,
  int maxFrameBytes,
) {
  final result = <SessionRecord>[];
  final buffer = BytesBuilder(copy: false);
  SessionRecord? pendingFirst;
  SessionRecord? pendingLast;

  void flush() {
    if (pendingFirst == null || pendingLast == null) return;
    final bytes = buffer.takeBytes();
    if (bytes.isEmpty) {
      pendingFirst = null;
      pendingLast = null;
      return;
    }
    final firstPkt = pendingFirst!.packet!;
    final lastSeq = pendingLast!.sequence;
    final pkt = RawPacket.fromInput(
      TransportInput.takeOwned(bytes),
      connectionId: firstPkt.connectionId,
      receivedAt: firstPkt.receivedAt,
      epoch: firstPkt.epoch,
      sequence: lastSeq,
      peer: firstPkt.peer,
    );
    result.add(
      SessionRecord(
        pkt,
        sequence: lastSeq,
        textPrefix: pendingFirst!.textPrefix,
      ),
    );
    pendingFirst = null;
    pendingLast = null;
  }

  for (final rec in records) {
    final pkt = rec.packet;
    if (rec.sent || rec.notice != null || pkt == null || pkt.datagram || pkt.sourceUnconfirmed) {
      flush();
      result.add(rec);
      continue;
    }
    if (pendingFirst != null &&
        (pendingFirst!.packet!.peer != pkt.peer ||
            pendingFirst!.packet!.connectionId != pkt.connectionId)) {
      flush();
    }
    final bytes = pkt.bytes;
    var sliceStart = 0;
    for (var idx = 0; idx < bytes.length; idx++) {
      final isLf = bytes[idx] == 0x0A;
      final atLimit =
          buffer.length + (idx - sliceStart + 1) >= maxFrameBytes;
      if (isLf || atLimit) {
        pendingFirst ??= rec;
        pendingLast = rec;
        buffer.add(bytes.sublist(sliceStart, idx + 1));
        flush();
        sliceStart = idx + 1;
      }
    }
    if (sliceStart < bytes.length) {
      pendingFirst ??= rec;
      pendingLast = rec;
      buffer.add(bytes.sublist(sliceStart));
    }
  }
  flush();
  return result;
}
