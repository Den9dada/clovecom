import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'lua_runtime.dart';

/// 宿主与原生 Lua 工作进程共用的长度前缀二进制帧类型。
abstract final class LuaFrameType {
  static const int jsonReq = 0x01;
  static const int jsonResp = 0x02;
  static const int sendReq = 0x10;
  static const int recvReq = 0x11;
  static const int recvResp = 0x12;
  static const int fileReadReq = 0x13;
  static const int bytesResp = 0x14;
  static const int outputWriteReq = 0x15;
  static const int errorResp = 0x16;
  static const int validateReq = 0x20;
  static const int validateResp = 0x21;
}

/// 单个完整二进制 IPC 帧：[4B payload_len][1B type][4B id][body]。
class LuaIpcFrame {
  const LuaIpcFrame({required this.type, required this.id, required this.body});

  final int type;
  final int id;
  final Uint8List body;
}

/// 二进制帧编码器：热路径直传原始字节，避免 Hex 膨胀与 JSON 转义。
abstract final class LuaBinaryCodec {
  static const int maxFramePayload = 1024 * 1024 + 65536;

  static Uint8List encodeFrame(int type, int id, List<int> body) {
    final payloadLen = 5 + body.length;
    if (payloadLen > maxFramePayload) {
      throw const LuaHostError('ResourceLimit', 'IPC 帧超过上限');
    }
    final out = Uint8List(4 + payloadLen);
    final header = ByteData.sublistView(out, 0, 9);
    header.setUint32(0, payloadLen, Endian.little);
    out[4] = type & 0xFF;
    header.setUint32(5, id, Endian.little);
    if (body.isNotEmpty) {
      out.setRange(9, out.length, body);
    }
    return out;
  }

  static Uint8List encodeJson(int type, int id, Object? value) =>
      encodeFrame(type, id, utf8.encode(jsonEncode(value)));

  static Uint8List encodeJsonReply(int id, Object? value) =>
      encodeJson(LuaFrameType.jsonResp, id, {'ok': true, 'value': value});

  static Uint8List encodeErrorReply(int id, Map<String, dynamic> detail) =>
      encodeJson(LuaFrameType.errorResp, id, detail);

  static Uint8List encodeBytesReply(int id, Uint8List bytes) =>
      encodeFrame(LuaFrameType.bytesResp, id, bytes);

  /// 接收包响应：[4B meta_json_len][meta_json_utf8][raw_packet_bytes]。
  static Uint8List encodeRecvReply(
    int id,
    Map<String, dynamic> metadata,
    Uint8List rawBytes,
  ) {
    final meta = utf8.encode(jsonEncode(metadata));
    final bodyLen = 4 + meta.length + rawBytes.length;
    final payloadLen = 5 + bodyLen;
    if (payloadLen > maxFramePayload) {
      throw const LuaHostError('ResourceLimit', 'IPC 接收帧超过上限');
    }
    final out = Uint8List(4 + payloadLen);
    final header = ByteData.sublistView(out, 0, 13);
    header.setUint32(0, payloadLen, Endian.little);
    out[4] = LuaFrameType.recvResp;
    header.setUint32(5, id, Endian.little);
    header.setUint32(9, meta.length, Endian.little);
    out.setRange(13, 13 + meta.length, meta);
    if (rawBytes.isNotEmpty) {
      out.setRange(13 + meta.length, out.length, rawBytes);
    }
    return out;
  }

  static int readInt64(Uint8List body, int offset) =>
      ByteData.sublistView(body, offset, offset + 8).getInt64(0, Endian.little);

  static int readUint32(Uint8List body, int offset) =>
      ByteData.sublistView(body, offset, offset + 4).getUint32(0, Endian.little);

  /// 流式二进制帧解码器：按长度前缀直接切帧，零 UTF-8 重复扫描。
  static Stream<LuaIpcFrame> decodeStream(Stream<List<int>> source) async* {
    var buffer = Uint8List(0);
    var offset = 0;

    await for (final chunk in source) {
      if (chunk.isEmpty) continue;
      final remaining = buffer.length - offset;
      if (remaining == 0) {
        buffer = chunk is Uint8List ? chunk : Uint8List.fromList(chunk);
        offset = 0;
      } else {
        final merged = Uint8List(remaining + chunk.length);
        merged.setRange(0, remaining, buffer, offset);
        merged.setRange(remaining, merged.length, chunk);
        buffer = merged;
        offset = 0;
      }

      while (buffer.length - offset >= 4) {
        final payloadLen = ByteData.sublistView(
          buffer,
          offset,
          offset + 4,
        ).getUint32(0, Endian.little);
        if (payloadLen < 5 || payloadLen > maxFramePayload) {
          throw const LuaHostError('ResourceLimit', '工作进程输出帧长度无效或超限');
        }
        final totalLen = 4 + payloadLen;
        if (buffer.length - offset < totalLen) break;
        final type = buffer[offset + 4];
        final id = ByteData.sublistView(
          buffer,
          offset + 5,
          offset + 9,
        ).getUint32(0, Endian.little);
        final body = Uint8List.fromList(
          Uint8List.sublistView(buffer, offset + 9, offset + totalLen),
        );
        offset += totalLen;
        yield LuaIpcFrame(type: type, id: id, body: body);
      }

      if (offset == buffer.length) {
        buffer = Uint8List(0);
        offset = 0;
      } else if (offset > 65536) {
        buffer = Uint8List.fromList(Uint8List.sublistView(buffer, offset));
        offset = 0;
      }
    }

    if (buffer.length - offset > 0) {
      throw const LuaHostError('ProtocolViolation', '工作进程输出帧被截断');
    }
  }
}
