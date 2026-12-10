// 接口通信参数模型
//
// 术语对齐 CONTEXT.md：通信接口（串口/网卡）→ 接口协议（TCP客户端/
// TCP服务端/UDP）→ UDP 通信模式（单播/广播）。
//
// 本地端口统一语义（决策 Q23）：0 = 留空、由系统自动分配；1-65535 = 手动指定。
// UDP 单播/广播的目的地址与目的端口各自独立保存，切换模式即切换字段。

import '../../../shared/transport/connection_definition.dart';
import 'serial_port_model.dart' show SerialPortConfig;

export '../../../shared/transport/connection_definition.dart'
    show
        InterfaceKind,
        InterfaceProtocol,
        NicEndpoint,
        SerialInterfaceParams,
        TcpClientPrefs,
        TcpServerPrefs,
        UdpMode,
        UdpPrefs,
        isValidLocalPort;

/// 接口通信整体偏好：上次选中的接口 + 各协议各自的参数（决策 Q14）。
class InterfacePrefs {
  InterfacePrefs({
    this.lastKind = InterfaceKind.serial,
    this.lastProtocol = InterfaceProtocol.tcpClient,
    SerialPortConfig? serial,
    TcpClientPrefs? tcpClient,
    TcpServerPrefs? tcpServer,
    UdpPrefs? udp,
  }) : serial = serial ?? SerialPortConfig(portName: ''),
       tcpClient = tcpClient ?? const TcpClientPrefs(),
       tcpServer = tcpServer ?? const TcpServerPrefs(),
       udp = udp ?? const UdpPrefs();

  final InterfaceKind lastKind;
  final InterfaceProtocol lastProtocol;
  final SerialPortConfig serial;
  final TcpClientPrefs tcpClient;
  final TcpServerPrefs tcpServer;
  final UdpPrefs udp;

  InterfacePrefs copyWith({
    InterfaceKind? lastKind,
    InterfaceProtocol? lastProtocol,
    SerialPortConfig? serial,
    TcpClientPrefs? tcpClient,
    TcpServerPrefs? tcpServer,
    UdpPrefs? udp,
  }) => InterfacePrefs(
    lastKind: lastKind ?? this.lastKind,
    lastProtocol: lastProtocol ?? this.lastProtocol,
    serial: serial ?? this.serial,
    tcpClient: tcpClient ?? this.tcpClient,
    tcpServer: tcpServer ?? this.tcpServer,
    udp: udp ?? this.udp,
  );

  Map<String, dynamic> toJson() => {
    'lastKind': lastKind.name,
    'lastProtocol': lastProtocol.name,
    'serial': {
      'portName': serial.portName,
      'portFriendlyName': serial.portFriendlyName,
      'baudRate': serial.baudRate,
      'dataBits': serial.dataBits,
      'stopBits': serial.stopBits,
      'parity': serial.parity,
      'flowControl': serial.flowControl,
    },
    'tcpClient': tcpClient.toJson(),
    'tcpServer': tcpServer.toJson(),
    'udp': udp.toJson(),
  };

  factory InterfacePrefs.fromJson(Map<String, dynamic> json) {
    final serial = json['serial'] as Map? ?? const {};
    return InterfacePrefs(
      lastKind: InterfaceKind.values.byName(
        json['lastKind'] as String? ?? 'serial',
      ),
      lastProtocol: InterfaceProtocol.values.byName(
        json['lastProtocol'] as String? ?? 'tcpClient',
      ),
      serial: SerialPortConfig(
        portName: serial['portName'] as String? ?? '',
        portFriendlyName: serial['portFriendlyName'] as String? ?? '',
        baudRate: serial['baudRate'] as int? ?? 9600,
        dataBits: serial['dataBits'] as int? ?? 8,
        stopBits: serial['stopBits'] as int? ?? 1,
        parity: serial['parity'] as String? ?? 'None',
        flowControl: serial['flowControl'] as String? ?? 'None',
      ),
      tcpClient: TcpClientPrefs.fromJson(
        (json['tcpClient'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      tcpServer: TcpServerPrefs.fromJson(
        (json['tcpServer'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      udp: UdpPrefs.fromJson(
        (json['udp'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
    );
  }
}
