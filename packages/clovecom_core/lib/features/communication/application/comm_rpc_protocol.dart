import '../../../shared/transport/connection_definition.dart';

/// 独立无头 CLI 守护进程状态文件名（位于共享数据目录根部）。
const String daemonStateFileName = '.clovecom-cli-daemon.json';

/// 运行中 CloveCOM GUI 本地 RPC 宿主状态文件名（位于共享数据目录根部）。
const String guiRpcStateFileName = '.clovecom-gui-rpc.json';

/// 本地 Loopback RPC 宿主运行模式。
enum CommRpcHostMode {
  /// CLI 按需拉起的独立无头守护进程。
  daemon,

  /// 挂载在运行中 CloveCOM GUI 内的共享通信宿主。
  gui,
}

/// 守护进程 / GUI 宿主中单条活跃连接的摘要快照。
class DaemonConnectionSummary {
  const DaemonConnectionSummary({
    required this.alias,
    required this.connectionId,
    required this.target,
    required this.driverId,
    required this.paramsSummary,
    required this.phase,
    required this.connected,
    required this.txBytes,
    required this.rxBytes,
    required this.connectedAt,
    this.serialPort,
    this.nicKey,
    this.detail,
  });

  factory DaemonConnectionSummary.fromJson(Map<String, dynamic> json) =>
      DaemonConnectionSummary(
        alias: json['alias'] as String,
        connectionId: json['connectionId'] as String,
        target: json['target'] as String,
        driverId: json['driverId'] as String,
        paramsSummary: json['paramsSummary'] as String? ?? '',
        phase: json['phase'] as String? ?? 'open',
        connected: json['connected'] as bool? ?? false,
        txBytes: (json['txBytes'] as num?)?.toInt() ?? 0,
        rxBytes: (json['rxBytes'] as num?)?.toInt() ?? 0,
        connectedAt: DateTime.parse(json['connectedAt'] as String),
        serialPort: json['serialPort'] as String?,
        nicKey: json['nicKey'] as String?,
        detail: json['detail'] as String?,
      );

  final String alias;
  final String connectionId;
  final String target;
  final String driverId;
  final String paramsSummary;
  final String phase;
  final bool connected;
  final int txBytes;
  final int rxBytes;
  final DateTime connectedAt;
  final String? serialPort;
  final String? nicKey;
  final String? detail;

  Map<String, Object?> toJson() => {
    'alias': alias,
    'connectionId': connectionId,
    'target': target,
    'driverId': driverId,
    'paramsSummary': paramsSummary,
    'phase': phase,
    'connected': connected,
    'txBytes': txBytes,
    'rxBytes': rxBytes,
    'connectedAt': connectedAt.toIso8601String(),
    if (serialPort != null) 'serialPort': serialPort,
    if (nicKey != null) 'nicKey': nicKey,
    if (detail != null) 'detail': detail,
  };
}

/// 序列化 [ConnectionDefinition] 用于 CLI 客户端与本地 RPC 宿主之间的传输。
Map<String, Object?> encodeDefinitionForDaemon(ConnectionDefinition def) {
  if (def.serial case final s?) {
    return {
      'id': def.id,
      'name': def.name,
      'kind': 'serial',
      'serial': {
        'serialPort': s.serialPort,
        'baudRate': s.baudRate,
        'dataBits': s.dataBits,
        'stopBits': s.stopBits,
        'parity': s.parity,
        'flowControl': s.flowControl,
      },
    };
  }
  return {
    'id': def.id,
    'name': def.name,
    'kind': 'network',
    'protocol': def.protocol!.name,
    'tcpClient': def.tcpClient.toJson(),
    'tcpServer': def.tcpServer.toJson(),
    'udp': def.udp.toJson(),
  };
}

ConnectionDefinition decodeDefinitionFromDaemon(Map<String, dynamic> json) {
  final id = json['id'] as String;
  final name = json['name'] as String;
  final kind = json['kind'] as String;
  if (kind == 'serial') {
    final s = Map<String, dynamic>.from(json['serial'] as Map);
    return ConnectionDefinition.forSerial(
      id: id,
      name: name,
      params: SerialInterfaceParams(
        serialPort: s['serialPort'] as String,
        baudRate: (s['baudRate'] as num?)?.toInt() ?? 115200,
        dataBits: (s['dataBits'] as num?)?.toInt() ?? 8,
        stopBits: (s['stopBits'] as num?)?.toInt() ?? 1,
        parity: (s['parity'] as num?)?.toInt() ?? 0,
        flowControl: s['flowControl'] as String? ?? 'none',
      ),
    );
  }
  final protocol = InterfaceProtocol.values.byName(json['protocol'] as String);
  return ConnectionDefinition.network(
    id: id,
    name: name,
    protocol: protocol,
    tcpClient: TcpClientPrefs.fromJson(
      Map<String, dynamic>.from(json['tcpClient'] as Map? ?? const {}),
    ),
    tcpServer: TcpServerPrefs.fromJson(
      Map<String, dynamic>.from(json['tcpServer'] as Map? ?? const {}),
    ),
    udp: UdpPrefs.fromJson(
      Map<String, dynamic>.from(json['udp'] as Map? ?? const {}),
    ),
  );
}

String describeConnectionParams(ConnectionDefinition def) {
  if (def.serial case final s?) {
    const parityShort = ['N', 'O', 'E', 'M', 'S'];
    final pChar = (s.parity >= 0 && s.parity < parityShort.length)
        ? parityShort[s.parity]
        : 'N';
    final flow = s.flowControl == 'none' ? '' : ' ${s.flowControl}';
    return '${s.baudRate} ${s.dataBits}$pChar${s.stopBits}$flow';
  }
  return switch (def.protocol) {
    InterfaceProtocol.tcpClient =>
      'tcp ${def.tcpClient.remoteHost}:${def.tcpClient.remotePort}'
          '${def.tcpClient.autoReconnect ? ' [auto-reconnect]' : ''}',
    InterfaceProtocol.tcpServer =>
      'tcp-server ${def.tcpServer.nicKey.isEmpty ? '*' : def.tcpServer.nicKey}:${def.tcpServer.localPort}',
    InterfaceProtocol.udp =>
      'udp(${def.udp.mode.name}) ${def.udp.targetHost}:${def.udp.targetPort}',
    null => def.driverId,
  };
}
