part of 'communication_transport.dart';

typedef InterfaceResource = ({String namespace, String key, String label});
typedef InterfaceAvailability = ({bool found, String key, String? warning});

abstract class InterfaceDriver {
  const InterfaceDriver();

  String get id;
  String get transportName;
  String describe(ConnectionDefinition definition) => definition.driverId;
  LuaSource luaSource(ConnectionDefinition definition);
  Map<String, dynamic> encode(ConnectionDefinition definition);
  ConnectionDefinition decode(Map<String, dynamic> json);
  String? validate(ConnectionDefinition definition) => null;
  InterfaceResource? physicalResource(ConnectionDefinition definition) => null;
  bool autoReconnect(ConnectionDefinition definition) => false;
  Duration reconnectMaxDelay(ConnectionDefinition definition) =>
      const Duration(seconds: 30);

  /// 等待 USB 设备重新接入时的轻量就绪检测；返回 false 时继续安静等待而不发起 `open`。
  Future<bool> isReconnectReady(ConnectionDefinition definition) async => true;
  InterfaceAvailability availability(
    ConnectionDefinition definition,
    InterfaceScanResult scan,
  );
  Future<CommunicationTransport> open(
    ConnectionDefinition definition, {
    TcpConnectCancellation? cancellation,
  });
}

class InterfaceRegistry {
  const InterfaceRegistry._(this._drivers);

  factory InterfaceRegistry(Iterable<InterfaceDriver> drivers) {
    final byId = <String, InterfaceDriver>{};
    for (final driver in drivers) {
      if (byId.containsKey(driver.id)) {
        throw ArgumentError('通信驱动标识重复：${driver.id}');
      }
      byId[driver.id] = driver;
    }
    return InterfaceRegistry._(Map.unmodifiable(byId));
  }

  static const standard = InterfaceRegistry._({
    'serial': _SerialInterfaceDriver(),
    'tcpClient': _TcpClientInterfaceDriver(),
    'tcpServer': _TcpServerInterfaceDriver(),
    'udp': _UdpInterfaceDriver(),
    'rtt': _RttInterfaceDriver(),
  });

  final Map<String, InterfaceDriver> _drivers;

  InterfaceRegistry withDrivers(Iterable<InterfaceDriver> drivers) =>
      InterfaceRegistry([..._drivers.values, ...drivers]);

  InterfaceDriver driver(String id) =>
      _drivers[id] ?? (throw FormatException('未知的通信驱动：$id'));

  String describe(ConnectionDefinition definition) =>
      driver(definition.driverId).describe(definition);

  Map<String, dynamic> encode(ConnectionDefinition definition) => {
    ...driver(definition.driverId).encode(definition),
    'id': definition.id,
    'name': definition.name,
    'kind': definition.driverId,
  };

  ConnectionDefinition decode(Map<String, dynamic> json) {
    final id = json['kind'];
    if (id is! String) throw const FormatException('缺少通信驱动标识');
    final definition = driver(id).decode(json);
    if (definition.driverId != id) {
      throw FormatException('配置与通信驱动不一致：$id');
    }
    return definition;
  }

  Future<CommunicationTransport> open(
    ConnectionDefinition definition, {
    TcpConnectCancellation? cancellation,
  }) async {
    final selected = driver(definition.driverId);
    final error = selected.validate(definition);
    if (error != null) throw ArgumentError(error);
    return selected.open(definition, cancellation: cancellation);
  }
}

class _SerialInterfaceDriver extends InterfaceDriver {
  const _SerialInterfaceDriver();

  @override
  String get id => 'serial';

  @override
  String get transportName => 'serial';

  @override
  String describe(ConnectionDefinition definition) {
    final s = definition.serial!;
    const parityShort = ['N', 'O', 'E', 'M', 'S'];
    final pChar = (s.parity >= 0 && s.parity < parityShort.length)
        ? parityShort[s.parity]
        : 'N';
    final flow = s.flowControl == 'none' ? '' : ' ${s.flowControl}';
    return '${s.baudRate} ${s.dataBits}$pChar${s.stopBits}$flow';
  }

  @override
  Map<String, dynamic> encode(ConnectionDefinition definition) => {
    'serial': definition.serial!.toJson(),
  };

  @override
  ConnectionDefinition decode(Map<String, dynamic> json) {
    final serial = Map<String, dynamic>.from(json['serial'] as Map);
    return ConnectionDefinition.forSerial(
      id: json['id'] as String,
      name: json['name'] as String,
      params: SerialInterfaceParams.fromJson(serial),
    );
  }

  @override
  LuaSource luaSource(ConnectionDefinition definition) {
    final params = definition.serial!;
    return LuaSource(
      id: definition.id,
      transport: transportName,
      revision: jsonEncode(params.toJson()),
      interface: {
        'serial_port': params.serialPort,
        'baud_rate': params.baudRate,
        'data_bits': params.dataBits,
        'stop_bits': params.stopBits,
        'parity': const ['none', 'odd', 'even', 'mark', 'space'][params.parity],
        'flow_control': params.flowControl,
      },
    );
  }

  @override
  InterfaceResource physicalResource(ConnectionDefinition definition) {
    final key = definition.serial!.serialPort.toUpperCase();
    return (namespace: id, key: key, label: '串口 $key');
  }

  @override
  InterfaceAvailability availability(
    ConnectionDefinition definition,
    InterfaceScanResult scan,
  ) {
    final resource = physicalResource(definition);
    return (
      key: resource.key,
      found: scan.serialPorts.any(
        (port) => port.portName.toUpperCase() == resource.key,
      ),
      warning: scan.serialWarning,
    );
  }

  @override
  Future<CommunicationTransport> open(
    ConnectionDefinition definition, {
    TcpConnectCancellation? cancellation,
  }) => Win32SerialTransport.open(definition.serial!);
}

abstract class _NetworkInterfaceDriver extends InterfaceDriver {
  const _NetworkInterfaceDriver();

  InterfaceProtocol get protocol;
  @override
  String get id => protocol.name;

  String localAddress(ConnectionDefinition definition);
  int localPort(ConnectionDefinition definition);
  void validateStoredTarget(Map<String, dynamic> active) {}

  @override
  Map<String, dynamic> encode(ConnectionDefinition definition) => {
    'tcpClient': definition.tcpClient.toJson(),
    'tcpServer': definition.tcpServer.toJson(),
    'udp': definition.udp.toJson(),
  };

  @override
  ConnectionDefinition decode(Map<String, dynamic> json) {
    Map<String, dynamic> prefs(String key) =>
        Map<String, dynamic>.from(json[key] as Map? ?? {});
    final active = prefs(id);
    if (active['nicKey'] is! String ||
        active['localPort'] is! int ||
        !isValidLocalPort(active['localPort'] as int)) {
      throw const FormatException('缺少有效的本地接口配置');
    }
    validateStoredTarget(active);
    final definition = ConnectionDefinition.network(
      id: json['id'] as String,
      name: json['name'] as String,
      protocol: protocol,
      tcpClient: TcpClientPrefs.fromJson(prefs('tcpClient')),
      tcpServer: TcpServerPrefs.fromJson(prefs('tcpServer')),
      udp: UdpPrefs.fromJson(prefs('udp')),
    );
    final error = validate(definition);
    if (error != null) throw FormatException(error);
    return definition;
  }

  @override
  InterfaceAvailability availability(
    ConnectionDefinition definition,
    InterfaceScanResult scan,
  ) {
    final key = localAddress(definition);
    return (
      key: key,
      found:
          key.isEmpty ||
          key == '0.0.0.0' ||
          key.startsWith('127.') ||
          scan.containsNic(key),
      warning: scan.nicWarning,
    );
  }

  @override
  String? validate(ConnectionDefinition definition) =>
      isValidLocalPort(localPort(definition)) ? null : '本地端口无效';

  String endpoint(ConnectionDefinition definition, int port) {
    final address = localAddress(definition);
    return '${address.isEmpty ? '0.0.0.0' : address}:$port';
  }
}

class _TcpClientInterfaceDriver extends _NetworkInterfaceDriver {
  const _TcpClientInterfaceDriver();

  @override
  InterfaceProtocol get protocol => InterfaceProtocol.tcpClient;
  @override
  String get transportName => 'tcp';
  @override
  String describe(ConnectionDefinition definition) =>
      'tcp ${definition.tcpClient.remoteHost}:${definition.tcpClient.remotePort}'
      '${definition.tcpClient.autoReconnect ? ' [auto-reconnect]' : ''}';
  @override
  LuaSource luaSource(ConnectionDefinition definition) {
    final prefs = definition.tcpClient;
    return LuaSource.fromLegacy(
      ConnectionConfig(
        id: definition.id,
        name: definition.name,
        kind: TransportKind.tcp,
        host: prefs.remoteHost.trim().isEmpty
            ? '127.0.0.1'
            : prefs.remoteHost.trim(),
        port: prefs.remotePort > 0 ? prefs.remotePort : 9000,
        autoReconnect: prefs.autoReconnect,
      ),
    );
  }

  @override
  String localAddress(ConnectionDefinition definition) =>
      definition.tcpClient.nicKey;
  @override
  int localPort(ConnectionDefinition definition) =>
      definition.tcpClient.localPort;
  @override
  bool autoReconnect(ConnectionDefinition definition) =>
      definition.tcpClient.autoReconnect;
  @override
  void validateStoredTarget(Map<String, dynamic> active) {
    if (active['remoteHost'] is! String || active['remotePort'] is! int) {
      throw const FormatException('缺少 TCP 客户端目标');
    }
  }

  @override
  String? validate(ConnectionDefinition definition) =>
      super.validate(definition) ??
      (definition.tcpClient.hasValidTarget ? null : 'TCP客户端需要有效的远端地址与端口');
  @override
  Future<CommunicationTransport> open(
    ConnectionDefinition definition, {
    TcpConnectCancellation? cancellation,
  }) => TcpClientTransport.connect(
    definition.tcpClient,
    cancellation: cancellation,
  );
}

class _TcpServerInterfaceDriver extends _NetworkInterfaceDriver {
  const _TcpServerInterfaceDriver();

  @override
  InterfaceProtocol get protocol => InterfaceProtocol.tcpServer;
  @override
  String get transportName => 'tcp';
  @override
  String describe(ConnectionDefinition definition) =>
      'tcp-server ${definition.tcpServer.nicKey.isEmpty ? '*' : definition.tcpServer.nicKey}:${definition.tcpServer.localPort}';
  @override
  LuaSource luaSource(ConnectionDefinition definition) {
    final prefs = definition.tcpServer;
    return LuaSource.fromLegacy(
      ConnectionConfig(
        id: definition.id,
        name: definition.name,
        kind: TransportKind.tcp,
        host: prefs.nicKey.trim().isEmpty ? '0.0.0.0' : prefs.nicKey.trim(),
        port: prefs.localPort > 0 ? prefs.localPort : 9000,
        autoReconnect: false,
      ),
    );
  }

  @override
  String localAddress(ConnectionDefinition definition) =>
      definition.tcpServer.nicKey;
  @override
  int localPort(ConnectionDefinition definition) =>
      definition.tcpServer.localPort;
  @override
  Future<CommunicationTransport> open(
    ConnectionDefinition definition, {
    TcpConnectCancellation? cancellation,
  }) async {
    final transport = await TcpServerTransport.listen(definition.tcpServer);
    return transport;
  }
}

class _UdpInterfaceDriver extends _NetworkInterfaceDriver {
  const _UdpInterfaceDriver();

  @override
  InterfaceProtocol get protocol => InterfaceProtocol.udp;
  @override
  String get transportName => 'udp';
  @override
  String describe(ConnectionDefinition definition) =>
      'udp(${definition.udp.mode.name}) ${definition.udp.targetHost}:${definition.udp.targetPort}';
  @override
  LuaSource luaSource(ConnectionDefinition definition) {
    final prefs = definition.udp;
    final target = prefs.targetHost.trim();
    return LuaSource.fromLegacy(
      ConnectionConfig(
        id: definition.id,
        name: definition.name,
        kind: TransportKind.udp,
        host: prefs.nicKey.trim().isEmpty ? '0.0.0.0' : prefs.nicKey.trim(),
        port: prefs.localPort,
        remoteHost: target.isEmpty ? null : target,
        remotePort: target.isEmpty
            ? null
            : (prefs.targetPort > 0 ? prefs.targetPort : 9000),
        autoReconnect: false,
      ),
    );
  }

  @override
  String localAddress(ConnectionDefinition definition) => definition.udp.nicKey;
  @override
  int localPort(ConnectionDefinition definition) => definition.udp.localPort;
  @override
  void validateStoredTarget(Map<String, dynamic> active) {
    if (active['mode'] is! String ||
        active['unicastHost'] is! String ||
        active['unicastPort'] is! int ||
        active['broadcastHost'] is! String ||
        active['broadcastPort'] is! int) {
      throw const FormatException('缺少 UDP 目标配置');
    }
  }

  @override
  String? validate(ConnectionDefinition definition) =>
      super.validate(definition) ??
      (definition.udp.hasValidTarget
          ? null
          : definition.udp.mode == UdpMode.broadcast
          ? 'UDP 广播需要有效的目的地址与端口（切换广播模式将自动填入）'
          : 'UDP 单播需要有效的目的地址与端口');
  @override
  Future<CommunicationTransport> open(
    ConnectionDefinition definition, {
    TcpConnectCancellation? cancellation,
  }) async {
    if (Platform.isWindows) {
      return WindowsUdpTransport.open(definition.udp);
    }
    return UdpTransport.open(definition.udp);
  }
}

class _RttInterfaceDriver extends InterfaceDriver {
  const _RttInterfaceDriver();

  @override
  String get id => 'rtt';

  @override
  String get transportName => 'rtt';

  @override
  String describe(ConnectionDefinition definition) {
    final r = definition.rtt!;
    return switch (r.backend) {
      RttBackendKind.jlinkDll =>
        'jlink ${r.targetDevice} (${r.debugInterface.label} ${r.speedKhz} kHz)',
      RttBackendKind.probeRs =>
        'probe-rs ${r.targetDevice} (${r.debugInterface.label} ${r.speedKhz} kHz)',
      RttBackendKind.tcpServer =>
        'tcp ${r.tcpHost}:${r.tcpPort}'
            '${r.autoReconnect ? ' [auto-reconnect]' : ''}',
    };
  }

  @override
  Map<String, dynamic> encode(ConnectionDefinition definition) => {
    'rtt': definition.rtt!.toJson(),
  };

  @override
  ConnectionDefinition decode(Map<String, dynamic> json) {
    final raw = json['rtt'];
    if (raw is! Map) throw const FormatException('缺少 RTT 接口配置');
    return ConnectionDefinition.forRtt(
      id: json['id'] as String,
      name: json['name'] as String,
      params: RttInterfaceParams.fromJson(Map<String, dynamic>.from(raw)),
    );
  }

  @override
  LuaSource luaSource(ConnectionDefinition definition) {
    final params = definition.rtt!;
    return LuaSource(
      id: definition.id,
      transport: transportName,
      revision: jsonEncode(params.toJson()),
      interface: {
        'backend': params.backend.name,
        'target_device': params.targetDevice,
        'debug_interface': params.debugInterface.name,
        'speed_khz': params.speedKhz,
        'tcp_host': params.tcpHost,
        'tcp_port': params.tcpPort,
        'up_channel': params.upChannel,
        'down_channel': params.downChannel,
      },
    );
  }

  @override
  String? validate(ConnectionDefinition definition) => definition.rtt?.validate();

  @override
  InterfaceResource? physicalResource(ConnectionDefinition definition) {
    final params = definition.rtt;
    if (params == null) return null;
    if (params.backend == RttBackendKind.tcpServer) {
      return null;
    }
    final serial = params.probeSerial.trim();
    final key = serial.isNotEmpty
        ? '${params.backend.name}:$serial'
        : '${params.backend.name}:default';
    return (
      namespace: 'rtt_probe',
      key: key,
      label: params.summaryLabel,
    );
  }

  @override
  bool autoReconnect(ConnectionDefinition definition) {
    final params = definition.rtt;
    return params != null && params.autoReconnect;
  }

  @override
  Duration reconnectMaxDelay(ConnectionDefinition definition) =>
      const Duration(seconds: 2);

  @override
  Future<bool> isReconnectReady(ConnectionDefinition definition) {
    final params = definition.rtt;
    if (params == null) return Future.value(false);
    return checkRttUsbProbePresent(params);
  }

  @override
  InterfaceAvailability availability(
    ConnectionDefinition definition,
    InterfaceScanResult scan,
  ) {
    final params = definition.rtt;
    if (params == null) {
      return (found: false, key: '', warning: '缺少 RTT 参数');
    }
    return switch (params.backend) {
      RttBackendKind.tcpServer => (
        found: true,
        key: '${params.tcpHost.trim()}:${params.tcpPort}',
        warning: null,
      ),
      RttBackendKind.jlinkDll => (
        found: params.jlinkDllPath.trim().isNotEmpty || scan.rtt.hasJlinkDll,
        key: params.jlinkDllPath.trim().isNotEmpty
            ? params.jlinkDllPath.trim()
            : (scan.rtt.jlinkDllPath ?? 'JLink_x64.dll'),
        warning: params.jlinkDllPath.trim().isNotEmpty
            ? null
            : scan.rtt.warning,
      ),
      RttBackendKind.probeRs => (
        found: scan.rtt.hasProbeRs,
        key: scan.rtt.probeRsExePath ?? 'clovecom_rtt_probe.exe',
        warning: scan.rtt.hasProbeRs
            ? null
            : '未检测到 probe-rs Sidecar（clovecom_rtt_probe.exe）',
      ),
    };
  }

  @override
  Future<CommunicationTransport> open(
    ConnectionDefinition definition, {
    TcpConnectCancellation? cancellation,
  }) => RttSessionTransport.open(definition.rtt!, cancellation: cancellation);
}
