/// RTT 驱动后端类别。
enum RttBackendKind {
  /// 运行时动态加载本机 SEGGER JLink_x64.dll（J-Link 用户零驱动冲突推荐）。
  jlinkDll('J-Link DLL 直连'),

  /// 开源多探针引擎（CMSIS-DAP / ST-Link / ESP-USB-JTAG / WCH-Link 等）。
  probeRs('probe-rs 多探针'),

  /// 本地 RTT Server TCP 桥接（如 J-Link 19021 / OpenOCD 9090，支持 IDE 调试共存）。
  tcpServer('本地 RTT Server (TCP)');

  const RttBackendKind(this.label);

  final String label;
}

/// 调试物理接口类型。
enum RttDebugInterface {
  swd('SWD'),
  jtag('JTAG');

  const RttDebugInterface(this.label);

  final String label;
}

/// `_SEGGER_RTT` 控制块定位方式。
enum RttControlBlockMode {
  auto('自动扫描 RAM'),
  range('指定扫描区间'),
  exact('固定地址'),
  elf('从 .elf 符号解析');

  const RttControlBlockMode(this.label);

  final String label;
}

/// 规范 RTT 通信接口参数（跨 GUI / CLI / 持久化共享）。
class RttInterfaceParams {
  /// 常规 SWD / JTAG 调试时钟速率预设（单位：kHz）。
  static const List<int> commonSpeedsKhz = <int>[
    100,
    200,
    500,
    1000,
    2000,
    4000,
    5000,
    8000,
    10000,
    12000,
    15000,
    20000,
    25000,
    50000,
  ];

  /// 格式化速率展示文案（自然单位：`500 kHz`、`4 MHz`、`50 MHz`）。
  static String formatSpeedLabel(int speedKhz) {
    if (speedKhz >= 1000 && speedKhz % 1000 == 0) {
      return '${speedKhz ~/ 1000} MHz';
    }
    return '$speedKhz kHz';
  }

  const RttInterfaceParams({
    this.backend = RttBackendKind.jlinkDll,
    this.probeSerial = '',
    this.targetDevice = '',
    this.debugInterface = RttDebugInterface.swd,
    this.speedKhz = 4000,
    this.jlinkDllPath = '',
    this.hotAttach = true,
    this.releaseProbeOnBlur = false,
    this.tcpHost = '127.0.0.1',
    this.tcpPort = 19021,
    this.autoReconnect = true,
    this.controlBlockMode = RttControlBlockMode.auto,
    this.controlBlockAddress = '',
    this.controlBlockRangeSize = '0x20000',
    this.elfPath = '',
    this.firmwarePath = '',
    this.upChannel = 0,
    this.downChannel = 0,
  });

  final RttBackendKind backend;

  /// 指定探针序列号或标识（留空时连接首个可用探针）。
  final String probeSerial;

  /// 目标芯片型号（如 `STM32F407VG` / `GD32F303RCTx`）。
  final String targetDevice;

  /// 调试接口（SWD / JTAG）。
  final RttDebugInterface debugInterface;

  /// SWD/JTAG 速率（kHz）。
  final int speedKhz;

  /// 可选手动覆盖的 `JLink_x64.dll` 绝对路径（留空则自动探测）。
  final String jlinkDllPath;

  /// 无侵入热挂接（连接时不复位目标芯片）。
  final bool hotAttach;

  /// 窗口失焦时自动释放探针句柄（供 Keil 等外部 IDE 烧录，切回窗口后自动重连）。
  final bool releaseProbeOnBlur;

  /// 本地 RTT Server TCP 主机地址。
  final String tcpHost;

  /// 本地 RTT Server TCP 端口（默认 J-Link 19021）。
  final int tcpPort;

  /// TCP 模式下断开后是否自动重连。
  final bool autoReconnect;

  /// 控制块定位模式。
  final RttControlBlockMode controlBlockMode;

  /// 固定地址或扫描起始地址（十六进制字符串，如 `0x20000000`）。
  final String controlBlockAddress;

  /// 扫描区间大小（十六进制或十进制字符串，如 `0x20000`）。
  final String controlBlockRangeSize;

  /// `.elf` 固件文件路径（当 [controlBlockMode] 为 [RttControlBlockMode.elf] 时使用）。
  final String elfPath;

  /// 内置烧录固件文件路径（支持 `.elf` / `.axf` / `.hex` / `.bin`，可留空）。
  final String firmwarePath;

  /// 默认上行通道号（Target -> Host）。
  final int upChannel;

  /// 默认下行通道号（Host -> Target）。
  final int downChannel;

  /// 校验参数合法性；合法返回 `null`，否则返回中文错误原因。
  String? validate() {
    if (upChannel < 0 || upChannel > 15) {
      return 'RTT 上行通道号须在 0 至 15 之间';
    }
    if (downChannel < 0 || downChannel > 15) {
      return 'RTT 下行通道号须在 0 至 15 之间';
    }
    switch (backend) {
      case RttBackendKind.tcpServer:
        if (tcpHost.trim().isEmpty) return '请填写 RTT Server 地址';
        if (tcpPort <= 0 || tcpPort > 65535) return 'RTT Server 端口须在 1 至 65535 之间';
      case RttBackendKind.jlinkDll:
      case RttBackendKind.probeRs:
        if (targetDevice.trim().isEmpty) return '请填写目标芯片型号（例如 STM32F407VG）';
        if (speedKhz <= 0 || speedKhz > 50000) return '调试速率须在 1 至 50000 kHz 之间';
    }
    switch (controlBlockMode) {
      case RttControlBlockMode.auto:
        break;
      case RttControlBlockMode.exact:
        if (parseAddress(controlBlockAddress) == null) {
          return '请填写有效的控制块地址（如 0x20001240）';
        }
      case RttControlBlockMode.range:
        if (parseAddress(controlBlockAddress) == null) {
          return '请填写有效的扫描起始地址（如 0x20000000）';
        }
        final size = parseAddress(controlBlockRangeSize);
        if (size == null || size <= 0) {
          return '请填写有效的扫描区间大小（如 0x20000）';
        }
      case RttControlBlockMode.elf:
        if (elfPath.trim().isEmpty) return '请选择固件 .elf 文件路径';
    }
    return null;
  }

  /// 解析十六进制（`0x...`）或十进制无符号整数地址。
  static int? parseAddress(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    if (text.startsWith('0x') || text.startsWith('0X')) {
      return int.tryParse(text.substring(2), radix: 16);
    }
    return int.tryParse(text);
  }

  /// 用于列表与自动命名的紧凑摘要。
  String get summaryLabel {
    final target = targetDevice.trim();
    return switch (backend) {
      RttBackendKind.jlinkDll => target.isEmpty ? 'J-Link RTT' : 'RTT $target',
      RttBackendKind.probeRs => target.isEmpty ? 'probe-rs RTT' : 'RTT $target',
      RttBackendKind.tcpServer => () {
        final host = tcpHost.trim();
        if (host.isEmpty || host == '127.0.0.1' || host == 'localhost') {
          return 'RTT :$tcpPort';
        }
        return tcpPort == 19021 ? 'RTT $host' : 'RTT $host:$tcpPort';
      }(),
    };
  }

  RttInterfaceParams copyWith({
    RttBackendKind? backend,
    String? probeSerial,
    String? targetDevice,
    RttDebugInterface? debugInterface,
    int? speedKhz,
    String? jlinkDllPath,
    bool? hotAttach,
    bool? releaseProbeOnBlur,
    String? tcpHost,
    int? tcpPort,
    bool? autoReconnect,
    RttControlBlockMode? controlBlockMode,
    String? controlBlockAddress,
    String? controlBlockRangeSize,
    String? elfPath,
    String? firmwarePath,
    int? upChannel,
    int? downChannel,
  }) => RttInterfaceParams(
    backend: backend ?? this.backend,
    probeSerial: probeSerial ?? this.probeSerial,
    targetDevice: targetDevice ?? this.targetDevice,
    debugInterface: debugInterface ?? this.debugInterface,
    speedKhz: speedKhz ?? this.speedKhz,
    jlinkDllPath: jlinkDllPath ?? this.jlinkDllPath,
    hotAttach: hotAttach ?? this.hotAttach,
    releaseProbeOnBlur: releaseProbeOnBlur ?? this.releaseProbeOnBlur,
    tcpHost: tcpHost ?? this.tcpHost,
    tcpPort: tcpPort ?? this.tcpPort,
    autoReconnect: autoReconnect ?? this.autoReconnect,
    controlBlockMode: controlBlockMode ?? this.controlBlockMode,
    controlBlockAddress: controlBlockAddress ?? this.controlBlockAddress,
    controlBlockRangeSize: controlBlockRangeSize ?? this.controlBlockRangeSize,
    elfPath: elfPath ?? this.elfPath,
    firmwarePath: firmwarePath ?? this.firmwarePath,
    upChannel: upChannel ?? this.upChannel,
    downChannel: downChannel ?? this.downChannel,
  );

  Map<String, dynamic> toJson() => {
    'backend': backend.name,
    'probeSerial': probeSerial,
    'targetDevice': targetDevice,
    'debugInterface': debugInterface.name,
    'speedKhz': speedKhz,
    'jlinkDllPath': jlinkDllPath,
    'hotAttach': hotAttach,
    'releaseProbeOnBlur': releaseProbeOnBlur,
    'tcpHost': tcpHost,
    'tcpPort': tcpPort,
    'autoReconnect': autoReconnect,
    'controlBlockMode': controlBlockMode.name,
    'controlBlockAddress': controlBlockAddress,
    'controlBlockRangeSize': controlBlockRangeSize,
    'elfPath': elfPath,
    'firmwarePath': firmwarePath,
    'upChannel': upChannel,
    'downChannel': downChannel,
  };

  factory RttInterfaceParams.fromJson(Map<String, dynamic> json) {
    final backendName = json['backend'] as String? ?? RttBackendKind.jlinkDll.name;
    final ifaceName = json['debugInterface'] as String? ?? RttDebugInterface.swd.name;
    final cbModeName =
        json['controlBlockMode'] as String? ?? RttControlBlockMode.auto.name;
    return RttInterfaceParams(
      backend: RttBackendKind.values.firstWhere(
        (e) => e.name == backendName,
        orElse: () => RttBackendKind.jlinkDll,
      ),
      probeSerial: json['probeSerial'] as String? ?? '',
      targetDevice: json['targetDevice'] as String? ?? '',
      debugInterface: RttDebugInterface.values.firstWhere(
        (e) => e.name == ifaceName,
        orElse: () => RttDebugInterface.swd,
      ),
      speedKhz: json['speedKhz'] as int? ?? 4000,
      jlinkDllPath: json['jlinkDllPath'] as String? ?? '',
      hotAttach: json['hotAttach'] as bool? ?? true,
      releaseProbeOnBlur: json['releaseProbeOnBlur'] as bool? ?? false,
      tcpHost: json['tcpHost'] as String? ?? '127.0.0.1',
      tcpPort: json['tcpPort'] as int? ?? 19021,
      autoReconnect: json['autoReconnect'] as bool? ?? true,
      controlBlockMode: RttControlBlockMode.values.firstWhere(
        (e) => e.name == cbModeName,
        orElse: () => RttControlBlockMode.auto,
      ),
      controlBlockAddress: json['controlBlockAddress'] as String? ?? '',
      controlBlockRangeSize: json['controlBlockRangeSize'] as String? ?? '0x20000',
      elfPath: json['elfPath'] as String? ?? '',
      firmwarePath: json['firmwarePath'] as String? ?? '',
      upChannel: json['upChannel'] as int? ?? 0,
      downChannel: json['downChannel'] as int? ?? 0,
    );
  }
}
