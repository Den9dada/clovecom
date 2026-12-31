import 'dart:typed_data';

import 'byte_source.dart';
import 'hex_lookup_tables.dart';

class IntelHexParseResult {
  const IntelHexParseResult({required this.baseAddress, required this.bytes});

  final int baseAddress;

  /// 按最低地址对齐的逻辑内容。稀疏镜像通过 [SparseBytes] 按需读取空洞。
  final List<int> bytes;
}

class IntelHexParser {
  const IntelHexParser._();

  static IntelHexParseResult parse(String content) {
    // 共用一个缓冲区，仅在跳址或重叠时记录新段，稍后按原顺序覆盖。
    final data = BytesBuilder();
    final segments = <({int address, int offset})>[];
    var nextAddress = -1;
    var extendedBase = 0;
    var sawEof = false;
    var minAddress = 0;
    var maxAddress = 0;

    // 复用单行记录字节缓冲（Intel HEX 单行至多 5 + 255 = 260 字节）。
    final scratch = Uint8List(260);
    final totalLen = content.length;
    var lineStart = 0;
    var lineNumber = 0;

    while (lineStart <= totalLen) {
      lineNumber++;
      var lineEnd = lineStart;
      while (lineEnd < totalLen) {
        final c = content.codeUnitAt(lineEnd);
        if (c == 0x0A || c == 0x0D) break;
        lineEnd++;
      }
      var nextStart = lineEnd + 1;
      if (lineEnd < totalLen &&
          content.codeUnitAt(lineEnd) == 0x0D &&
          nextStart < totalLen &&
          content.codeUnitAt(nextStart) == 0x0A) {
        nextStart++;
      }

      // 跳过首尾空白。
      var s = lineStart;
      var e = lineEnd;
      while (s < e && content.codeUnitAt(s) <= 0x20) {
        s++;
      }
      while (e > s && content.codeUnitAt(e - 1) <= 0x20) {
        e--;
      }

      if (s < e) {
        if (sawEof) {
          throw FormatException(
            'EOF 后存在数据',
            content.substring(s, e),
            lineNumber,
          );
        }
        if (content.codeUnitAt(s) != 0x3A) {
          throw FormatException(
            'HEX 行必须以冒号开头',
            content.substring(s, e),
            lineNumber,
          );
        }

        final rawStart = s + 1;
        final rawLen = e - rawStart;
        if (rawLen < 10 || rawLen.isOdd) {
          throw FormatException(
            'HEX 行长度不完整',
            content.substring(s, e),
            lineNumber,
          );
        }

        final recordLen = rawLen >> 1;
        final recordBytes = recordLen <= scratch.length
            ? scratch
            : Uint8List(recordLen);
        var checksum = 0;
        for (var i = 0; i < recordLen; i++) {
          final hi = HexLookupTables.hexNibble(
            content.codeUnitAt(rawStart + (i << 1)),
          );
          final lo = HexLookupTables.hexNibble(
            content.codeUnitAt(rawStart + (i << 1) + 1),
          );
          if (hi < 0 || lo < 0) {
            throw FormatException(
              'HEX 行包含非法字符',
              content.substring(s, e),
              lineNumber,
            );
          }
          final b = (hi << 4) | lo;
          recordBytes[i] = b;
          checksum += b;
        }

        final byteCount = recordBytes[0];
        if (recordLen != 5 + byteCount) {
          throw FormatException(
            'HEX 行数据长度与字节数不一致',
            content.substring(s, e),
            lineNumber,
          );
        }
        if ((checksum & 0xFF) != 0) {
          throw FormatException(
            'HEX 校验和错误',
            content.substring(s, e),
            lineNumber,
          );
        }

        final address = (recordBytes[1] << 8) | recordBytes[2];
        final recordType = recordBytes[3];

        switch (recordType) {
          case 0x00:
            if (byteCount == 0) break;
            final absoluteAddress = extendedBase + address;
            final endAddress = absoluteAddress + byteCount - 1;
            if (segments.isEmpty) {
              minAddress = absoluteAddress;
              maxAddress = endAddress;
            } else {
              if (absoluteAddress < minAddress) minAddress = absoluteAddress;
              if (endAddress > maxAddress) maxAddress = endAddress;
            }
            if (absoluteAddress != nextAddress) {
              segments.add((address: absoluteAddress, offset: data.length));
            }
            data.add(Uint8List.sublistView(recordBytes, 4, 4 + byteCount));
            nextAddress = endAddress + 1;
          case 0x01:
            if (byteCount != 0) {
              throw FormatException(
                'EOF 记录不应包含数据',
                content.substring(s, e),
                lineNumber,
              );
            }
            sawEof = true;
          case 0x02:
            if (byteCount != 2) {
              throw FormatException(
                '扩展段地址记录长度错误',
                content.substring(s, e),
                lineNumber,
              );
            }
            extendedBase = ((recordBytes[4] << 8) | recordBytes[5]) << 4;
          case 0x04:
            if (byteCount != 2) {
              throw FormatException(
                '扩展线性地址记录长度错误',
                content.substring(s, e),
                lineNumber,
              );
            }
            extendedBase = ((recordBytes[4] << 8) | recordBytes[5]) << 16;
          case 0x05:
            if (byteCount != 4) {
              throw FormatException(
                '起始线性地址记录长度错误',
                content.substring(s, e),
                lineNumber,
              );
            }
          default:
            throw FormatException(
              '不支持的 HEX 记录类型',
              content.substring(s, e),
              lineNumber,
            );
        }
      }

      if (lineEnd >= totalLen) break;
      lineStart = nextStart;
    }

    if (!sawEof) {
      throw const FormatException('缺少 EOF 记录');
    }
    if (segments.isEmpty) {
      return const IntelHexParseResult(baseAddress: 0, bytes: <int>[]);
    }

    final payload = data.takeBytes();
    if (segments.length == 1) {
      return IntelHexParseResult(
        baseAddress: minAddress,
        // 避免文档长期持有扩容后的空闲空间。
        bytes: payload.buffer.lengthInBytes == payload.length
            ? payload
            : Uint8List.fromList(payload),
      );
    }
    final span = maxAddress - minAddress + 1;
    // 即使只有一个字节的空洞，也要保留它与显式 FF 的区别。
    final image = SparseBytes.fromRecords(span, [
      for (var i = 0; i < segments.length; i++)
        (
          offset: segments[i].address - minAddress,
          data: Uint8List.sublistView(
            payload,
            segments[i].offset,
            i + 1 < segments.length ? segments[i + 1].offset : payload.length,
          ),
        ),
    ]);
    return IntelHexParseResult(
      baseAddress: minAddress,
      bytes: image.hasHoles ? image : image.materialize(),
    );
  }
}
