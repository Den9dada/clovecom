import 'dart:typed_data';

import 'hex_lookup_tables.dart';

class IntelHexParseResult {
  const IntelHexParseResult({required this.baseAddress, required this.bytes});

  final int baseAddress;
  final List<int> bytes;
}

class IntelHexParser {
  const IntelHexParser._();

  static IntelHexParseResult parse(String content) {
    final segments = <({int address, Uint8List data})>[];
    var extendedBase = 0;
    var sawEof = false;
    var hasData = false;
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
            if (!hasData) {
              hasData = true;
              minAddress = absoluteAddress;
              maxAddress = endAddress;
            } else {
              if (absoluteAddress < minAddress) minAddress = absoluteAddress;
              if (endAddress > maxAddress) maxAddress = endAddress;
            }
            final data = Uint8List(byteCount);
            data.setRange(0, byteCount, recordBytes, 4);
            segments.add((address: absoluteAddress, data: data));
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
    if (!hasData) {
      return const IntelHexParseResult(baseAddress: 0, bytes: <int>[]);
    }

    final bytes = Uint8List(maxAddress - minAddress + 1);
    bytes.fillRange(0, bytes.length, 0xFF);
    for (final segment in segments) {
      final dst = segment.address - minAddress;
      bytes.setRange(dst, dst + segment.data.length, segment.data);
    }

    return IntelHexParseResult(baseAddress: minAddress, bytes: bytes);
  }
}
