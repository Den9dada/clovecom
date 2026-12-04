import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../application/session_history.dart';

typedef HexByteSelection = ({
  int sequence,
  int anchorByte,
  int focusByte,
  bool fromAscii,
});

class DebugSessionSelection {
  String text = '';
  String _menuText = '';
  final hex = ValueNotifier<HexByteSelection?>(null);

  String get menuText => _menuText;
  bool get hasText => text.isNotEmpty;

  void captureMenuText() => _menuText = text;

  void clear() {
    text = '';
    _menuText = '';
    hex.value = null;
  }

  ({String text, int byteCount, bool fromAscii})? copyHex(
    Iterable<SessionRecord> records,
  ) {
    final selection = hex.value;
    if (selection == null) return null;
    final record = records
        .where((record) => record.sequence == selection.sequence)
        .firstOrNull;
    final bytes = record?.packet?.bytes;
    if (bytes == null || bytes.isEmpty) return null;
    final low = math
        .min(selection.anchorByte, selection.focusByte)
        .clamp(0, bytes.length - 1);
    final high = math
        .max(selection.anchorByte, selection.focusByte)
        .clamp(0, bytes.length - 1);
    final selected = bytes.sublist(low, high + 1);
    final text = selection.fromAscii
        ? String.fromCharCodes([
            for (final byte in selected)
              byte >= 0x20 && byte <= 0x7e ? byte : 0x2e,
          ])
        : selected
              .map(
                (byte) => byte.toRadixString(16).padLeft(2, '0').toUpperCase(),
              )
              .join(' ');
    return (
      text: text,
      byteCount: selected.length,
      fromAscii: selection.fromAscii,
    );
  }

  void dispose() => hex.dispose();
}
