import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../shared/transport/connection_definition.dart';
import '../../../shared/transport/connections.dart';
import 'serial/serial_byte_transport.dart';
import 'network/network_transports.dart';
import 'network/windows_udp_transport.dart';
import 'network/interface_scan.dart';
import 'rtt/rtt_probe_scanner.dart';
import 'rtt/rtt_session_transport.dart';
import '../../../shared/transport/lua_source.dart';
import 'transport_contract.dart';
export '../../../shared/transport/connection_definition.dart'
    show
        ConnectionDefinition,
        RttBackendKind,
        RttControlBlockMode,
        RttDebugInterface,
        RttInterfaceParams;
export 'rtt/rtt_device_catalog.dart'
    show
        RttDeviceCatalog,
        RttDeviceCatalogResult,
        RttTargetDeviceInfo,
        decodeJlinkCoreName;
export 'rtt/rtt_runtime_contract.dart'
    show RttRuntimeAction, RttRuntimePatch, RttRuntimeSnapshot, RttChannelSelection, RttChannels, RttChannelStatus;
export 'rtt/rtt_session_transport.dart'
    show
        RttBackendActionResult,
        RttBackendAdapter,
        RttBackendInput,
        RttBackendFailure,
        RttSessionTransport;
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
