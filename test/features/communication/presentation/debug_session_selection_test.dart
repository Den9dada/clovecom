import 'dart:typed_data';

import 'package:clovecom/features/communication/application/session_history.dart';
import 'package:clovecom/features/communication/presentation/session/debug_session_selection.dart';
import 'package:clovecom_core/shared/transport/recording.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('选区对应的记录无字节时不产生复制内容', () {
    final selection = DebugSessionSelection();
    addTearDown(selection.dispose);
    selection.hex.value = (
      sequence: 1,
      anchorByte: 0,
      focusByte: 0,
      fromAscii: false,
    );
    final packet = RawPacket.fromInput(
      TransportInput(Uint8List(0)),
      connectionId: 'udp',
      receivedAt: DateTime.utc(2026),
      epoch: 1,
      sequence: 1,
    );
    expect(selection.copyHex([SessionRecord(packet, sequence: 1)]), isNull);
  });
}
