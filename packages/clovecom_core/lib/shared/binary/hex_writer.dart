import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'binary_file.dart';
import 'byte_source.dart';
import 'hex_lookup_tables.dart';

class HexWriter {
  HexWriter._();

  static const _maxDataLen = 16;
  static const _defaultChunkRecords = 2048;
  static const _eof = ':00000001FF\n';

  /// Intel HEX 的扩展线性地址最多 32 位。跳过末尾空洞时只核对实际写出的范围。
  static bool fitsAddressSpace(List<int> bytes, int baseAddress, {
    bool skipHoles = false,
  }) {
    if (baseAddress < 0 || baseAddress > 0xFFFFFFFF) return false;
    final end = skipHoles && bytes is SparseBytes
        ? bytes.dataRanges.lastOrNull?.end ?? 0
        : bytes.length;
    return end <= 0x100000000 - baseAddress;
  }

  /// 默认完整填充。跳过空洞时仅省略未定义地址，普通字节数组始终完整输出。
  static String bytesToHex(
    List<int> bytes, {
    int baseAddress = 0,
    bool skipHoles = false,
  }) {
    final buf = StringBuffer();
    writeBytesToSink(
      bytes,
      buf,
      baseAddress: baseAddress,
      skipHoles: skipHoles,
    );
    return buf.toString();
  }

  /// 向调用方的 [sink] 写入 HEX 文本。[skipHoles] 只对 [SparseBytes] 生效。
  static void writeBytesToSink(
    List<int> bytes,
    StringSink sink, {
    int baseAddress = 0,
    bool skipHoles = false,
  }) {
    if (bytes is! SparseBytes) {
      _writeRecords(bytes, sink, baseAddress, 0, bytes.length, 0);
      sink.write(_eof);
      return;
    }
    for (final chunk in _encodedChunks(
      bytes,
      baseAddress,
      skipHoles,
      _defaultChunkRecords,
    )) {
      sink.write(chunk);
    }
  }

  /// 多个小片段共用缓冲区。跳过空洞时只读取有效区间，不按空洞大小分配或遍历。
  static Iterable<String> _encodedChunks(
    List<int> bytes,
    int baseAddress,
    bool skipHoles,
    int chunkRecords,
  ) sync* {
    final ranges = skipHoles && bytes is SparseBytes
        ? bytes.dataRanges
        : [(start: 0, end: bytes.length)];
    final buffer = StringBuffer();
    final capacity = chunkRecords.clamp(1, 4096);
    final scratch = bytes is SparseBytes
        ? Uint8List(math.min(bytes.length, capacity * _maxDataLen))
        : null;
    var remaining = capacity;
    var upper = 0;
    for (final range in ranges) {
      var start = range.start;
      while (start < range.end) {
        final address = baseAddress + start;
        final bankRemaining = 0x10000 - (address & 0xFFFF);
        final count = math.min(
          range.end - start,
          math.min(bankRemaining, remaining * _maxDataLen),
        );
        final end = start + count;
        if (bytes is SparseBytes) {
          bytes.copyRange(start, end, scratch!);
          upper = _writeRecords(scratch, buffer, address, 0, count, upper);
        } else {
          upper = _writeRecords(bytes, buffer, baseAddress, start, end, upper);
        }
        remaining -= (count + _maxDataLen - 1) ~/ _maxDataLen;
        if (remaining == 0) {
          yield buffer.toString();
          buffer.clear();
          remaining = capacity;
        }
        start = end;
      }
    }
    buffer.write(_eof);
    yield buffer.toString();
  }

  // 跳过空洞后可能直接落在另一地址段的中间，必须按上一次实际写出的高位判断。
  static int _writeRecords(
    List<int> bytes,
    StringSink sink,
    int baseAddress,
    int start,
    int end,
    int activeUpper,
  ) {
    final table = HexLookupTables.hexTable;
    var offset = start;
    while (offset < end) {
      final address = baseAddress + offset;
      final upper = (address >> 16) & 0xFFFF;
      if (upper != activeUpper) {
        _writeExtendedLinearAddressRecord(sink, table, upper);
        activeUpper = upper;
      }
      final length = math.min(_maxDataLen, 0x10000 - (address & 0xFFFF));
      final next = math.min(offset + length, end);
      _writeDataRecord(sink, table, address, bytes, offset, next);
      offset = next;
    }
    return activeUpper;
  }

  /// 按完整记录分块写入，等待下游消费后再生成下一块。
  /// [skipHoles] 为真时省略所有空洞（包括首尾），按原地址偏移写出有效数据。
  static Future<void> writeToFile(
    List<int> bytes,
    String path, {
    int baseAddress = 0,
    int chunkRecords = _defaultChunkRecords,
    bool skipHoles = false,
    BinaryOutputTarget? expected,
  }) => writeBinaryOutput(File(path), (pending) async {
    final sink = pending.openWrite();
    try {
      for (final chunk in _encodedChunks(
        bytes,
        baseAddress,
        skipHoles,
        chunkRecords,
      )) {
        sink.write(chunk);
        await sink.flush();
      }
    } finally {
      await sink.close();
    }
  }, expected: expected);

  /// 按地址段读取 BIN，短读时补齐同一段，避免文件读取边界改变 HEX 行。
  static Future<int> convertFile(
    File input,
    File output, {
    int baseAddress = 0,
  }) => writeBinaryOutput(output, (pending) async {
    final source = await input.open();
    try {
      final buffer = Uint8List(0x10000);
      final text = StringBuffer();
      final destination = await pending.open(mode: FileMode.write);
      try {
        var total = 0;
        var upper = 0;
        while (true) {
          final address = baseAddress + total;
          final limit = 0x10000 - (address & 0xFFFF);
          var count = 0;
          while (count < limit) {
            final read = await source.readInto(buffer, count, limit);
            if (read == 0) break;
            count += read;
          }
          upper = _writeRecords(buffer, text, address, 0, count, upper);
          total += count;
          if (count < limit) text.write(_eof);
          await destination.writeString(text.toString());
          if (count < limit) {
            await destination.flush();
            return total;
          }
          text.clear();
        }
      } finally {
        await destination.close();
      }
    } finally {
      await source.close();
    }
  });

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
