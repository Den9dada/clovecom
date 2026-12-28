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

  /// 宽松解析 HEX 文本为字节列表（对齐通信会话 HEX 发送规则）：
  /// - 支持 `0x`/`0X` 前缀及空格、逗号、分号、冒号、连字符、换行等分隔符；
  /// - 单个十六进制位（如 `12 9`）或连续串末尾奇数位自动前补 `0`（如 `1` -> `01`）；
  /// - 仅当包含非法非十六进制字符时抛出 [FormatException]。
  static List<int> parseBytesFlexible(String input) {
    final cleaned = input
        .replaceAll(RegExp(r'0[xX]'), ' ')
        .replaceAll(RegExp(r'[,;:\-\r\n\t]+'), ' ')
        .trim();
    if (cleaned.isEmpty) return <int>[];
    final tokens = cleaned.split(RegExp(r'\s+'));
    final bytes = <int>[];
    for (final token in tokens) {
      if (token.isEmpty) continue;
      for (var i = 0; i < token.length; i++) {
        if (HexLookupTables.hexNibble(token.codeUnitAt(i)) < 0) {
          throw const FormatException('HEX 数据包含非法字符');
        }
      }
      for (var i = 0; i < token.length; i += 2) {
        final pair = i + 2 <= token.length
            ? token.substring(i, i + 2)
            : '0${token[i]}';
        bytes.add(int.parse(pair, radix: 16));
      }
    }
    return Uint8List.fromList(bytes);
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
