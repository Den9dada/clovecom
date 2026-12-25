import 'dart:io';

import 'connections.dart';
import 'rtt_params.dart';
export 'rtt_params.dart';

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

/// 通信接口类别
enum InterfaceKind { serial, nic, rtt }

/// 接口协议（仅网卡接口有协议维度）
enum InterfaceProtocol { tcpClient, tcpServer, udp }

/// UDP 通信模式
enum UdpMode { unicast, broadcast }

/// 本地端口有效性：0（自动分配）或 1-65535 均合法
bool isValidLocalPort(int port) => port >= 0 && port <= 65535;

/// 规范串口参数（全链路统一使用，不再经展示字符串转译）。
class SerialInterfaceParams {
  SerialInterfaceParams({
    required this.serialPort,
    this.baudRate = 115200,
    this.dataBits = 8,
    this.stopBits = 1,
    this.parity = 0,
    this.flowControl = 'none',
  }) {
    if (serialPort.isEmpty ||
        baudRate <= 0 ||
        !const [5, 6, 7, 8].contains(dataBits) ||
        !const [1, 2].contains(stopBits) ||
        parity < 0 ||
        parity > 4) {
      throw const FormatException('串口配置无效');
    }
    if (!const [
      'none',
      'rts_cts',
      'dtr_dsr',
      'xon_xoff',
    ].contains(flowControl)) {
      throw const FormatException('流控模式无效');
    }
  }

  static const Map<int, String> parityLabels = {
    0: 'None',
    1: 'Odd',
    2: 'Even',
    3: 'Mark',
    4: 'Space',
  };

  static const Map<String, String> flowControlLabels = {
    'none': 'None',
    'rts_cts': 'RTS/CTS',
    'dtr_dsr': 'DTR/DSR',
    'xon_xoff': 'XON/XOFF',
  };

  final String serialPort;
  final int baudRate;
  final int dataBits;
  final int stopBits;
  final int parity;
  final String flowControl;

  String get parityLabel => parityLabels[parity] ?? 'None';
  String get flowControlLabel => flowControlLabels[flowControl] ?? 'None';

  Map<String, Object> toJson() => {
    'serialPort': serialPort,
    'baudRate': baudRate,
    'dataBits': dataBits,
    'stopBits': stopBits,
    'parity': parity,
    'flowControl': flowControl,
  };

  factory SerialInterfaceParams.fromJson(Map<String, dynamic> json) =>
      SerialInterfaceParams(
        serialPort: json['serialPort'] as String,
        baudRate: json['baudRate'] as int,
        dataBits: json['dataBits'] as int,
        stopBits: json['stopBits'] as int,
        parity: json['parity'] as int,
        flowControl: json['flowControl'] as String,
      );
}

/// TCP客户端参数
class TcpClientPrefs {
  const TcpClientPrefs({
    this.nicKey = NicEndpoint.kAutoNicKey,
    this.remoteHost = '127.0.0.1',
    this.remotePort = 9000,
    this.localPort = 0,
    this.autoReconnect = false,
  });

  final String nicKey;
  final String remoteHost;
  final int remotePort;
  final int localPort;
  final bool autoReconnect;

  bool get hasValidTarget =>
      remoteHost.trim().isNotEmpty && remotePort > 0 && remotePort <= 65535;

  TcpClientPrefs copyWith({
    String? nicKey,
    String? remoteHost,
    int? remotePort,
    int? localPort,
    bool? autoReconnect,
  }) => TcpClientPrefs(
    nicKey: nicKey ?? this.nicKey,
    remoteHost: remoteHost ?? this.remoteHost,
    remotePort: remotePort ?? this.remotePort,
    localPort: localPort ?? this.localPort,
    autoReconnect: autoReconnect ?? this.autoReconnect,
  );

  Map<String, dynamic> toJson() => {
    'nicKey': nicKey,
    'remoteHost': remoteHost,
    'remotePort': remotePort,
    'localPort': localPort,
    'autoReconnect': autoReconnect,
  };

  factory TcpClientPrefs.fromJson(Map<String, dynamic> json) => TcpClientPrefs(
    nicKey: json['nicKey'] as String? ?? NicEndpoint.kAutoNicKey,
    remoteHost: json['remoteHost'] as String? ?? '127.0.0.1',
    remotePort: json['remotePort'] as int? ?? 9000,
    localPort: json['localPort'] as int? ?? 0,
    autoReconnect: json['autoReconnect'] as bool? ?? false,
  );
}

/// TCP服务端参数（单客户端语义）
class TcpServerPrefs {
  const TcpServerPrefs({
    this.nicKey = NicEndpoint.kAutoNicKey,
    this.localPort = 0,
  });

  final String nicKey;
  final int localPort;

  bool get hasValidPort => isValidLocalPort(localPort);

  TcpServerPrefs copyWith({String? nicKey, int? localPort}) => TcpServerPrefs(
    nicKey: nicKey ?? this.nicKey,
    localPort: localPort ?? this.localPort,
  );

  Map<String, dynamic> toJson() => {'nicKey': nicKey, 'localPort': localPort};

  factory TcpServerPrefs.fromJson(Map<String, dynamic> json) => TcpServerPrefs(
    nicKey: json['nicKey'] as String? ?? NicEndpoint.kAutoNicKey,
    localPort: json['localPort'] as int? ?? 0,
  );
}

/// UDP参数（含通信模式）。单播与广播各自保存目的地址与端口。
class UdpPrefs {
  const UdpPrefs({
    this.nicKey = NicEndpoint.kAutoNicKey,
    this.localPort = 0,
    this.mode = UdpMode.unicast,
    this.unicastHost = '',
    this.unicastPort = 0,
    this.broadcastHost = '',
    this.broadcastPort = 0,
  });

  final String nicKey;
  final int localPort;
  final UdpMode mode;
  final String unicastHost;
  final int unicastPort;
  final String broadcastHost;
  final int broadcastPort;

  String get targetHost =>
      mode == UdpMode.broadcast ? broadcastHost : unicastHost;

  int get targetPort => mode == UdpMode.broadcast ? broadcastPort : unicastPort;

  bool get hasValidTarget =>
      targetHost.trim().isNotEmpty && targetPort > 0 && targetPort <= 65535;

  UdpPrefs copyWith({
    String? nicKey,
    int? localPort,
    UdpMode? mode,
    String? unicastHost,
    int? unicastPort,
    String? broadcastHost,
    int? broadcastPort,
  }) => UdpPrefs(
    nicKey: nicKey ?? this.nicKey,
    localPort: localPort ?? this.localPort,
    mode: mode ?? this.mode,
    unicastHost: unicastHost ?? this.unicastHost,
    unicastPort: unicastPort ?? this.unicastPort,
    broadcastHost: broadcastHost ?? this.broadcastHost,
    broadcastPort: broadcastPort ?? this.broadcastPort,
  );

  Map<String, dynamic> toJson() => {
    'nicKey': nicKey,
    'localPort': localPort,
    'mode': mode.name,
    'unicastHost': unicastHost,
    'unicastPort': unicastPort,
    'broadcastHost': broadcastHost,
    'broadcastPort': broadcastPort,
  };

  factory UdpPrefs.fromJson(Map<String, dynamic> json) {
    final mode = UdpMode.values.byName(json['mode'] as String? ?? 'unicast');
    return UdpPrefs(
      nicKey: json['nicKey'] as String? ?? NicEndpoint.kAutoNicKey,
      localPort: json['localPort'] as int? ?? 0,
      mode: mode,
      unicastHost: json['unicastHost'] as String? ?? '',
      unicastPort: json['unicastPort'] as int? ?? 0,
      broadcastHost: json['broadcastHost'] as String? ?? '',
      broadcastPort: json['broadcastPort'] as int? ?? 0,
    );
  }
}

/// 跨功能模块共享的规范通信连接定义。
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
       rtt = null,
       driverId = 'serial',
       driverParameters = null,
       protocol = null,
       tcpClient = const TcpClientPrefs(),
       tcpServer = const TcpServerPrefs(),
       udp = const UdpPrefs() {
    _validateIdentity(id, name);
  }

  ConnectionDefinition.forRtt({
    required this.id,
    required this.name,
    required RttInterfaceParams params,
  }) : rtt = params,
       serial = null,
       driverId = 'rtt',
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
       rtt = null,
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
       rtt = null,
       protocol = null,
       tcpClient = const TcpClientPrefs(),
       tcpServer = const TcpServerPrefs(),
       udp = const UdpPrefs() {
    _validateIdentity(id, name);
    if (driverId.trim().isEmpty ||
        const {'serial', 'tcpClient', 'tcpServer', 'udp', 'rtt'}
            .contains(driverId)) {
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
  final RttInterfaceParams? rtt;
  final InterfaceProtocol? protocol;
  final TcpClientPrefs tcpClient;
  final TcpServerPrefs tcpServer;
  final UdpPrefs udp;

  bool get isSerial => serial != null;
  bool get isRtt => rtt != null;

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
    if (rtt case final rttParams?) {
      return ConnectionDefinition.forRtt(id: id, name: name, params: rttParams);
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

  ConnectionDefinition withRttParams(
    String name,
    RttInterfaceParams params,
  ) => ConnectionDefinition.forRtt(id: id, name: name, params: params);
}
