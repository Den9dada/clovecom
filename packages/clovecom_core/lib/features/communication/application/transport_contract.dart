import 'dart:typed_data';

import '../../../shared/transport/recording.dart' show TransportInput;
import 'serial/serial_write_result.dart';

/// 传输链路断连分类语义。
enum TransportDisconnectKind {
  /// 常规断开（沿用驱动 `autoReconnect` 策略）。
  normal,

  /// 目标芯片瞬时中断（如烧录抢占、擦写或芯片复位），默认无条件自动重连。
  transientTarget,

  /// USB 调试探针物理拔出；仅在启用自动重连且检测到 USB 重新接入后才发起重连。
  usbRemoved,
}

class CommunicationTransportState {
  const CommunicationTransportState({
    required this.writable,
    this.listening = false,
    this.closed = false,
    this.disconnectKind = TransportDisconnectKind.normal,
    this.peer,
    this.detail,
    this.error,
  });

  final bool writable;
  final bool listening;
  final bool closed;

  /// 断开或出错时的语义分类（用于区分常规断开、烧录/复位瞬时中断与 USB 拔出）。
  final TransportDisconnectKind disconnectKind;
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

/// 可选运行时操作日志流（如 RTT 固件烧录的实时进度与阶段日志）。
abstract interface class RuntimeLogCommunicationTransport {
  Stream<String> get runtimeLogs;
}
