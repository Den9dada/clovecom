import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../application/communication_sessions.dart';

const int _cpGbk = 936;
const int _cpGb18030 = 54936;

typedef _MultiByteToWideCharNative =
    ffi.Int32 Function(
      ffi.Uint32 codePage,
      ffi.Uint32 dwFlags,
      ffi.Pointer<ffi.Uint8> lpMultiByteStr,
      ffi.Int32 cbMultiByte,
      ffi.Pointer<ffi.Uint16> lpWideCharStr,
      ffi.Int32 cchWideChar,
    );

typedef _MultiByteToWideCharDart =
    int Function(
      int codePage,
      int dwFlags,
      ffi.Pointer<ffi.Uint8> lpMultiByteStr,
      int cbMultiByte,
      ffi.Pointer<ffi.Uint16> lpWideCharStr,
      int cchWideChar,
    );

_MultiByteToWideCharDart? _cachedMultiByteToWideChar;

_MultiByteToWideCharDart _multiByteToWideChar() {
  return _cachedMultiByteToWideChar ??= ffi.DynamicLibrary.open(
    'kernel32.dll',
  ).lookupFunction<_MultiByteToWideCharNative, _MultiByteToWideCharDart>(
    'MultiByteToWideChar',
  );
}

/// 按指定编码对可见行字节做懒解码。
///
/// GBK (CP936) 与 GB18030 (CP54936) 在 Windows 上直接调用原生 `kernel32.dll`
/// `MultiByteToWideChar` FFI，零内置字库体积且高性能。
String decodeSessionBytes(
  List<int> bytes, {
  required SessionTextEncoding encoding,
  int start = 0,
  int? end,
}) {
  final stop = end ?? bytes.length;
  if (start >= stop) return '';

  switch (encoding) {
    case SessionTextEncoding.utf8:
      return const Utf8Decoder(allowMalformed: true).convert(bytes, start, stop);
    case SessionTextEncoding.ascii:
      return _decodeAscii(bytes, start, stop);
    case SessionTextEncoding.gbk:
      return _decodeWindowsCodePage(bytes, start, stop, _cpGbk);
    case SessionTextEncoding.gb18030:
      return _decodeWindowsCodePage(bytes, start, stop, _cpGb18030);
  }
}

String _decodeAscii(List<int> bytes, int start, int end) {
  final len = end - start;
  final units = Uint16List(len);
  for (var i = 0; i < len; i++) {
    final b = bytes[start + i] & 0xFF;
    if ((b >= 0x20 && b <= 0x7E) || b == 0x09 || b == 0x0A || b == 0x0D) {
      units[i] = b;
    } else {
      units[i] = 0x2E; // '.'
    }
  }
  return String.fromCharCodes(units);
}

String _decodeWindowsCodePage(
  List<int> bytes,
  int start,
  int end,
  int codePage,
) {
  if (!Platform.isWindows) {
    return const Utf8Decoder(allowMalformed: true).convert(bytes, start, end);
  }
  final convert = _multiByteToWideChar();
  final len = end - start;
  final src = calloc<ffi.Uint8>(len);
  try {
    final dstView = src.asTypedList(len);
    for (var i = 0; i < len; i++) {
      dstView[i] = bytes[start + i] & 0xFF;
    }
    // Microsoft Learn 规范：CP54936 (GB18030) 的 dwFlags 必须为 0 或 MB_ERR_INVALID_CHARS
    final wideLen = convert(codePage, 0, src, len, ffi.nullptr, 0);
    if (wideLen <= 0) {
      return const Utf8Decoder(allowMalformed: true).convert(bytes, start, end);
    }
    final wideBuf = calloc<ffi.Uint16>(wideLen);
    try {
      final written = convert(codePage, 0, src, len, wideBuf, wideLen);
      if (written <= 0) return '';
      return String.fromCharCodes(wideBuf.asTypedList(written));
    } finally {
      calloc.free(wideBuf);
    }
  } finally {
    calloc.free(src);
  }
}
