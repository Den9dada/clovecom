import 'dart:convert';
import 'dart:typed_data';

import 'package:clovecom_core/shared/checksum/crc_params.dart';
import 'package:clovecom_core/shared/checksum/crc_calculator.dart';
import '../../../shared/l10n/l10n.dart';
import 'communication_sessions.dart';

final _hexTokenRegExp = RegExp(r'^[0-9a-fA-F]+$');

/// 将单个不含分隔符的片段按字节（每 2 位）切分，不足两位的末尾字符前补 `0`。
Iterable<String> _splitHexToken(String token) sync* {
  for (var i = 0; i < token.length; i += 2) {
    if (i + 2 <= token.length) {
      yield token.substring(i, i + 2);
    } else {
      yield '0${token[i]}';
    }
  }
}

/// 规范化用户粘贴或输入的 HEX 字符串：
/// 支持 `0x01, 0x02`、`01-02-03`、`010203`、`12 9` 等格式，
/// 不足两位的单字节（或连续串末尾奇数位）自动前补 `0`，输出大写两字符空格分隔。
String normalizeHexInput(String raw) {
  final tokens = raw
      .replaceAll(RegExp(r'0[xX]'), ' ')
      .replaceAll(RegExp(r'[,;:\-\r\n\t]+'), ' ')
      .trim()
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty);
  final bytes = <String>[];
  for (final token in tokens) {
    bytes.addAll(_splitHexToken(token.toUpperCase()));
  }
  return bytes.join(' ');
}

/// 解析 HEX 字符串为字节列表；若包含非法字符则返回 null。
/// 空白分隔的单个十六进制位（如 `12 9`）或连续串末尾奇数位会自动前补 `0`。
List<int>? tryParseHexBytes(String draft) {
  final trimmed = draft.trim();
  if (trimmed.isEmpty) return const [];
  final tokens = trimmed.split(RegExp(r'\s+'));
  final bytes = <int>[];
  for (final token in tokens) {
    if (!_hexTokenRegExp.hasMatch(token)) {
      return null;
    }
    for (final byteHex in _splitHexToken(token)) {
      bytes.add(int.parse(byteHex, radix: 16));
    }
  }
  return bytes;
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
      final value = CrcCalculator.crc16Modbus(payload);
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
      return [CrcCalculator.sum8(payload)];
    case SessionSendChecksum.xor8:
      return [CrcCalculator.xor8(payload)];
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
      throw FormatException(
        AppL10n.isZh
            ? 'HEX 发送包含无效的十六进制字符'
            : 'HEX payload contains invalid hexadecimal characters',
      );
    }
    payload = parsed;
  } else {
    payload = utf8.encode(draft);
  }
  if (payload.isEmpty && !appendCR && !appendLF) {
    throw FormatException(
      AppL10n.isZh ? '请输入要发送的数据' : 'Enter data to send',
    );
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
