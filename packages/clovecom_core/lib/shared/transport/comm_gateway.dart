import 'dart:async';
import 'dart:typed_data';

import 'connection_definition.dart';
import 'connections.dart';
import 'recording.dart';

/// 通信连接的只读快照，供跨功能模块（如 Lua 宿主或自动化任务）查询连接状态。
class CommConnectionInfo {
  const CommConnectionInfo({
    required this.id,
    required this.name,
    required this.kind,
    required this.connected,
    required this.writable,
    this.detail,
  });

  final String id;
  final String name;
  final TransportKind kind;
  final bool connected;
  final bool writable;
  final String? detail;
}

/// 跨功能模块持有的受控通信链路租约。
///
/// 无论底层是附加既有会话还是打开临时连接，调用方结束或取消时必须调用 [release] 归还物理资源锁。
abstract interface class CommLinkLease {
  String get connectionId;
  String get holder;
  Stream<RawPacket> get inbound;
  bool get released;

  Future<void> send(Uint8List data, {int? timeoutMs});
  Future<void> release();
}

/// 接口通信模块向其他功能模块提供的标准无 UI 通信网关契约。
///
/// 通信运行时实现此接口并由应用根注入给 Lua 等消费方，确保所有物理串口与网络连接
/// 经由统一资源锁仲裁，避免跨页直接依赖和静默抢占端口。
abstract interface class CommGateway {
  /// 返回当前所有受管连接的只读状态快照。
  List<CommConnectionInfo> listConnections();

  /// 打开一条受物理资源锁仲裁的临时通信链路，停止或释放时自动关闭并归还端口。
  Future<CommLinkLease> openEphemeral(
    ConnectionDefinition definition, {
    required String holder,
  });
}
