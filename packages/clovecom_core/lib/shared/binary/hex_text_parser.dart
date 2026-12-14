import 'dart:typed_data';

import 'hex_lookup_tables.dart';

class HexTextParser {
  const HexTextParser._();

  static List<int> parseBytes(String input) {
    final len = input.length;
    if (len == 0) return <int>[];
    final out = Uint8List((len + 1) >> 1);
    var outIndex = 0;
    var high = -1;
    for (var i = 0; i < len; i++) {
      final code = input.codeUnitAt(i);
      // 跳过空白与逗号分隔符。
      if (code == 0x20 ||
          code == 0x09 ||
          code == 0x0A ||
          code == 0x0D ||
          code == 0x2C ||
          code == 0x0B ||
          code == 0x0C ||
          code == 0xA0) {
        continue;
      }
      final nibble = HexLookupTables.hexNibble(code);
      if (nibble < 0) {
        throw const FormatException('HEX 数据包含非法字符');
      }
      if (high < 0) {
        high = nibble;
      } else {
        out[outIndex++] = (high << 4) | nibble;
        high = -1;
      }
    }
    if (high >= 0) {
      throw const FormatException('HEX 数据必须由完整字节组成');
    }
    if (outIndex == 0) return <int>[];
    return outIndex == out.length ? out : Uint8List.sublistView(out, 0, outIndex);
  }

  static int parseNumber(String input) {
    final value = input.trim();
    if (value.isEmpty) {
      throw const FormatException('地址不能为空');
    }
    if (value.startsWith('0x') || value.startsWith('0X')) {
      return int.parse(value.substring(2), radix: 16);
    }
    return int.parse(value, radix: 10);
  }

  static String formatHexByte(int value) {
    if (value < 0 || value > 0xFF) {
      throw const FormatException('填充值必须是单字节');
    }
    return HexLookupTables.hexByte(value);
  }
}

/// 将字节序列格式化为大写空格分隔十六进制文本（如 `AA 55 01`）。
String formatHexBytes(List<int> bytes) =>
    HexLookupTables.hexLine(bytes, 0, bytes.length);
