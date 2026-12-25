import 'dart:io';
import 'dart:math' as math;

import 'hex_lookup_tables.dart';

class HexWriter {
  HexWriter._();

  static const _maxDataLen = 16;

  /// 将字节数组转换为 Intel HEX 格式文本
  static String bytesToHex(List<int> bytes, {int baseAddress = 0}) {
    final buf = StringBuffer();
    writeBytesToSink(bytes, buf, baseAddress: baseAddress);
    return buf.toString();
  }

  /// 将字节数组流式写入任意 [StringSink]，避免大文件在内存中构造整份 2.8× 文本。
  static void writeBytesToSink(
    List<int> bytes,
    StringSink sink, {
    int baseAddress = 0,
  }) {
    if (bytes.isEmpty) {
      sink.write(':00000001FF\n');
      return;
    }

    final table = HexLookupTables.hexTable;
    var activeUpperAddress = 0;

    var offset = 0;
    while (offset < bytes.length) {
      final address = baseAddress + offset;
      final upper = (address >> 16) & 0xFFFF;
      if (upper != activeUpperAddress) {
        _writeExtendedLinearAddressRecord(sink, table, upper);
        activeUpperAddress = upper;
      }
      // 一条数据记录留在同一个 64 KiB 地址段内。
      final remainingInBank = 0x10000 - (address & 0xFFFF);
      final length = math.min(_maxDataLen, remainingInBank);
      final end = math.min(offset + length, bytes.length);
      _writeDataRecord(sink, table, address, bytes, offset, end);
      offset = end;
    }

    sink.write(':00000001FF\n');
  }

  /// 按块流式将字节数组编码为 Intel HEX 并直接落盘，消除整份 HEX 字符串内存峰值。
  static Future<void> writeToFile(
    List<int> bytes,
    String path, {
    int baseAddress = 0,
    int chunkRecords = 2048,
  }) async {
    final sink = File(path).openWrite();
    try {
      if (bytes.isEmpty) {
        sink.write(':00000001FF\n');
        await sink.flush();
        return;
      }

      final buf = StringBuffer();
      final table = HexLookupTables.hexTable;
      var activeUpperAddress = 0;
      var offset = 0;
      var recordsInChunk = 0;
      while (offset < bytes.length) {
        final address = baseAddress + offset;
        final upper = (address >> 16) & 0xFFFF;
        if (upper != activeUpperAddress) {
          _writeExtendedLinearAddressRecord(buf, table, upper);
          activeUpperAddress = upper;
        }
        final remainingInBank = 0x10000 - (address & 0xFFFF);
        final length = math.min(_maxDataLen, remainingInBank);
        final end = math.min(offset + length, bytes.length);
        _writeDataRecord(buf, table, address, bytes, offset, end);
        offset = end;
        recordsInChunk++;
        if (recordsInChunk >= chunkRecords) {
          sink.write(buf.toString());
          buf.clear();
          recordsInChunk = 0;
        }
      }
      buf.write(':00000001FF\n');
      sink.write(buf.toString());
      await sink.flush();
    } finally {
      await sink.close();
    }
  }

  /// 数据记录 (类型 00)，直接写入共享 StringBuffer 避免每 16B 子数组与缓冲分配。
  static void _writeDataRecord(
    StringSink buf,
    List<String> table,
    int address,
    List<int> bytes,
    int start,
    int end,
  ) {
    final byteCount = end - start;
    final addrHi = (address >> 8) & 0xFF;
    final addrLo = address & 0xFF;
    buf.write(':');
    buf.write(table[byteCount]);
    buf.write(table[addrHi]);
    buf.write(table[addrLo]);
    buf.write('00');
    var sum = byteCount + addrHi + addrLo;
    for (var i = start; i < end; i++) {
      final b = bytes[i] & 0xFF;
      buf.write(table[b]);
      sum += b;
    }
    final checksum = (0x100 - (sum & 0xFF)) & 0xFF;
    buf.write(table[checksum]);
    buf.write('\n');
  }

  /// 扩展线性地址记录 (类型 04)
  static void _writeExtendedLinearAddressRecord(
    StringSink buf,
    List<String> table,
    int hiAddr,
  ) {
    final b0 = (hiAddr >> 8) & 0xFF;
    final b1 = hiAddr & 0xFF;
    final checksum = (0x100 - ((2 + 0x04 + b0 + b1) & 0xFF)) & 0xFF;
    buf.write(':02000004');
    buf.write(table[b0]);
    buf.write(table[b1]);
    buf.write(table[checksum]);
    buf.write('\n');
  }
}
