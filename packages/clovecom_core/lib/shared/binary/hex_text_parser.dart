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
    return outIndex == out.length
        ? out
        : Uint8List.sublistView(out, 0, outIndex);
  }

  /// 宽松解析 HEX 文本为字节列表（对齐通信会话 HEX 发送规则）：
  /// - 支持 `0x`/`0X` 前缀及空格、逗号、分号、冒号、连字符、换行等分隔符；
  /// - 单个十六进制位（如 `12 9`）或连续串末尾奇数位自动前补 `0`（如 `1` -> `01`）；
  /// - 仅当包含非法非十六进制字符时抛出 [FormatException]。
  static List<int> parseBytesFlexible(String input) {
    final result = _parseSeparated(input, flexible: true);
    return result.isEmpty ? <int>[] : result;
  }

  /// 跨分隔符配对，支持下划线，拒绝分号和落单的半字节。
  static Uint8List parsePairedBytes(String input) =>
      _parseSeparated(input, flexible: false);

  static final _whitespace = RegExp(r'\s');

  static Uint8List _parseSeparated(String input, {required bool flexible}) {
    // 原有宽松语法先替换前缀和分隔符再 trim，U+0085 只允许出现在两端。
    if (flexible && input.contains('\u0085')) {
      input = input.replaceAll(RegExp(r'0[xX]|[,;:\-]'), ' ').trim();
    }
    final bytes = Uint8List((input.length + 1) >> 1);
    var count = 0;
    var high = -1;
    var invalid = false;
    for (var i = 0; i < input.length; i++) {
      final code = input.codeUnitAt(i);
      final prefix =
          code == 0x30 &&
          i + 1 < input.length &&
          (input.codeUnitAt(i + 1) | 0x20) == 0x78;
      if (prefix ||
          code == 0x20 ||
          (code >= 9 && code <= 13) ||
          code == 0x2C ||
          code == 0x3A ||
          code == 0x2D ||
          code == (flexible ? 0x3B : 0x5F) ||
          (code >= 128 && _whitespace.hasMatch(String.fromCharCode(code)))) {
        if (prefix) i++;
        if (flexible && high >= 0) {
          bytes[count++] = high;
          high = -1;
        }
        continue;
      }
      var nibble = HexLookupTables.hexNibble(code);
      if (nibble < 0) {
        if (flexible) throw const FormatException('HEX 数据包含非法字符');
        // CLI 优先报告奇数长度，非法字符仍参与计数。
        invalid = true;
        nibble = 0;
      }
      if (high < 0) {
        high = nibble;
      } else {
        bytes[count++] = (high << 4) | nibble;
        high = -1;
      }
    }
    if (high >= 0) {
      if (!flexible) throw const FormatException('十六进制字节串长度必须为偶数');
      bytes[count++] = high;
    }
    if (invalid) throw const FormatException('十六进制字节串包含非法字符');
    return count == bytes.length ? bytes : bytes.sublist(0, count);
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
