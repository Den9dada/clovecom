import 'dart:typed_data';

class HexLookupTables {
  HexLookupTables._();

  static const _hexDigits = <int>[
    0x30, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37,
    0x38, 0x39, 0x41, 0x42, 0x43, 0x44, 0x45, 0x46,
  ];

  static final Int8List _nibbleTable = () {
    final table = Int8List(128)..fillRange(0, 128, -1);
    for (var i = 0; i < 10; i++) {
      table[0x30 + i] = i;
    }
    for (var i = 0; i < 6; i++) {
      table[0x41 + i] = 10 + i;
      table[0x61 + i] = 10 + i;
    }
    return table;
  }();

  static final List<String> hexTable = List<String>.generate(256, (i) {
    return i.toRadixString(16).padLeft(2, '0').toUpperCase();
  }, growable: false);

  static final List<String> asciiTable = List<String>.generate(256, (i) {
    if (i >= 0x20 && i <= 0x7E) return String.fromCharCode(i);
    return '.';
  }, growable: false);

  /// 将 ASCII 码元解码为 0..15；非十六进制字符返回 -1。
  static int hexNibble(int codeUnit) =>
      codeUnit >= 0 && codeUnit < 128 ? _nibbleTable[codeUnit] : -1;

  static String hexByte(int byte) => hexTable[byte & 0xFF];
  static String asciiChar(int byte) => asciiTable[byte & 0xFF];

  /// 连续无分隔大写 HEX 字符串（如 `AA5501`），单次字符数组生成。
  static String hexCompact(List<int> bytes, [int start = 0, int? end]) {
    final stop = end ?? bytes.length;
    final count = stop - start;
    if (count <= 0) return '';
    final codes = Uint16List(count * 2);
    var out = 0;
    for (var i = start; i < stop; i++) {
      final b = bytes[i] & 0xFF;
      codes[out++] = _hexDigits[b >> 4];
      codes[out++] = _hexDigits[b & 0x0F];
    }
    return String.fromCharCodes(codes);
  }

  /// 空格分隔大写 HEX 字符串（如 `AA 55 01`），单次字符数组生成。
  static String hexLine(List<int> bytes, int start, int end) {
    final count = end - start;
    if (count <= 0) return '';
    final codes = Uint16List(count * 3 - 1);
    var out = 0;
    for (var i = start; i < end; i++) {
      if (i > start) codes[out++] = 0x20;
      final b = bytes[i] & 0xFF;
      codes[out++] = _hexDigits[b >> 4];
      codes[out++] = _hexDigits[b & 0x0F];
    }
    return String.fromCharCodes(codes);
  }

  static String asciiLine(List<int> bytes, int start, int end) {
    final count = end - start;
    if (count <= 0) return '';
    final codes = Uint16List(count);
    for (var i = 0; i < count; i++) {
      final b = bytes[start + i] & 0xFF;
      codes[i] = (b >= 0x20 && b <= 0x7E) ? b : 0x2E;
    }
    return String.fromCharCodes(codes);
  }

  static String offsetText(int address) {
    return address.toRadixString(16).padLeft(8, '0').toUpperCase();
  }
}
