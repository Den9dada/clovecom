import 'dart:io';

import '../platform/windows_text_encoding.dart';
import 'communication_sessions.dart';
import 'session_history.dart';

/// 会话日志导出格式。
enum SessionExportFormat {
  jsonl('JSONL 原始记录 (.jsonl)', 'jsonl'),
  text('可读文本日志 (.txt)', 'txt'),
  binaryAll('原始二进制 (.bin 全部)', 'bin'),
  binaryRxOnly('原始二进制 (.bin 仅RX)', 'bin');

  const SessionExportFormat(this.label, this.extension);
  final String label;
  final String extension;
}

/// 将通信会话的完整历史按指定格式导出到目标文件。
Future<int> exportSessionLog(
  OpenCommunicationSession session,
  File destination, {
  required SessionExportFormat format,
  bool hex = false,
  SessionTextEncoding encoding = SessionTextEncoding.utf8,
}) async {
  if (format == SessionExportFormat.jsonl) {
    await session.exportTo(destination);
    return await destination.length();
  }

  await session.history.flush();
  final sink = destination.openWrite();
  var writtenBytes = 0;
  final seenSeq = <int>{};

  void writeRecord(SessionRecord rec) {
    if (!seenSeq.add(rec.sequence)) return;
    final pkt = rec.packet;
    if (format == SessionExportFormat.binaryAll ||
        format == SessionExportFormat.binaryRxOnly) {
      if (pkt == null) return;
      if (format == SessionExportFormat.binaryRxOnly && rec.sent) return;
      sink.add(pkt.bytes);
      writtenBytes += pkt.bytes.length;
      return;
    }

    // 可读文本格式 (.txt)
    if (rec.notice case final notice?) {
      final line = '[NOTICE] $notice\n';
      sink.write(line);
      writtenBytes += line.length;
      return;
    }
    if (pkt == null) return;
    final ts = pkt.receivedAt.toLocal().toIso8601String();
    final dir = rec.sent ? 'TX' : 'RX';
    final body = hex
        ? pkt.bytes
              .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
              .join(' ')
        : decodeSessionBytes(pkt.bytes, encoding: encoding);
    final line = '[$ts] $dir (${pkt.bytes.length}B) $body\n';
    sink.write(line);
    writtenBytes += line.length;
  }

  try {
    if (session.history.hasHistory) {
      var nextFrom = 0;
      while (true) {
        final page = await session.history.read(from: nextFrom, limit: 256);
        if (page == null || page.records.isEmpty) break;
        for (final rec in page.records) {
          writeRecord(rec);
        }
        if (page.after <= 0) break;
        nextFrom = page.before + page.records.length;
      }
    }
    for (final rec in session.latest) {
      writeRecord(rec);
    }
    await sink.flush();
  } finally {
    await sink.close();
  }
  return writtenBytes;
}
