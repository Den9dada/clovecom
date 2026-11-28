import 'dart:typed_data';

import '../src/application/communication_sessions.dart';
import '../src/application/session_history.dart';
import '../src/io/recording.dart';

/// 非破坏性视图层分包器：仅对当前窗口记录做显示投影，绝不修改底层 `RawPacket` 原始事实。
List<SessionRecord> projectSessionRecords(
  List<SessionRecord> records, {
  required SessionFramingMode mode,
  int frameGapMs = 20,
  int maxFrameBytes = 4096,
}) {
  if (mode == SessionFramingMode.raw || records.length <= 1) {
    return records;
  }
  switch (mode) {
    case SessionFramingMode.raw:
      return records;
    case SessionFramingMode.timeout:
      return _projectByTimeout(records, frameGapMs, maxFrameBytes);
    case SessionFramingMode.newline:
      return _projectByNewline(records, maxFrameBytes);
  }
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
        firstPkt.datagram) {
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
          nextPkt.datagram ||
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
    if (rec.sent || rec.notice != null || pkt == null || pkt.datagram) {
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
