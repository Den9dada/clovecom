import 'dart:typed_data';

import '../../../shared/transport/recording.dart' show TransportInput;
import 'serial/serial_write_result.dart';

class CommunicationTransportState {
  const CommunicationTransportState({
    required this.writable,
    this.listening = false,
    this.closed = false,
    this.peer,
    this.detail,
    this.error,
  });

  final bool writable;
  final bool listening;
  final bool closed;
  final String? peer;
  final String? error;
  final String? detail;
}

/// 真实传输缝（seam）。适配器持底层句柄；应用内核持适配器，页面不取得它。
abstract interface class CommunicationTransport {
  CommunicationTransportState get state;
  Stream<TransportInput> get incoming;
  Stream<CommunicationTransportState> get states;
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs);
  Future<void> close();
}

/// 可选取消能力；Future 仅在调用时那笔写的原生 I/O 结束后完成。
abstract interface class CancellableCommunicationTransport {
  Future<void> cancelWrite();
}

/// 可选运行时控制能力（如串口 RTS/DTR 与 CTS/DSR/RI/CD 状态查询）。
abstract interface class RuntimeControlCommunicationTransport {
  Map<String, dynamic> get runtimeSchema;
  Future<Map<String, dynamic>> readRuntime();
  Future<Map<String, dynamic>> writeRuntime(Map<String, dynamic> patch);
}
