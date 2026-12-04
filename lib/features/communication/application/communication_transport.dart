import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../domain/serial_port_model.dart';
import 'serial/serial_byte_transport.dart';
import 'serial/serial_config_translation.dart';
import '../../../shared/transport/connections.dart';
import 'network/network_transports.dart';
import 'network/windows_udp_transport.dart';
import '../domain/interface_params.dart';
import 'network/interface_scan.dart';
import '../../../shared/transport/lua_source.dart';
import 'transport_contract.dart';
export 'transport_contract.dart';
export 'serial/serial_write_result.dart';
export 'serial/serial_byte_transport.dart'
    show
        SerialReceiveOverrun,
        SerialWorkerLoop,
        SerialWorkerRound,
        SerialWorkerTiming,
        WorkerLoopCommunicationTransport;
export 'network/network_transports.dart' show TcpConnectCancellation;
export '../../../shared/transport/recording.dart' show TransportInput;

part 'interface_driver.dart';

/// 串口配置以 src 词汇为准；网络参数不猜测 TCP 客户端/服务端模式。
class ConnectionDefinition {
  factory ConnectionDefinition.serial(ConnectionConfig config) {
    if (config.kind != TransportKind.serial) throw ArgumentError('需要串口配置');
    return ConnectionDefinition.forSerial(
      id: config.id,
      name: config.name,
      params: SerialInterfaceParams(
        serialPort: config.serialPort,
        baudRate: config.baudRate,
        dataBits: config.dataBits,
        stopBits: config.stopBits,
        parity: config.parity,
        flowControl: config.flowControl,
      ),
    );
  }

  ConnectionDefinition.forSerial({
    required this.id,
    required this.name,
    required SerialInterfaceParams params,
  }) : serial = params,
       driverId = 'serial',
       driverParameters = null,
       protocol = null,
       tcpClient = const TcpClientPrefs(),
       tcpServer = const TcpServerPrefs(),
       udp = const UdpPrefs() {
    _validateIdentity(id, name);
  }
  ConnectionDefinition.network({
    required this.id,
    required this.name,
    required InterfaceProtocol this.protocol,
    this.tcpClient = const TcpClientPrefs(),
    this.tcpServer = const TcpServerPrefs(),
    this.udp = const UdpPrefs(),
  }) : serial = null,
       driverId = protocol.name,
       driverParameters = null {
    _validateIdentity(id, name);
  }

  ConnectionDefinition.registered({
    required this.id,
    required this.name,
    required this.driverId,
    required Object parameters,
  }) : driverParameters = parameters,
       serial = null,
       protocol = null,
       tcpClient = const TcpClientPrefs(),
       tcpServer = const TcpServerPrefs(),
       udp = const UdpPrefs() {
    _validateIdentity(id, name);
    if (driverId.trim().isEmpty ||
        InterfaceRegistry.standard._drivers.containsKey(driverId)) {
      throw ArgumentError('自定义驱动标识必须独立于内置驱动');
    }
  }

  static void _validateIdentity(String id, String name) {
    if (id.trim().isEmpty || name.trim().isEmpty) {
      throw ArgumentError('连接标识及名称不能为空');
    }
  }

  final String id;
  final String name;
  final String driverId;
  final Object? driverParameters;
  final SerialInterfaceParams? serial;
  final InterfaceProtocol? protocol;
  final TcpClientPrefs tcpClient;
  final TcpServerPrefs tcpServer;
  final UdpPrefs udp;
  bool get isSerial => serial != null;
  ConnectionDefinition withIdentity({
    required String id,
    required String name,
  }) {
    if (driverParameters case final params?) {
      return ConnectionDefinition.registered(
        id: id,
        name: name,
        driverId: driverId,
        parameters: params,
      );
    }
    return serial == null
        ? ConnectionDefinition.network(
            id: id,
            name: name,
            protocol: protocol!,
            tcpClient: tcpClient,
            tcpServer: tcpServer,
            udp: udp,
          )
        : ConnectionDefinition.forSerial(id: id, name: name, params: serial!);
  }

  ConnectionDefinition withSerialParams(
    String name,
    SerialInterfaceParams params,
  ) => ConnectionDefinition.forSerial(id: id, name: name, params: params);
}

typedef CommunicationTransportFactory = Future<CommunicationTransport> Function(
  ConnectionDefinition definition,
);

SerialPortConfig serialViewConfig(SerialInterfaceParams c) => SerialPortConfig(
  portName: c.serialPort,
  baudRate: c.baudRate,
  dataBits: c.dataBits,
  stopBits: c.stopBits,
  parity: SerialConfigTranslation.parityDisplayOf(
    ['none', 'odd', 'even', 'mark', 'space'][c.parity],
  )!,
  flowControl: SerialConfigTranslation.flowDisplayOf(c.flowControl)!,
);
ConnectionConfig serialConnectionConfig(
  String id,
  SerialPortConfig c, {
  String? name,
}) => ConnectionConfig(
  id: id,
  name: name,
  kind: TransportKind.serial,
  serialPort: c.portName,
  baudRate: c.baudRate,
  dataBits: c.dataBits,
  stopBits: c.stopBits,
  parity: SerialConfigTranslation.parityIndexOf(c.parity),
  flowControl: SerialConfigTranslation.flowCodeOf(c.flowControl),
);

Future<CommunicationTransport> openCommunicationTransport(
  ConnectionDefinition d, {
  TcpConnectCancellation? cancellation,
}) => InterfaceRegistry.standard.open(d, cancellation: cancellation);
