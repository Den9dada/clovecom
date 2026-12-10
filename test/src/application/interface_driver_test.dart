import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/application/communication_transport.dart';
import 'package:clovecom_core/shared/transport/lua_source.dart';
import 'package:clovecom_core/shared/transport/connections.dart';
import 'package:clovecom_core/features/communication/domain/interface_params.dart';
import 'package:clovecom_core/features/communication/application/network/interface_scan.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/communication_store.dart';
import '../../support/communication_transports.dart';

class _TestDriver extends InterfaceDriver {
  int opens = 0;

  @override
  String get id => 'test';

  @override
  String get transportName => 'tcp';

  ConnectionDefinition definition(String id, String name, String resource) =>
      ConnectionDefinition.registered(
        id: id,
        name: name,
        driverId: this.id,
        parameters: resource,
      );

  @override
  ConnectionDefinition decode(Map<String, dynamic> json) => definition(
    json['id'] as String,
    json['name'] as String,
    json['resource'] as String,
  );

  @override
  Map<String, dynamic> encode(ConnectionDefinition definition) => {
    'resource': definition.driverParameters as String,
  };

  @override
  InterfaceResource physicalResource(ConnectionDefinition definition) => (
    namespace: id,
    key: definition.driverParameters as String,
    label: '测试资源',
  );

  @override
  InterfaceAvailability availability(
    ConnectionDefinition definition,
    InterfaceScanResult scan,
  ) => (found: true, key: physicalResource(definition).key, warning: null);

  @override
  LuaSource luaSource(ConnectionDefinition definition) => LuaSource(
    id: definition.id,
    transport: transportName,
    revision: jsonEncode(encode(definition)),
    interface: encode(definition),
  );

  @override
  Future<CommunicationTransport> open(
    ConnectionDefinition definition, {
    TcpConnectCancellation? cancellation,
  }) async {
    opens++;
    return RecordingTransport()..finish();
  }
}

void main() {
  test('UDP 驱动通过注册表打开真实回环连接并发送报文', () async {
    final peer = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(peer.close);
    final received = peer
        .where((event) => event == RawSocketEvent.read)
        .map((_) => peer.receive())
        .where((datagram) => datagram != null)
        .first
        .timeout(const Duration(seconds: 3));
    final transport = await InterfaceRegistry.standard.open(
      ConnectionDefinition.network(
        id: 'udp-loopback',
        name: 'UDP 回环',
        protocol: InterfaceProtocol.udp,
        udp: UdpPrefs(
          nicKey: '127.0.0.1',
          unicastHost: '127.0.0.1',
          unicastPort: peer.port,
        ),
      ),
    );
    addTearDown(transport.close);
    expect(transport.state.detail, startsWith('127.0.0.1:'));
    final sent = await transport.write(Uint8List.fromList([1, 2, 3]), 1000);
    expect(sent.succeeded, isTrue);
    expect((await received)?.data, [1, 2, 3]);
  });

  test('注册驱动贯穿配置读写、接口扫描、打开与资源释放', () async {
    final driver = _TestDriver();
    final registry = InterfaceRegistry.standard.withDrivers([driver]);
    final first = driver.definition('first', '第一条连接', 'physical');
    final second = first.withIdentity(id: 'second', name: '第二条连接');
    final store = MemoryStore()
      ..contents = jsonEncode({
        'version': 3,
        'connections': [registry.encode(first)],
      });
    final runtime = CommunicationRuntime(
      configurationStore: store,
      interfaceRegistry: registry,
      interfaceScanner: () async =>
          const InterfaceScanResult(serialPorts: [], nics: []),
    );
    addTearDown(runtime.dispose);
    await runtime.initialize();
    expect(runtime.connection('first').interfaceAvailable, isTrue);
    runtime.addConnection(second);
    await runtime.flushConfiguration();
    expect((jsonDecode(store.contents!) as Map)['connections'], [
      registry.encode(first),
      registry.encode(second),
    ]);
    await runtime.openConnection('first');
    await expectLater(runtime.openConnection('second'), throwsStateError);
    expect(driver.opens, 1);
    await runtime.closeConnection('first');
    await runtime.openConnection('second');
    expect(runtime.connection('second').connected, isTrue);
    expect(driver.opens, 2);
  });

  test('串口只保存当前参数，保留资源大小写规则和 UDP 的 Lua 对端', () {
    final registry = InterfaceRegistry.standard;
    final legacy = ConnectionConfig(
      id: 'serial',
      name: '串口连接',
      kind: TransportKind.serial,
      serialPort: 'com9',
      enabled: false,
      autoReconnect: false,
    );
    final encoded = registry.encode(ConnectionDefinition.serial(legacy));
    final serial = registry.decode(encoded);
    final driver = registry.driver(serial.driverId);
    expect(driver.physicalResource(serial)?.key, 'COM9');
    expect(registry.encode(serial), encoded);
    expect(encoded['serial'], {
      'serialPort': 'com9',
      'baudRate': legacy.baudRate,
      'dataBits': legacy.dataBits,
      'stopBits': legacy.stopBits,
      'parity': legacy.parity,
      'flowControl': legacy.flowControl,
    });
    expect(
      driver.luaSource(serial).interface,
      LuaSource.fromLegacy(legacy).interface,
    );

    final udp = ConnectionDefinition.network(
      id: 'udp',
      name: '广播连接',
      protocol: InterfaceProtocol.udp,
      tcpClient: const TcpClientPrefs(remoteHost: 'localhost', localPort: 1001),
      udp: const UdpPrefs(
        mode: UdpMode.broadcast,
        unicastHost: '127.0.0.1',
        unicastPort: 1002,
        broadcastHost: '255.255.255.255',
        broadcastPort: 1003,
      ),
    );
    final decoded = registry.decode(registry.encode(udp));
    expect(decoded.tcpClient.localPort, 1001);
    expect(decoded.udp.unicastPort, 1002);
    final source = registry.driver('udp').luaSource(decoded);
    expect(source.transport, 'udp');
    expect(source.remoteHost, '255.255.255.255');
    expect(source.remotePort, 1003);
  });
}
