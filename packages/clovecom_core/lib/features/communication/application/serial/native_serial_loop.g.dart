// ignore_for_file: type=lint, unused_import, unused_element, deprecated_member_use_from_same_package
@ffi.DefaultAsset(
  'package:clovecom_core/features/communication/application/serial/native_serial_loop.g.dart',
)
library;

import 'dart:ffi' as ffi;

const int nativeSerialLoopMaxPayloadBytes = 4096;

final class CloveSerialRound extends ffi.Struct {
  @ffi.Int64()
  external int timestamp_micros;

  @ffi.Uint32()
  external int length;

  @ffi.Int32()
  external int accepted;

  @ffi.Uint32()
  external int error;

  @ffi.Uint64()
  external int draft_version;

  external ffi.Pointer<ffi.UnsignedChar> bytes;
}

final class CloveSerialLoopStatus extends ffi.Struct {
  @ffi.Int64()
  external int skipped;

  @ffi.Uint32()
  external int error;

  @ffi.Int32()
  external int done;
}

@ffi.Native<
  ffi.Pointer<ffi.Void> Function(
    ffi.Pointer<ffi.Void>,
    ffi.Pointer<ffi.UnsignedChar>,
    ffi.Uint32,
    ffi.Uint32,
    ffi.Uint32,
    ffi.Int32,
  )
>(symbol: 'CloveSerialLoopStartTimed')
external ffi.Pointer<ffi.Void> CloveSerialLoopStartTimed(
  ffi.Pointer<ffi.Void> port,
  ffi.Pointer<ffi.UnsignedChar> bytes,
  int length,
  int periodUs,
  int timeoutMs,
  int immediate,
);

@ffi.Native<
  ffi.Void Function(
    ffi.Pointer<ffi.Void>,
    ffi.Pointer<ffi.UnsignedChar>,
    ffi.Uint32,
  )
>(symbol: 'CloveSerialLoopUpdate')
external void CloveSerialLoopUpdate(
  ffi.Pointer<ffi.Void> context,
  ffi.Pointer<ffi.UnsignedChar> bytes,
  int length,
);

@ffi.Native<ffi.Pointer<ffi.Void> Function(ffi.Pointer<ffi.Void>)>(
  symbol: 'CloveSerialLoopRoundsReady',
)
external ffi.Pointer<ffi.Void> CloveSerialLoopRoundsReady(
  ffi.Pointer<ffi.Void> context,
);

@ffi.Native<
  ffi.Int32 Function(
    ffi.Pointer<ffi.Void>,
    ffi.Pointer<CloveSerialRound>,
    ffi.Int32,
    ffi.Pointer<CloveSerialLoopStatus>,
  )
>(symbol: 'CloveSerialLoopDrainShared')
external int CloveSerialLoopDrainShared(
  ffi.Pointer<ffi.Void> context,
  ffi.Pointer<CloveSerialRound> rounds,
  int limit,
  ffi.Pointer<CloveSerialLoopStatus> status,
);

@ffi.Native<ffi.Void Function(ffi.Pointer<ffi.Void>, ffi.Int32)>(
  symbol: 'CloveSerialLoopStop',
)
external void CloveSerialLoopStop(
  ffi.Pointer<ffi.Void> context,
  int cancelInFlight,
);

@ffi.Native<ffi.Void Function(ffi.Pointer<ffi.Void>)>(
  symbol: 'CloveSerialLoopRelease',
)
external void CloveSerialLoopRelease(ffi.Pointer<ffi.Void> context);
