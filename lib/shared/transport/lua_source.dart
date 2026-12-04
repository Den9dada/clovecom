import 'dart:convert';

import 'connections.dart';

class LuaSource {
  LuaSource({
    required this.id,
    required this.transport,
    required this.revision,
    required Map<String, Object?> interface,
    this.remoteHost,
    this.remotePort,
  }) : interface = Map.unmodifiable(interface);

  factory LuaSource.fromLegacy(ConnectionConfig config) => LuaSource(
    id: config.id,
    transport: config.kind.name,
    revision: jsonEncode(config.toJson()),
    remoteHost: config.remoteHost,
    remotePort: config.remotePort,
    interface: {
      if (config.kind == TransportKind.serial) ...{
        'serial_port': config.serialPort,
        'baud_rate': config.baudRate,
        'data_bits': config.dataBits,
        'stop_bits': config.stopBits,
        'parity': const ['none', 'odd', 'even', 'mark', 'space'][config.parity],
        'flow_control': config.flowControl,
      } else ...{
        'host': config.host,
        'port': config.port,
        if (config.remoteHost != null) 'remote_host': config.remoteHost,
        if (config.remotePort != null) 'remote_port': config.remotePort,
      },
    },
  );

  final String id;
  final String transport;
  final String revision;
  final Map<String, Object?> interface;
  final String? remoteHost;
  final int? remotePort;

  bool get datagram => transport == 'udp';

  Map<String, Object?> toJson() => {
    'source_id': id,
    'config_revision': revision,
    'kind': transport,
    'interface': interface,
  };
}
