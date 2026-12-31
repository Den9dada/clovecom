import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import '../../../../shared/platform/runtime_artifact_locator.dart';

import '../../../../shared/transport/rtt_params.dart';

const int _kHkeyCurrentUser = 0x80000001;
const int _kHkeyLocalMachine = 0x80000002;
const int _kRrfRtRegSz = 0x00000002;
const int _kErrorSuccess = 0;

/// 通过 `probe-rs` 枚举到的物理调试探针信息。
class RttProbeDevice {
  const RttProbeDevice({
    required this.identifier,
    required this.vid,
    required this.pid,
    required this.probeType,
    this.serial,
  });

  final String identifier;
  final String vid;
  final String pid;
  final String probeType;
  final String? serial;

  bool get isJlink =>
      probeType.toLowerCase().contains('jlink') ||
      identifier.toLowerCase().contains('j-link') ||
      vid.toUpperCase() == '1366';

  /// 传给 `--probe` 的唯一选择器。
  String get selector {
    final sn = serial?.trim() ?? '';
    return sn.isNotEmpty ? sn : '$vid:$pid';
  }

  String get displayLabel {
    final sn = serial?.trim() ?? '';
    final suffix = sn.isNotEmpty ? ' ($sn)' : ' ($vid:$pid)';
    return '$identifier$suffix';
  }

  factory RttProbeDevice.fromJson(Map<String, dynamic> json) => RttProbeDevice(
    identifier: json['identifier'] as String? ?? 'Unknown Probe',
    vid: json['vid'] as String? ?? '0000',
    pid: json['pid'] as String? ?? '0000',
    probeType: json['probeType'] as String? ?? 'Unknown',
    serial: json['serial'] as String?,
  );
}

/// 已发现的 RTT 调试环境与探针摘要。
class RttEnvironmentScan {
  const RttEnvironmentScan({
    this.jlinkDllPath,
    this.jlinkVersionHint,
    this.probeRsExePath,
    this.probes = const [],
    this.warning,
  });

  const RttEnvironmentScan.empty()
    : jlinkDllPath = null,
      jlinkVersionHint = null,
      probeRsExePath = null,
      probes = const [],
      warning = null;

  /// 自动探测到的 `JLink_x64.dll` 路径（未安装 SEGGER 软件包时为 `null`）。
  final String? jlinkDllPath;

  /// 目录名推断的版本提示（如 `V1016`），无则为空。
  final String? jlinkVersionHint;

  /// 自动探测到的 `probe-rs` Sidecar 可执行文件路径（`clovecom_rtt_probe.exe`）。
  final String? probeRsExePath;

  /// 通过 `probe-rs` 枚举到的本机调试探针列表。
  final List<RttProbeDevice> probes;

  final String? warning;

  bool get hasJlinkDll => jlinkDllPath != null && jlinkDllPath!.isNotEmpty;
  bool get hasProbeRs => probeRsExePath != null && probeRsExePath!.isNotEmpty;

  /// 智能推荐的默认 RTT 驱动后端：
  /// 1. 检测到非 J-Link 开源探针且 `probe-rs` 就绪 → 推荐 `probeRs`；
  /// 2. 本机存在 `JLink_x64.dll` → 推荐 `jlinkDll`（零驱动冲突）；
  /// 3. 仅有 `probe-rs` → 推荐 `probeRs`；
  /// 4. 其余情况回退为 `tcpServer`。
  RttBackendKind get recommendedBackend {
    final hasNonJlinkProbe = probes.any((p) => !p.isJlink);
    final hasJlinkProbe = probes.any((p) => p.isJlink);
    if (hasJlinkProbe && hasJlinkDll) return RttBackendKind.jlinkDll;
    if (hasNonJlinkProbe && hasProbeRs) return RttBackendKind.probeRs;
    if (hasJlinkDll) return RttBackendKind.jlinkDll;
    if (hasProbeRs) return RttBackendKind.probeRs;
    return RttBackendKind.tcpServer;
  }
}

/// 解析 `clovecom_rtt_probe.exe`（`probe-rs` Sidecar）路径。
String? resolveProbeRsSidecarPath({
  bool Function(String path)? fileExists,
  String? envOverride,
}) => RuntimeArtifactLocator.locateRttProbe(
  fileExists: fileExists,
  envOverride: envOverride,
);

/// 同步扫描本机 RTT 运行环境（`JLink_x64.dll` 与 `probe-rs` Sidecar 路径）。
RttEnvironmentScan scanRttEnvironment({
  String? overrideDllPath,
  bool Function(String path)? fileExists,
  String? Function(int rootKey, String subKey, String valueName)? readRegistry,
  List<String> Function(String dir)? listDirectories,
  String? overrideProbeRsExe,
}) {
  final exists = fileExists ?? (path) => File(path).existsSync();
  final regReader = readRegistry ?? _readWindowsRegistryString;
  final dirLister = listDirectories ?? _listChildDirectories;
  final probeRsExe = overrideProbeRsExe ??
      resolveProbeRsSidecarPath(fileExists: exists);

  final override = overrideDllPath?.trim() ?? '';
  if (override.isNotEmpty) {
    if (exists(override)) {
      return RttEnvironmentScan(
        jlinkDllPath: override,
        jlinkVersionHint: _extractVersionHint(override),
        probeRsExePath: probeRsExe,
      );
    }
    return RttEnvironmentScan(
      probeRsExePath: probeRsExe,
      warning: '指定的 JLink_x64.dll 不存在：$override',
    );
  }

  if (!Platform.isWindows) {
    return RttEnvironmentScan(probeRsExePath: probeRsExe);
  }

  final candidates = <String>[];

  // 1. 查询 Windows 注册表（HKCU / HKLM / WOW6432Node）
  const regLocations = <(int, String)>[
    (_kHkeyCurrentUser, r'Software\SEGGER\J-Link'),
    (_kHkeyLocalMachine, r'SOFTWARE\SEGGER\J-Link'),
    (_kHkeyLocalMachine, r'SOFTWARE\WOW6432Node\SEGGER\J-Link'),
  ];
  for (final (root, subKey) in regLocations) {
    final installPath = regReader(root, subKey, 'InstallPath');
    if (installPath != null && installPath.trim().isNotEmpty) {
      candidates.add(p.join(installPath.trim(), 'JLink_x64.dll'));
    }
  }

  // 2. 扫描常见安装目录 C:\Program Files\SEGGER\JLink 与 JLink_V*（按版本降序）
  const seggerRoot = r'C:\Program Files\SEGGER';
  candidates.add(p.join(seggerRoot, 'JLink', 'JLink_x64.dll'));
  final versionDirs = dirLister(seggerRoot)
      .where((d) => p.basename(d).toUpperCase().startsWith('JLINK_V'))
      .toList()
    ..sort((a, b) => p.basename(b).compareTo(p.basename(a)));
  for (final dir in versionDirs) {
    candidates.add(p.join(dir, 'JLink_x64.dll'));
  }

  for (final candidate in candidates) {
    if (exists(candidate)) {
      return RttEnvironmentScan(
        jlinkDllPath: candidate,
        jlinkVersionHint: _extractVersionHint(candidate),
        probeRsExePath: probeRsExe,
      );
    }
  }

  return RttEnvironmentScan(
    probeRsExePath: probeRsExe,
    warning: '未检测到本机 SEGGER JLink_x64.dll；可手动指定路径或改用 probe-rs / 本地 RTT Server',
  );
}

/// 异步扫描本机 RTT 运行环境，并在 `clovecom_rtt_probe.exe` 就绪时枚举物理调试探针。
Future<RttEnvironmentScan> scanRttEnvironmentAsync({
  String? overrideDllPath,
  Duration probeListTimeout = const Duration(seconds: 3),
}) async {
  final base = scanRttEnvironment(overrideDllPath: overrideDllPath);
  final exe = base.probeRsExePath;
  if (exe == null || exe.isEmpty) return base;

  try {
    final result = await Process.run(exe, const ['list-probes'])
        .timeout(probeListTimeout);
    if (result.exitCode != 0) return base;
    final raw = result.stdout.toString().trim();
    if (raw.isEmpty) return base;
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> || decoded['ok'] != true) return base;
    final list = decoded['probes'] as List? ?? const [];
    final probes = [
      for (final item in list)
        if (item is Map)
          RttProbeDevice.fromJson(Map<String, dynamic>.from(item)),
    ];
    return RttEnvironmentScan(
      jlinkDllPath: base.jlinkDllPath,
      jlinkVersionHint: base.jlinkVersionHint,
      probeRsExePath: exe,
      probes: List.unmodifiable(probes),
      warning: base.warning,
    );
  } catch (_) {
    return base;
  }
}

String? _extractVersionHint(String dllPath) {
  final parentName = p.basename(p.dirname(dllPath));
  final match = RegExp(r'JLink_(V[0-9A-Za-z]+)', caseSensitive: false)
      .firstMatch(parentName);
  return match?.group(1);
}

List<String> _listChildDirectories(String root) {
  final dir = Directory(root);
  if (!dir.existsSync()) return const [];
  try {
    return dir
        .listSync(followLinks: false)
        .whereType<Directory>()
        .map((d) => d.path)
        .toList();
  } catch (_) {
    return const [];
  }
}

typedef _RegGetValueWNative = Int32 Function(
  IntPtr hkey,
  Pointer<Utf16> lpSubKey,
  Pointer<Utf16> lpValue,
  Uint32 dwFlags,
  Pointer<Uint32> pdwType,
  Pointer<Void> pvData,
  Pointer<Uint32> pcbData,
);
typedef _RegGetValueWDart = int Function(
  int hkey,
  Pointer<Utf16> lpSubKey,
  Pointer<Utf16> lpValue,
  int dwFlags,
  Pointer<Uint32> pdwType,
  Pointer<Void> pvData,
  Pointer<Uint32> pcbData,
);

_RegGetValueWDart? _regGetValueW;

String? _readWindowsRegistryString(
  int rootKey,
  String subKey,
  String valueName,
) {
  if (!Platform.isWindows) return null;
  try {
    _regGetValueW ??= DynamicLibrary.open('advapi32.dll')
        .lookupFunction<_RegGetValueWNative, _RegGetValueWDart>('RegGetValueW');
  } catch (_) {
    return null;
  }
  final fn = _regGetValueW!;
  final lpSubKey = subKey.toNativeUtf16();
  final lpValue = valueName.toNativeUtf16();
  final pcbData = calloc<Uint32>();
  try {
    final sizeStatus = fn(
      rootKey,
      lpSubKey,
      lpValue,
      _kRrfRtRegSz,
      nullptr,
      nullptr,
      pcbData,
    );
    if (sizeStatus != _kErrorSuccess || pcbData.value <= 2) return null;
    final buf = calloc<Uint8>(pcbData.value);
    try {
      final readStatus = fn(
        rootKey,
        lpSubKey,
        lpValue,
        _kRrfRtRegSz,
        nullptr,
        buf.cast(),
        pcbData,
      );
      if (readStatus != _kErrorSuccess) return null;
      return buf.cast<Utf16>().toDartString();
    } finally {
      calloc.free(buf);
    }
  } finally {
    calloc.free(lpSubKey);
    calloc.free(lpValue);
    calloc.free(pcbData);
  }
}

/// 轻量检测当前 USB 总线上是否存在目标 RTT 调试探针（只读系统 PnP 设备树，绝不调用 JLink_x64.dll 或向内核驱动发 IOCTL）。
///
/// 用于 USB 断开后等待重新接入：未接入时返回 `false`，绝不触发无意义的连接尝试。
Future<bool> checkRttUsbProbePresent(RttInterfaceParams params) async {
  switch (params.backend) {
    case RttBackendKind.tcpServer:
      return true;
    case RttBackendKind.jlinkDll:
      if (!Platform.isWindows) return false;
      final serial = params.probeSerial.trim();
      try {
        return await Isolate.run(() => _checkJlinkUsbPresentViaPnpSync(serial));
      } catch (_) {
        return false;
      }
    case RttBackendKind.probeRs:
      // Windows 上优先走零侵入 PnP 只读查询，不打开任何 USB/HID 句柄，
      // 彻底避免在 Keil 等外部烧录工具独占 CMSIS-DAP 期间误判为物理拔出或抢占句柄。
      if (Platform.isWindows) {
        try {
          final pnpPresent = await Isolate.run(
            () => _checkProbeRsUsbPresentViaPnpSync(params.probeSerial.trim()),
          );
          if (pnpPresent) return true;
        } catch (_) {}
      }
      final scan = await scanRttEnvironmentAsync(
        probeListTimeout: const Duration(seconds: 3),
      );
      if (scan.probes.isEmpty) return false;
      final sel = params.probeSerial.trim().toLowerCase();
      if (sel.isEmpty) return true;
      return scan.probes.any((probe) {
        final sn = (probe.serial ?? '').trim().toLowerCase();
        final vidPid = '${probe.vid}:${probe.pid}'.toLowerCase();
        return sn == sel ||
            vidPid == sel ||
            '$vidPid:$sn' == sel ||
            probe.selector.toLowerCase() == sel ||
            probe.identifier.toLowerCase().contains(sel);
      });
  }
}

typedef _CmGetDeviceIdListSizeWNative =
    Uint32 Function(Pointer<Uint32> pulLen, Pointer<Utf16> pszFilter, Uint32 ulFlags);
typedef _CmGetDeviceIdListSizeWDart =
    int Function(Pointer<Uint32> pulLen, Pointer<Utf16> pszFilter, int ulFlags);
typedef _CmGetDeviceIdListWNative =
    Uint32 Function(
      Pointer<Utf16> pszFilter,
      Pointer<Uint16> buffer,
      Uint32 bufferLen,
      Uint32 ulFlags,
    );
typedef _CmGetDeviceIdListWDart =
    int Function(
      Pointer<Utf16> pszFilter,
      Pointer<Uint16> buffer,
      int bufferLen,
      int ulFlags,
    );

const int _kCrSuccess = 0;
const int _kCmGetIdListFilterEnumerator = 0x00000001;
const int _kCmGetIdListFilterPresent = 0x00000100;

/// 通用纯只读 Windows PnP 在线 USB 设备实例 ID 枚举器（基于 `cfgmgr32.dll`）。
///
/// 不加载任何探针驱动、不打开 USB/HID 句柄，彻底规避 PnP 驱动竞态与外部烧录器句柄冲突。
bool _anyPresentUsbDeviceId(bool Function(String upperId) predicate) {
  try {
    final cfgmgr = DynamicLibrary.open('cfgmgr32.dll');
    final getSize = cfgmgr
        .lookupFunction<
          _CmGetDeviceIdListSizeWNative,
          _CmGetDeviceIdListSizeWDart
        >('CM_Get_Device_ID_List_SizeW');
    final getList = cfgmgr
        .lookupFunction<_CmGetDeviceIdListWNative, _CmGetDeviceIdListWDart>(
          'CM_Get_Device_ID_ListW',
        );

    const flags = _kCmGetIdListFilterEnumerator | _kCmGetIdListFilterPresent;
    final filter = 'USB'.toNativeUtf16();
    final lenPtr = calloc<Uint32>();
    try {
      if (getSize(lenPtr, filter, flags) != _kCrSuccess) return false;
      final charLen = lenPtr.value;
      if (charLen <= 1) return false;

      final buf = calloc<Uint16>(charLen);
      try {
        if (getList(filter, buf, charLen, flags) != _kCrSuccess) return false;
        final units = buf.asTypedList(charLen);
        var start = 0;
        for (var i = 0; i < charLen; i++) {
          if (units[i] != 0) continue;
          if (i == start) break; // 双 NUL 终止
          final id = String.fromCharCodes(units, start, i).toUpperCase();
          start = i + 1;
          if (predicate(id)) return true;
        }
        return false;
      } finally {
        calloc.free(buf);
      }
    } finally {
      calloc.free(filter);
      calloc.free(lenPtr);
    }
  } catch (_) {
    return false;
  }
}

/// 纯只读查询 Windows PnP 在线 USB 设备实例 ID 列表中是否存在 SEGGER J-Link（`VID_1366`）。
bool _checkJlinkUsbPresentViaPnpSync(String targetSerial) {
  final normalizedSn = targetSerial
      .trim()
      .replaceFirst(RegExp(r'^0+'), '')
      .toUpperCase();
  return _anyPresentUsbDeviceId((id) {
    if (!id.contains('VID_1366')) return false;
    if (normalizedSn.isEmpty) return true;
    final parts = id.split(r'\');
    final instance = parts.isNotEmpty ? parts.last : id;
    final instanceTrimmed = instance.replaceFirst(RegExp(r'^0+'), '');
    return instanceTrimmed == normalizedSn || instance.contains(normalizedSn);
  });
}

/// 常见开源/商业调试探针 USB VID 列表（供无侵入 Windows PnP 在线探测使用）。
const List<String> _kKnownDebugProbeVids = [
  'VID_0D28', // ARM DAPLink / CMSIS-DAP
  'VID_C251', // Keil ULINK / CMSIS-DAP
  'VID_0483', // STMicroelectronics ST-Link
  'VID_1366', // SEGGER J-Link
  'VID_1A86', // WCH-Link / QinHeng
  'VID_2E8A', // Raspberry Pi Debug Probe / Picoprobe
  'VID_303A', // Espressif USB-JTAG
  'VID_03EB', // Atmel / Microchip CMSIS-DAP
  'VID_1FC9', // NXP MCU-Link
  'VID_0451', // TI XDS / LaunchPad
  'VID_1915', // Nordic
  'VID_0403', // FTDI JTAG
];

/// 纯只读查询 Windows PnP 在线 USB 设备列表中是否存在匹配的 probe-rs 调试探针。
bool _checkProbeRsUsbPresentViaPnpSync(String selector) {
  final rawSel = selector.trim().toUpperCase();
  String? targetVidPid;
  String? targetSn;
  final vpMatch = RegExp(
    r'^([0-9A-F]{4}):([0-9A-F]{4})(?::(.+))?$',
  ).firstMatch(rawSel);
  if (vpMatch != null) {
    targetVidPid = 'VID_${vpMatch.group(1)}&PID_${vpMatch.group(2)}';
    targetSn = vpMatch.group(3)?.trim();
  } else if (rawSel.isNotEmpty) {
    targetSn = rawSel;
  }
  return _anyPresentUsbDeviceId((id) {
    if (targetVidPid != null) {
      if (!id.contains(targetVidPid)) return false;
      return targetSn == null || targetSn.isEmpty || id.contains(targetSn);
    }
    if (targetSn != null && targetSn.isNotEmpty) {
      return id.contains(targetSn);
    }
    return _kKnownDebugProbeVids.any(id.contains);
  });
}
