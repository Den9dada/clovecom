import 'dart:convert';
import 'dart:typed_data';

import '../../models/toolbox/crc_params.dart';
import '../../services/toolbox/crc_calculator.dart';
import 'communication_sessions.dart';

/// 规范化用户粘贴或输入的 HEX 字符串：
/// 支持 `0x01, 0x02`、`01-02-03`、`010203` 等格式，输出大写两字符空格分隔。
String normalizeHexInput(String raw) {
  final cleaned = raw
      .replaceAll(RegExp(r'0[xX]'), ' ')
      .replaceAll(RegExp(r'[,;:\-\r\n\t]+'), ' ')
      .replaceAll(RegExp(r'\s+'), '');
  if (cleaned.isEmpty) return '';
  final upper = cleaned.toUpperCase();
  final sb = StringBuffer();
  for (var i = 0; i < upper.length; i++) {
    if (i > 0 && i.isEven) sb.write(' ');
    sb.write(upper[i]);
  }
  return sb.toString();
}

/// 校验 HEX 字符串是否完整且合法，返回解析后的字节列表；若非法返回 null。
List<int>? tryParseHexBytes(String draft) {
  final hex = draft.replaceAll(RegExp(r'\s+'), '');
  if (hex.isEmpty) return const [];
  if (hex.length.isOdd || !RegExp(r'^[0-9a-fA-F]+$').hasMatch(hex)) {
    return null;
  }
  return [
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ];
}

/// 计算并生成自动附加的校验字节。
List<int> computeChecksumBytes(
  List<int> payload,
  SessionSendChecksum checksum,
) {
  switch (checksum) {
    case SessionSendChecksum.none:
      return const [];
    case SessionSendChecksum.crc16Modbus:
      final value = CrcCalculator.calculate(
        payload,
        CrcPresets.byName('CRC-16/MODBUS').params,
      );
      // Modbus RTU 惯例：低字节在前（Little-Endian）
      return [value & 0xFF, (value >> 8) & 0xFF];
    case SessionSendChecksum.crc32:
      final value = CrcCalculator.calculate(
        payload,
        CrcPresets.byName('CRC-32').params,
      );
      return [
        value & 0xFF,
        (value >> 8) & 0xFF,
        (value >> 16) & 0xFF,
        (value >> 24) & 0xFF,
      ];
    case SessionSendChecksum.checksum8:
      var sum = 0;
      for (final b in payload) {
        sum = (sum + b) & 0xFF;
      }
      return [sum];
    case SessionSendChecksum.xor8:
      var xor = 0;
      for (final b in payload) {
        xor = (xor ^ b) & 0xFF;
      }
      return [xor];
  }
}

/// 组装调试模式待发送的完整线缆字节（有效载荷 + 可选校验 + 可选 CR/LF）。
Uint8List buildSendWireBytes({
  required String draft,
  required bool hex,
  required bool appendCR,
  required bool appendLF,
  SessionSendChecksum checksum = SessionSendChecksum.none,
}) {
  final List<int> payload;
  if (hex) {
    final parsed = tryParseHexBytes(draft);
    if (parsed == null) {
      throw const FormatException('HEX 发送需要完整的十六进制字节');
    }
    payload = parsed;
  } else {
    payload = utf8.encode(draft);
  }
  if (payload.isEmpty && !appendCR && !appendLF) {
    throw const FormatException('请输入要发送的数据');
  }
  final checkBytes = payload.isEmpty
      ? const <int>[]
      : computeChecksumBytes(payload, checksum);
  return Uint8List.fromList([
    ...payload,
    ...checkBytes,
    if (appendCR) 0x0D,
    if (appendLF) 0x0A,
  ]);
}
