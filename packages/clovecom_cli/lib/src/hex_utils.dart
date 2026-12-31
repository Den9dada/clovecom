import 'dart:typed_data';

import 'package:clovecom_core/shared/binary/hex_text_parser.dart';

export 'package:clovecom_core/shared/binary/hex_text_parser.dart'
    show formatHexBytes;

Uint8List parseHexBytes(String input) => HexTextParser.parsePairedBytes(input);

/// 解析十进制或 `0x` 前缀十六进制整数。
int parseIntLiteral(String raw, {required String name}) {
  final text = raw.trim();
  final parsed = text.startsWith('0x') || text.startsWith('0X')
      ? int.tryParse(text.substring(2), radix: 16)
      : int.tryParse(text);
  if (parsed == null) {
    throw FormatException('$name 不是有效整数：$raw');
  }
  return parsed;
}
