import 'dart:io';

/// 一个可选的网卡通信接口端点（本机视角）。
class NicEndpoint {
  const NicEndpoint({required this.name, required this.address});

  /// 操作系统连接名称，如 "以太网"、"WLAN"
  final String name;

  /// 本机 IPv4 单播地址
  final InternetAddress address;

  String get ip => address.address;

  /// 选择器唯一键；"自动"键见 [kAutoNicKey]
  String get key => ip;

  String get label => '$name ($ip)';

  static const String kAutoNicKey = '';
  static const String kAutoNicLabel = '自动（全部网卡）';
  static const String kLimitedBroadcast = '255.255.255.255';

  /// 受限/兜底伪条目：自动
  static NicEndpoint get auto =>
      NicEndpoint(name: kAutoNicLabel, address: InternetAddress('0.0.0.0'));
}
