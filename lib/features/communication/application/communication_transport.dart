import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../shared/transport/connection_definition.dart';
import '../../../shared/transport/connections.dart';
import 'serial/serial_byte_transport.dart';
import 'network/network_transports.dart';
import 'network/windows_udp_transport.dart';
import '../domain/interface_params.dart';
import 'network/interface_scan.dart';
import '../../../shared/transport/lua_source.dart';
import 'transport_contract.dart';
export '../../../shared/transport/connection_definition.dart'
    show ConnectionDefinition;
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

typedef CommunicationTransportFactory = Future<CommunicationTransport> Function(
  ConnectionDefinition definition,
);

Future<CommunicationTransport> openCommunicationTransport(
  ConnectionDefinition d, {
  TcpConnectCancellation? cancellation,
}) => InterfaceRegistry.standard.open(d, cancellation: cancellation);
