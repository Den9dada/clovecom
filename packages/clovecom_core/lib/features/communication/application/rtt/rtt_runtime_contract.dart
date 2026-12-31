import '../../../../shared/transport/rtt_params.dart';

/// 通道号是驱动上报的标识，上下行分别选择。无可用下行时允许只读。
typedef RttChannelSelection = ({int up, int? down});

class RttChannels {
  const RttChannels({required this.up, required this.down});

  final Set<int> up;
  final Set<int> down;

  static const fixed = RttChannels(up: {0}, down: {0});
  static const unknown = RttChannels(up: {}, down: {});

  // J-Link 的缓冲区用连续下标寻址，0 或负数不能当作存在一个通道。
  factory RttChannels.indexed(int up, int down) {
    Set<int> indices(int count) => Set.unmodifiable(
        [for (var i = 0; i < count && i <= 15; i++) i]);
    return RttChannels(up: indices(up), down: indices(down));
  }

  /// probe-rs 首次发现时含描述符，后续回执及运行时快照只含实际编号。
  factory RttChannels.fromMap(Map<String, dynamic> data) {
    Set<int> ids(Object? raw) {
      final result = <int>{};
      if (raw is List) {
        for (final item in raw) {
          final index = item is Map ? item['index'] : item;
          if (index is int && index >= 0 && index <= 15) result.add(index);
        }
      }
      return Set.unmodifiable(result.toList()..sort());
    }
    return RttChannels(up: ids(data['upChannels']), down: ids(data['downChannels']));
  }

  RttChannelSelection selection(int upChannel, int? downChannel) =>
      (up: upChannel, down: down.contains(downChannel) ? downChannel : null);
}

enum RttChannelStatus { confirmed, switching, unknown }

/// 强类型 RTT 运行时状态快照（替代跨 Seam 的 15 键弱类型 `Map<String, dynamic>`）。
///
/// 经 `toMap()` / `fromMap()` 兼容 `RuntimeControlCommunicationTransport` 契约，
/// 让 `clovecom_core` 与 Flutter UI（`RttToolbarFlyoutButton`）共享同一份编译期真相。
class RttRuntimeSnapshot {
  const RttRuntimeSnapshot({
    required this.backend,
    required this.controlBlockAddress,
    this.upChannel = 0,
    this.downChannel = 0,
    this.channels = RttChannels.unknown,
    this.channelStatus = RttChannelStatus.confirmed,
    this.supportsChannelSwitch = false,
    this.virtualTerminal,
    this.virtualTerminals = const {},
    this.activeTerminal = 0,
    this.halted = false,
    this.supportsTargetControl = false,
    this.supportsServerShare = false,
    this.supportsFlash = false,
    this.serverRunning = false,
    this.serverPort = 19021,
    this.serverClients = 0,
    this.endpoint,
    this.targetDevice,
  });

  final RttBackendKind backend;
  final String controlBlockAddress;
  final int upChannel;
  final int? downChannel;
  final RttChannels channels;
  final RttChannelStatus channelStatus;
  final bool supportsChannelSwitch;
  int get upChannelCount => channels.up.length;
  int get downChannelCount => channels.down.length;
  bool get hasUpChannel => channels.up.contains(upChannel);
  bool get hasDownChannel => channels.down.contains(downChannel);

  /// 单选兼容字段：当仅选中单个虚拟终端时为其编号，全部或多选时为 `null`。
  final int? virtualTerminal;

  /// 已选中的虚拟终端集合（空集表示接收全部虚拟终端）。
  final Set<int> virtualTerminals;

  /// 统一归一化后的虚拟终端过滤集合（兼容仅传旧 `virtualTerminal` 的构造方式）。
  Set<int> get effectiveVirtualTerminals => virtualTerminals.isNotEmpty
      ? virtualTerminals
      : (virtualTerminal != null ? {virtualTerminal!} : const <int>{});
  final int activeTerminal;
  final bool halted;
  final bool supportsTargetControl;
  final bool supportsServerShare;
  final bool supportsFlash;
  final bool serverRunning;
  final int serverPort;
  final int serverClients;
  final String? endpoint;
  final String? targetDevice;

  String get backendLabel => backend.label;

  Map<String, dynamic> toMap() {
    final sortedTerminals = effectiveVirtualTerminals.toList()..sort();
    return {
      'kind': 'rtt',
      'backend': backend.name,
      'backendLabel': backendLabel,
      'controlBlockAddress': controlBlockAddress,
      'upChannel': upChannel,
      'downChannel': downChannel,
      'upChannels': channels.up.toList(),
      'downChannels': channels.down.toList(),
      'channelStatus': channelStatus.name,
      'supportsChannelSwitch': supportsChannelSwitch,
      'upChannelCount': upChannelCount,
      'downChannelCount': downChannelCount,
      'virtualTerminal': sortedTerminals.length == 1
          ? sortedTerminals.first
          : null,
      'virtualTerminals': sortedTerminals,
      'activeTerminal': activeTerminal,
      'halted': halted,
      'supportsTargetControl': supportsTargetControl,
      'supportsServerShare': supportsServerShare,
      'supportsFlash': supportsFlash,
      'serverRunning': serverRunning,
      'serverPort': serverPort,
      'serverClients': serverClients,
      if (endpoint != null) 'endpoint': endpoint,
      if (targetDevice != null) 'targetDevice': targetDevice,
    };
  }

  factory RttRuntimeSnapshot.fromMap(
    Map<String, dynamic> map, {
    required RttInterfaceParams fallbackParams,
  }) {
    final backendName = map['backend'] as String? ?? fallbackParams.backend.name;
    final backend = RttBackendKind.values.firstWhere(
      (b) => b.name == backendName,
      orElse: () => fallbackParams.backend,
    );
    final defaultCb =
        fallbackParams.controlBlockMode == RttControlBlockMode.exact &&
                fallbackParams.controlBlockAddress.trim().isNotEmpty
            ? fallbackParams.controlBlockAddress.trim()
            : fallbackParams.controlBlockMode.label;
    final rawList = map['virtualTerminals'];
    final single = (map['virtualTerminal'] as num?)?.toInt();
    final terminals = <int>{
      if (rawList is List)
        for (final item in rawList)
          if (item is num && item.toInt() >= 0 && item.toInt() <= 15)
            item.toInt(),
      if (rawList is! List && single != null && single >= 0 && single <= 15)
        single,
    };
    return RttRuntimeSnapshot(
      backend: backend,
      controlBlockAddress:
          (map['controlBlockAddress'] as String?) ?? defaultCb,
      upChannel: (map['upChannel'] as num?)?.toInt() ?? fallbackParams.upChannel,
      downChannel: map.containsKey('downChannel')
          ? map['downChannel'] as int? : fallbackParams.downChannel,
      channels: backend == RttBackendKind.tcpServer
          ? RttChannels.fixed : RttChannels.fromMap(map),
      channelStatus: RttChannelStatus.values.firstWhere(
        (s) => s.name == map['channelStatus'],
        orElse: () => RttChannelStatus.confirmed,
      ),
      supportsChannelSwitch: map['supportsChannelSwitch'] == true,
      virtualTerminal: terminals.length == 1 ? terminals.first : null,
      virtualTerminals: Set<int>.unmodifiable(terminals),
      activeTerminal: (map['activeTerminal'] as num?)?.toInt() ?? 0,
      halted: (map['halted'] as bool?) ?? false,
      supportsTargetControl:
          (map['supportsTargetControl'] as bool?) ??
          (backend != RttBackendKind.tcpServer),
      supportsServerShare:
          (map['supportsServerShare'] as bool?) ??
          (backend != RttBackendKind.tcpServer),
      supportsFlash:
          (map['supportsFlash'] as bool?) ??
          (backend != RttBackendKind.tcpServer),
      serverRunning: (map['serverRunning'] as bool?) ?? false,
      serverPort: (map['serverPort'] as num?)?.toInt() ?? 19021,
      serverClients: (map['serverClients'] as num?)?.toInt() ?? 0,
      endpoint: map['endpoint'] as String?,
      targetDevice: map['targetDevice'] as String?,
    );
  }
}

/// 强类型 RTT 运行时控制指令。
enum RttRuntimeAction {
  reset('reset'),
  halt('halt'),
  go('go'),
  rescanCb('rescanCb'),
  startServer('startServer'),
  stopServer('stopServer'),
  flashFirmware('flashFirmware');

  const RttRuntimeAction(this.wireName);

  final String wireName;

  static RttRuntimeAction? tryParse(String? raw) {
    if (raw == null) return null;
    for (final v in values) {
      if (v.wireName == raw) return v;
    }
    return null;
  }
}

/// 强类型 RTT 运行时修改补丁。
class RttRuntimePatch {
  const RttRuntimePatch({
    this.setVirtualTerminal = false,
    this.virtualTerminal,
    this.setVirtualTerminals = false,
    this.virtualTerminals = const {},
    this.upChannel,
    this.downChannel,
    this.action,
    this.serverPort,
    this.firmwarePath,
    this.flashBaseAddress,
  });

  final bool setVirtualTerminal;
  final int? virtualTerminal;
  final bool setVirtualTerminals;
  final Set<int> virtualTerminals;
  final int? upChannel;
  final int? downChannel;
  final RttRuntimeAction? action;
  final int? serverPort;
  final String? firmwarePath;
  final String? flashBaseAddress;

  Map<String, dynamic> toMap() => {
    if (setVirtualTerminals)
      'virtualTerminals': (virtualTerminals.toList()..sort()),
    if (setVirtualTerminal) 'virtualTerminal': virtualTerminal,
    if (upChannel != null) 'upChannel': upChannel,
    if (downChannel != null) 'downChannel': downChannel,
    if (action != null) 'action': action!.wireName,
    if (serverPort != null) 'port': serverPort,
    if (firmwarePath != null) 'firmwarePath': firmwarePath,
    if (flashBaseAddress != null) 'flashBaseAddress': flashBaseAddress,
  };

  factory RttRuntimePatch.fromMap(Map<String, dynamic> map) {
    final hasList = map.containsKey('virtualTerminals');
    final rawList = map['virtualTerminals'];
    final parsedTerminals = <int>{
      if (rawList is List)
        for (final item in rawList)
          if (item is num && item.toInt() >= 0 && item.toInt() <= 15)
            item.toInt(),
    };
    return RttRuntimePatch(
      setVirtualTerminal: map.containsKey('virtualTerminal'),
      virtualTerminal: (map['virtualTerminal'] as num?)?.toInt(),
      setVirtualTerminals: hasList,
      virtualTerminals: Set<int>.unmodifiable(parsedTerminals),
      upChannel: map['upChannel'] as int?,
      downChannel: map['downChannel'] as int?,
      action: RttRuntimeAction.tryParse(map['action'] as String?),
      serverPort: (map['port'] as num?)?.toInt(),
      firmwarePath: map['firmwarePath'] as String?,
      flashBaseAddress: map['flashBaseAddress'] as String?,
    );
  }
}
