import 'package:clovecom_core/clovecom_core.dart';

import 'exit_codes.dart';

int _ephemeralSeq = 0;

/// 解析后的 CLI 通信目标，直接持有规范 [ConnectionDefinition]。
class ResolvedTarget {
  const ResolvedTarget({
    required this.label,
    required this.definition,
    this.savedConnectionId,
  });

  final String label;
  final ConnectionDefinition definition;
  final String? savedConnectionId;
}

/// 将 CLI 目标表达式解析为 [ResolvedTarget]：
/// - `COMx` 或行内参数 `COMx@<baud>[,<5-8><N|O|E|M|S><1-2>[,<flow>]]`（如 `COM18@115200,8N1`、`COM9@9600,8E1`）→ 串口连接定义
/// - `tcp://host:port` → TCP 客户端
/// - `tcp-server://[ip]:port` → TCP 服务端
/// - `udp://host:port` → UDP 单播
/// - 其他字符串 → 从已保存通信连接中按名称或 ID 匹配
ResolvedTarget resolveCommunicationTarget(
  String rawTarget, {
  CommunicationRuntime? runtime,
  int baudRate = 115200,
  int dataBits = 8,
  int stopBits = 1,
  String parity = 'none',
  String flowControl = 'none',
  String? localIp,
  int? localPort,
  bool autoReconnect = false,
  String udpMode = 'unicast',
}) {
  final target = rawTarget.trim();
  if (target.isEmpty) {
    throw CliException('缺少通信目标', exitCode: CliExitCodes.usage, code: 'usage');
  }
  final ephemeralId =
      'cli-${DateTime.now().microsecondsSinceEpoch}-${++_ephemeralSeq}';

  // 1. 串口目标：支持裸 COMx 或行内参数 COMx@baud[,8N1[,flow]]
  final serialMatch = RegExp(
    r'^(COM\d+)(?:@(.+))?$',
    caseSensitive: false,
  ).firstMatch(target);
  if (serialMatch != null) {
    final portName = serialMatch.group(1)!.toUpperCase();
    final inlineSpec = serialMatch.group(2)?.trim();
    var effectiveBaud = baudRate;
    var effectiveDataBits = dataBits;
    var effectiveStopBits = stopBits;
    var effectiveParity = _parseParity(parity);
    var effectiveFlow = flowControl.trim().toLowerCase();

    if (inlineSpec != null && inlineSpec.isNotEmpty) {
      final parsed = _parseInlineSerialSpec(
        inlineSpec,
        defaultDataBits: effectiveDataBits,
        defaultStopBits: effectiveStopBits,
        defaultParity: effectiveParity,
        defaultFlowControl: effectiveFlow,
      );
      effectiveBaud = parsed.baudRate;
      effectiveDataBits = parsed.dataBits;
      effectiveStopBits = parsed.stopBits;
      effectiveParity = parsed.parity;
      effectiveFlow = parsed.flowControl;
    }

    return ResolvedTarget(
      label: portName,
      definition: ConnectionDefinition.forSerial(
        id: ephemeralId,
        name: portName,
        params: SerialInterfaceParams(
          serialPort: portName,
          baudRate: effectiveBaud,
          dataBits: effectiveDataBits,
          stopBits: effectiveStopBits,
          parity: effectiveParity,
          flowControl: effectiveFlow,
        ),
      ),
    );
  }

  final lower = target.toLowerCase();
  if (lower.startsWith('tcp://')) {
    final split = _splitNetworkTarget(target.substring(6));
    final parsed = _parseHostPort(split.authority, 'tcp://host:port');
    final effLocalIp = _queryString(split.query, const ['local_ip', 'local-ip', 'nic']) ?? localIp;
    final effLocalPort = _queryPort(split.query, const ['local_port', 'local-port']) ?? localPort;
    final effReconnect = _queryBool(split.query, const ['reconnect', 'auto_reconnect', 'auto-reconnect']) ?? autoReconnect;
    final label = 'tcp://${parsed.host}:${parsed.port}';
    return ResolvedTarget(
      label: label,
      definition: ConnectionDefinition.network(
        id: ephemeralId,
        name: label,
        protocol: InterfaceProtocol.tcpClient,
        tcpClient: TcpClientPrefs(
          nicKey: effLocalIp ?? NicEndpoint.kAutoNicKey,
          localPort: effLocalPort ?? 0,
          remoteHost: parsed.host,
          remotePort: parsed.port,
          autoReconnect: effReconnect,
        ),
      ),
    );
  }

  if (lower.startsWith('tcp-server://')) {
    final split = _splitNetworkTarget(target.substring(13));
    final parsed = _parseHostPort(
      split.authority,
      'tcp-server://[ip]:port',
      allowEmptyHost: true,
    );
    final effLocalIp =
        parsed.host.isNotEmpty
            ? parsed.host
            : (_queryString(split.query, const ['local_ip', 'local-ip', 'nic']) ?? localIp);
    final label = 'tcp-server://${effLocalIp ?? ''}:${parsed.port}';
    return ResolvedTarget(
      label: label,
      definition: ConnectionDefinition.network(
        id: ephemeralId,
        name: label,
        protocol: InterfaceProtocol.tcpServer,
        tcpServer: TcpServerPrefs(
          nicKey: effLocalIp ?? NicEndpoint.kAutoNicKey,
          localPort: parsed.port,
        ),
      ),
    );
  }

  if (lower.startsWith('rtt://')) {
    return _resolveRttTarget(
      target.substring(6),
      ephemeralId: ephemeralId,
      defaultAutoReconnect: autoReconnect,
    );
  }

  if (lower.startsWith('udp://')) {
    final split = _splitNetworkTarget(target.substring(6));
    final parsed = _parseHostPort(split.authority, 'udp://host:port');
    final effLocalIp = _queryString(split.query, const ['local_ip', 'local-ip', 'nic']) ?? localIp;
    final effLocalPort = _queryPort(split.query, const ['local_port', 'local-port']) ?? localPort;
    final modeRaw = (_queryString(split.query, const ['mode', 'udp_mode', 'udp-mode']) ?? udpMode).toLowerCase();
    final mode = switch (modeRaw) {
      'unicast' => UdpMode.unicast,
      'broadcast' => UdpMode.broadcast,
      _ => throw CliException(
        '不支持的 UDP 通信模式：$modeRaw（支持 unicast / broadcast）',
        exitCode: CliExitCodes.usage,
        code: 'invalid_udp_mode',
      ),
    };
    final label = 'udp://${parsed.host}:${parsed.port}';
    return ResolvedTarget(
      label: label,
      definition: ConnectionDefinition.network(
        id: ephemeralId,
        name: label,
        protocol: InterfaceProtocol.udp,
        udp: mode == UdpMode.broadcast
            ? UdpPrefs(
                nicKey: effLocalIp ?? NicEndpoint.kAutoNicKey,
                localPort: effLocalPort ?? 0,
                mode: UdpMode.broadcast,
                broadcastHost: parsed.host,
                broadcastPort: parsed.port,
              )
            : UdpPrefs(
                nicKey: effLocalIp ?? NicEndpoint.kAutoNicKey,
                localPort: effLocalPort ?? 0,
                mode: UdpMode.unicast,
                unicastHost: parsed.host,
                unicastPort: parsed.port,
              ),
      ),
    );
  }

  if (runtime != null) {
    for (final snapshot in runtime.snapshot.connections) {
      if (snapshot.id == target || snapshot.name == target) {
        return ResolvedTarget(
          label: snapshot.name,
          definition: snapshot.definition,
          savedConnectionId: snapshot.id,
        );
      }
    }
  }

  throw CliException(
    '未找到通信目标 "$target"（支持 COMx、COMx@115200,8N1、tcp://host:port、tcp-server://ip:port、udp://host:port 或已保存连接名）',
    exitCode: CliExitCodes.usage,
    code: 'target_not_found',
  );
}

({
  int baudRate,
  int dataBits,
  int stopBits,
  int parity,
  String flowControl,
}) _parseInlineSerialSpec(
  String spec, {
  required int defaultDataBits,
  required int defaultStopBits,
  required int defaultParity,
  required String defaultFlowControl,
}) {
  final parts = spec.split(',').map((e) => e.trim()).toList();
  if (parts.isEmpty || parts.length > 3 || parts.first.isEmpty) {
    throw CliException(
      '串口行内参数格式无效（示例：COM18@115200,8N1 或 COM9@9600,8E1,rts_cts）：$spec',
      exitCode: CliExitCodes.usage,
      code: 'invalid_serial_spec',
    );
  }

  final baud = int.tryParse(parts[0]);
  if (baud == null || baud <= 0) {
    throw CliException(
      '串口行内波特率无效：$spec',
      exitCode: CliExitCodes.usage,
      code: 'invalid_serial_spec',
    );
  }

  var dataBits = defaultDataBits;
  var parity = defaultParity;
  var stopBits = defaultStopBits;
  if (parts.length >= 2 && parts[1].isNotEmpty) {
    final frameMatch = RegExp(
      r'^([5678])([NOEMS])([12])$',
      caseSensitive: false,
    ).firstMatch(parts[1]);
    if (frameMatch == null) {
      throw CliException(
        '串口帧格式无效（需形如 8N1 / 8E1 / 7O2）：${parts[1]}',
        exitCode: CliExitCodes.usage,
        code: 'invalid_serial_spec',
      );
    }
    dataBits = int.parse(frameMatch.group(1)!);
    parity = _parseParity(frameMatch.group(2)!);
    stopBits = int.parse(frameMatch.group(3)!);
  }

  var flow = defaultFlowControl;
  if (parts.length >= 3 && parts[2].isNotEmpty) {
    final normalizedFlow = parts[2].toLowerCase();
    if (!const {'none', 'rts_cts', 'dtr_dsr', 'xon_xoff'}
        .contains(normalizedFlow)) {
      throw CliException(
        '不支持的流控模式：${parts[2]}（支持 none/rts_cts/dtr_dsr/xon_xoff）',
        exitCode: CliExitCodes.usage,
        code: 'invalid_serial_spec',
      );
    }
    flow = normalizedFlow;
  }

  return (
    baudRate: baud,
    dataBits: dataBits,
    stopBits: stopBits,
    parity: parity,
    flowControl: flow,
  );
}

int _parseParity(String raw) => switch (raw.trim().toLowerCase()) {
  'none' || 'n' || '0' => 0,
  'odd' || 'o' || '1' => 1,
  'even' || 'e' || '2' => 2,
  'mark' || 'm' || '3' => 3,
  'space' || 's' || '4' => 4,
  _ => throw CliException(
    '不支持的校验位：$raw（支持 none/odd/even/mark/space 或 N/O/E/M/S）',
    exitCode: CliExitCodes.usage,
    code: 'invalid_parity',
  ),
};

({String host, int port}) _parseHostPort(
  String authority,
  String example, {
  bool allowEmptyHost = false,
}) {
  final idx = authority.lastIndexOf(':');
  if (idx < 0) {
    throw CliException(
      '目标格式无效（示例：$example）：$authority',
      exitCode: CliExitCodes.usage,
      code: 'invalid_target',
    );
  }
  final host = authority.substring(0, idx).trim();
  final port = int.tryParse(authority.substring(idx + 1).trim());
  if ((!allowEmptyHost && host.isEmpty) ||
      port == null ||
      port < 0 ||
      port > 65535) {
    throw CliException(
      '主机或端口无效（示例：$example）：$authority',
      exitCode: CliExitCodes.usage,
      code: 'invalid_target',
    );
  }
  return (host: host, port: port);
}

({String authority, Map<String, String> query}) _splitNetworkTarget(
  String raw,
) {
  final qIdx = raw.indexOf('?');
  if (qIdx < 0) return (authority: raw, query: const {});
  final authority = raw.substring(0, qIdx);
  final queryStr = raw.substring(qIdx + 1);
  final query = <String, String>{};
  for (final pair in queryStr.split('&')) {
    if (pair.trim().isEmpty) continue;
    final eq = pair.indexOf('=');
    if (eq < 0) {
      query[Uri.decodeQueryComponent(pair.trim()).toLowerCase()] = '1';
    } else {
      final k = Uri.decodeQueryComponent(pair.substring(0, eq).trim()).toLowerCase();
      final v = Uri.decodeQueryComponent(pair.substring(eq + 1).trim());
      query[k] = v;
    }
  }
  return (authority: authority, query: query);
}

String? _queryString(Map<String, String> query, List<String> keys) {
  for (final k in keys) {
    final v = query[k];
    if (v != null && v.isNotEmpty) return v;
  }
  return null;
}

int? _queryPort(Map<String, String> query, List<String> keys) {
  final raw = _queryString(query, keys);
  if (raw == null) return null;
  final parsed = int.tryParse(raw);
  if (parsed == null || parsed < 0 || parsed > 65535) {
    throw CliException(
      '行内端口参数无效（需为 0..65535）：$raw',
      exitCode: CliExitCodes.usage,
      code: 'invalid_port',
    );
  }
  return parsed;
}

bool? _queryBool(Map<String, String> query, List<String> keys) {
  final raw = _queryString(query, keys);
  if (raw == null) return null;
  return switch (raw.toLowerCase()) {
    '1' || 'true' || 'yes' || 'on' => true,
    '0' || 'false' || 'no' || 'off' => false,
    _ => throw CliException(
      '行内布尔参数无效（支持 true/false/1/0）：$raw',
      exitCode: CliExitCodes.usage,
      code: 'invalid_bool',
    ),
  };
}

ResolvedTarget _resolveRttTarget(
  String rawAfterScheme, {
  required String ephemeralId,
  required bool defaultAutoReconnect,
}) {
  final split = _splitNetworkTarget(rawAfterScheme);
  final authority = split.authority.trim();
  final slash = authority.indexOf('/');
  final backendToken = (slash < 0 ? authority : authority.substring(0, slash))
      .toLowerCase();
  final rest = slash < 0 ? '' : authority.substring(slash + 1).trim();
  final cbAddr = _queryString(split.query, const ['addr', 'cb_addr']) ?? '';
  final cbMode = cbAddr.isNotEmpty
      ? RttControlBlockMode.exact
      : RttControlBlockMode.auto;

  late final String label;
  late final RttInterfaceParams params;

  if (backendToken == 'tcp') {
    final hostPort = _parseHostPort(
      rest.isEmpty ? '127.0.0.1:19021' : rest,
      'rtt://tcp/host:port',
    );
    final effReconnect =
        _queryBool(split.query, const [
          'reconnect',
          'auto_reconnect',
          'auto-reconnect',
        ]) ??
        defaultAutoReconnect;
    label = 'rtt://tcp/${hostPort.host}:${hostPort.port}';
    params = RttInterfaceParams(
      backend: RttBackendKind.tcpServer,
      tcpHost: hostPort.host,
      tcpPort: hostPort.port,
      autoReconnect: effReconnect,
      controlBlockMode: cbMode,
      controlBlockAddress: cbAddr,
    );
  } else if (backendToken == 'jlink' ||
      backendToken == 'probe-rs' ||
      backendToken == 'probers') {
    final isJlink = backendToken == 'jlink';
    if (rest.isEmpty) {
      throw CliException(
        isJlink
            ? '缺少 J-Link 目标芯片型号，格式：rtt://jlink/<device>'
            : '缺少 probe-rs 目标芯片型号，格式：rtt://probe-rs/<device>',
        exitCode: CliExitCodes.usage,
        code: 'usage',
      );
    }
    final ifaceRaw =
        (_queryString(split.query, const ['iface', 'interface']) ?? 'swd')
            .toLowerCase();
    final iface = ifaceRaw == 'jtag'
        ? RttDebugInterface.jtag
        : RttDebugInterface.swd;
    final speed =
        int.tryParse(_queryString(split.query, const ['speed']) ?? '') ?? 4000;
    final serial =
        _queryString(split.query, const ['probe', 'sn', 'serial']) ?? '';
    final hotAttach =
        _queryBool(split.query, const ['hot_attach', 'hot-attach']) ?? true;
    final dll = isJlink
        ? (_queryString(split.query, const ['dll', 'jlink_dll']) ?? '')
        : '';
    final elf = isJlink ? '' : (_queryString(split.query, const ['elf']) ?? '');
    final effectiveCbMode = elf.isNotEmpty ? RttControlBlockMode.elf : cbMode;
    label = isJlink ? 'rtt://jlink/$rest' : 'rtt://probe-rs/$rest';
    params = RttInterfaceParams(
      backend: isJlink ? RttBackendKind.jlinkDll : RttBackendKind.probeRs,
      targetDevice: rest,
      probeSerial: serial,
      debugInterface: iface,
      speedKhz: speed,
      jlinkDllPath: dll,
      hotAttach: hotAttach,
      controlBlockMode: effectiveCbMode,
      controlBlockAddress: cbAddr,
      elfPath: elf,
    );
  } else {
    throw CliException(
      '不支持的 RTT 后端：$backendToken（当前 CLI 支持 rtt://tcp/host:port、rtt://jlink/<device> 或 rtt://probe-rs/<device>）',
      exitCode: CliExitCodes.usage,
      code: 'usage',
    );
  }

  final def = ConnectionDefinition.forRtt(
    id: ephemeralId,
    name: label,
    params: params,
  );
  final invalid = InterfaceRegistry.standard.driver('rtt').validate(def);
  if (invalid != null) {
    throw CliException(invalid, exitCode: CliExitCodes.usage, code: 'usage');
  }
  return ResolvedTarget(label: label, definition: def);
}
