import 'dart:io';

import 'package:clovecom_core/shared/binary/hex_text_parser.dart';

import 'windows_text_encoding.dart';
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
  // 仅最近记录可能与已发布历史重叠。落盘缺口中的实时记录仍需补出。
  final recent = {for (final rec in session.latest) rec.sequence: rec};
  final sink = destination.openWrite();
  final text = StringBuffer();
  var writtenBytes = 0;

  void writeRecord(SessionRecord rec) {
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
      text.writeln('[NOTICE] $notice');
      return;
    }
    if (pkt == null) return;
    final ts = pkt.receivedAt.toLocal().toIso8601String();
    final dir = rec.sent ? 'TX' : 'RX';
    final body = hex
        ? formatHexBytes(pkt.bytes)
        : decodeSessionBytes(pkt.bytes, encoding: encoding);
    text.writeln('[$ts] $dir (${pkt.bytes.length}B) $body');
  }

  Future<void> flushBatch() async {
    if (text.isNotEmpty) {
      writtenBytes += text.length;
      sink.write(text.toString());
      text.clear();
    }
    await sink.flush();
  }

  try {
    await session.history.exportPublishedRecords((records) async {
      for (final rec in records) {
        recent.remove(rec.sequence);
        writeRecord(rec);
      }
      await flushBatch();
    });
    for (final rec in recent.values) {
      writeRecord(rec);
    }
    await flushBatch();
  } finally {
    await sink.close();
  }
  return writtenBytes;
}
