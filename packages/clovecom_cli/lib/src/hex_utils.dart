import 'dart:typed_data';

export 'package:clovecom_core/shared/binary/hex_text_parser.dart'
    show formatHexBytes;

/// 将十六进制字符串（支持空格、逗号、冒号、`0x` 前缀）解析为字节数组。
Uint8List parseHexBytes(String input) {
  final cleaned = input
      .replaceAll(RegExp(r'0[xX]'), ' ')
      .replaceAll(RegExp(r'[\s,:\-_]+'), '');
  if (cleaned.isEmpty) return Uint8List(0);
  if (cleaned.length.isOdd) {
    throw const FormatException('十六进制字节串长度必须为偶数');
  }
  if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(cleaned)) {
    throw const FormatException('十六进制字节串包含非法字符');
  }
  final out = Uint8List(cleaned.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(cleaned.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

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
