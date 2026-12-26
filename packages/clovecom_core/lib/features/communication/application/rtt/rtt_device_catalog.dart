import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import '../../../../shared/transport/rtt_params.dart';
import 'rtt_probe_scanner.dart';

/// 单个 RTT 目标芯片条目（统一适配 J-Link DLL 与 probe-rs 芯片库）。
class RttTargetDeviceInfo {
  const RttTargetDeviceInfo({
    required this.manufacturer,
    required this.name,
    required this.core,
    this.flashBytes = 0,
    this.ramBytes = 0,
  });

  final String manufacturer;
  final String name;
  final String core;
  final int flashBytes;
  final int ramBytes;

  String get flashLabel => formatMemorySize(flashBytes);

  String get ramLabel => formatMemorySize(ramBytes);

  static String formatMemorySize(int bytes) {
    if (bytes <= 0) return '-';
    if (bytes >= 1024 * 1024 && bytes % (1024 * 1024) == 0) {
      return '${bytes ~/ (1024 * 1024)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).round()} KB';
    }
    return '$bytes B';
  }
}

/// 芯片库加载结果。
class RttDeviceCatalogResult {
  const RttDeviceCatalogResult({
    required this.devices,
    required this.sourceLabel,
    this.error,
  });

  final List<RttTargetDeviceInfo> devices;
  final String sourceLabel;
  final String? error;
}

/// RTT 目标芯片目录深模块：
/// - J-Link DLL 模式：通过后台 Isolate 调用 `JLINKARM_DEVICE_GetInfo` 枚举本机官方芯片库；
/// - probe-rs 模式：调用 `clovecom_rtt_probe.exe list-chips` 枚举内建芯片库；
/// - 进程级缓存：按 `(backend, resolvedPath)` 缓存结果，二次打开秒级响应。
abstract final class RttDeviceCatalog {
  static final Map<String, List<RttTargetDeviceInfo>> _cache = {};

  /// 清空内存缓存（测试或刷新时调用）。
  static void clearCache() => _cache.clear();

  /// 按当前后端加载目标芯片列表。
  static Future<RttDeviceCatalogResult> load({
    required RttBackendKind backend,
    String? jlinkDllPath,
    String? probeRsExePath,
    bool forceRefresh = false,
  }) async {
    return switch (backend) {
      RttBackendKind.jlinkDll => _loadJlinkDevices(
        overrideDllPath: jlinkDllPath,
        forceRefresh: forceRefresh,
      ),
      RttBackendKind.probeRs => _loadProbeRsDevices(
        overrideExePath: probeRsExePath,
        forceRefresh: forceRefresh,
      ),
      RttBackendKind.tcpServer => const RttDeviceCatalogResult(
        devices: [],
        sourceLabel: 'TCP Server',
        error: 'TCP Server 模式由外部调试器指定目标芯片，无需选择芯片型号',
      ),
    };
  }

  static Future<RttDeviceCatalogResult> _loadJlinkDevices({
    String? overrideDllPath,
    bool forceRefresh = false,
  }) async {
    if (!Platform.isWindows) {
      return const RttDeviceCatalogResult(
        devices: [],
        sourceLabel: 'J-Link DLL',
        error: 'J-Link DLL 芯片库枚举目前仅支持 Windows 平台',
      );
    }
    final scan = scanRttEnvironment(overrideDllPath: overrideDllPath);
    final dllPath = scan.jlinkDllPath;
    if (dllPath == null || dllPath.isEmpty) {
      return RttDeviceCatalogResult(
        devices: const [],
        sourceLabel: 'J-Link DLL',
        error: scan.warning ?? '未探测到本机 JLink_x64.dll，请先安装 SEGGER J-Link 或指定路径',
      );
    }
    final cacheKey = 'jlink:${dllPath.toLowerCase()}';
    if (!forceRefresh && _cache.containsKey(cacheKey)) {
      return RttDeviceCatalogResult(
        devices: _cache[cacheKey]!,
        sourceLabel: 'J-Link DLL${scan.jlinkVersionHint != null ? ' ${scan.jlinkVersionHint}' : ''}',
      );
    }
    try {
      final rawList = await Isolate.run(() => _enumerateJlinkDevicesInIsolate(dllPath));
      final devices = List<RttTargetDeviceInfo>.unmodifiable([
        for (final row in rawList)
          RttTargetDeviceInfo(
            manufacturer: row.$1,
            name: row.$2,
            core: row.$3,
            flashBytes: row.$4,
            ramBytes: row.$5,
          ),
      ]);
      _cache[cacheKey] = devices;
      return RttDeviceCatalogResult(
        devices: devices,
        sourceLabel: 'J-Link DLL${scan.jlinkVersionHint != null ? ' ${scan.jlinkVersionHint}' : ''}',
      );
    } catch (error) {
      return RttDeviceCatalogResult(
        devices: const [],
        sourceLabel: 'J-Link DLL',
        error: '读取 J-Link 芯片库失败：$error',
      );
    }
  }

  static Future<RttDeviceCatalogResult> _loadProbeRsDevices({
    String? overrideExePath,
    bool forceRefresh = false,
  }) async {
    final exePath = overrideExePath?.trim().isNotEmpty == true
        ? overrideExePath!.trim()
        : resolveProbeRsSidecarPath();
    if (exePath == null || exePath.isEmpty) {
      return const RttDeviceCatalogResult(
        devices: [],
        sourceLabel: 'probe-rs',
        error: '未找到 probe-rs Sidecar（clovecom_rtt_probe.exe）',
      );
    }
    final cacheKey = 'probers:${exePath.toLowerCase()}';
    if (!forceRefresh && _cache.containsKey(cacheKey)) {
      return RttDeviceCatalogResult(
        devices: _cache[cacheKey]!,
        sourceLabel: 'probe-rs',
      );
    }
    try {
      final result = await Process.run(
        exePath,
        const ['list-chips'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      ).timeout(const Duration(seconds: 15));
      if (result.exitCode != 0) {
        final msg = (result.stderr as String).trim();
        return RttDeviceCatalogResult(
          devices: const [],
          sourceLabel: 'probe-rs',
          error: msg.isEmpty ? 'probe-rs 芯片库查询失败（exit=${result.exitCode}）' : msg,
        );
      }
      final stdoutText = (result.stdout as String).trim();
      final decoded = jsonDecode(stdoutText);
      if (decoded is! Map || decoded['ok'] != true || decoded['chips'] is! List) {
        return const RttDeviceCatalogResult(
          devices: [],
          sourceLabel: 'probe-rs',
          error: 'probe-rs 返回的芯片列表格式无效',
        );
      }
      final devices = <RttTargetDeviceInfo>[];
      for (final item in decoded['chips'] as List) {
        if (item is! Map) continue;
        final name = (item['name'] as String?)?.trim() ?? '';
        if (name.isEmpty) continue;
        devices.add(
          RttTargetDeviceInfo(
            manufacturer: (item['manufacturer'] as String?)?.trim().isNotEmpty == true
                ? (item['manufacturer'] as String).trim()
                : 'Other',
            name: name,
            core: (item['core'] as String?)?.trim().isNotEmpty == true
                ? (item['core'] as String).trim()
                : 'Other',
            flashBytes: (item['flashBytes'] as num?)?.toInt() ?? 0,
            ramBytes: (item['ramBytes'] as num?)?.toInt() ?? 0,
          ),
        );
      }
      final frozen = List<RttTargetDeviceInfo>.unmodifiable(devices);
      _cache[cacheKey] = frozen;
      return RttDeviceCatalogResult(
        devices: frozen,
        sourceLabel: 'probe-rs',
      );
    } catch (error) {
      return RttDeviceCatalogResult(
        devices: const [],
        sourceLabel: 'probe-rs',
        error: '读取 probe-rs 芯片库失败：$error',
      );
    }
  }
}

// =============================================================================
// J-Link DLL FFI 结构体与后台 Isolate 枚举实现
// =============================================================================

final class _JlinkMemArea extends Struct {
  @Uint32()
  external int addr;

  @Uint32()
  external int size;
}

final class _JlinkDeviceInfoStruct extends Struct {
  @Uint32()
  external int sizeOfStruct;

  external Pointer<Utf8> sName;

  @Uint32()
  external int coreId;

  @Uint32()
  external int flashAddr;

  @Uint32()
  external int ramAddr;

  @Uint8()
  external int endianMode;

  @Uint32()
  external int flashSize;

  @Uint32()
  external int ramSize;

  external Pointer<Utf8> sManu;

  @Array(32)
  external Array<_JlinkMemArea> aFlashArea;

  @Array(32)
  external Array<_JlinkMemArea> aRamArea;

  @Uint32()
  external int core;
}

typedef _JlinkDeviceGetInfoNative =
    Int32 Function(Int32 index, Pointer<_JlinkDeviceInfoStruct> info);
typedef _JlinkDeviceGetInfoDart =
    int Function(int index, Pointer<_JlinkDeviceInfoStruct> info);

String decodeJlinkCoreName(int core) {
  final family = (core >> 24) & 0xFF;
  return switch (family) {
    0x03 => 'Cortex-M3',
    0x06 => 'Cortex-M0',
    0x07 => 'ARM7',
    0x08 => 'Cortex-A8',
    0x09 => 'ARM9',
    0x0B => 'ARM11',
    0x0C => (core & 0x00FF0000) == 0x00010000 ? 'Cortex-R5' : 'Cortex-R4',
    0x0D => 'Cortex-A9',
    0x0E => 'Cortex-M4',
    0x0F => 'Cortex-A5',
    0x10 => 'Cortex-A7',
    0x11 => 'Cortex-M7',
    0x12 => 'Cortex-M23',
    0x13 => 'Cortex-M33',
    0x14 => 'Cortex-M35P',
    0x15 => 'Cortex-M55',
    0x16 => 'Cortex-M85',
    0x17 => 'RISC-V',
    0x18 => 'RISC-V 64',
    0x19 => 'Cortex-A53',
    0x1A => 'Cortex-A55',
    0x1B => 'Cortex-A72',
    0x1C => 'Cortex-R8',
    0x1D => 'Cortex-R52',
    _ => 'Other',
  };
}

List<(String, String, String, int, int)> _enumerateJlinkDevicesInIsolate(
  String dllPath,
) {
  final lib = DynamicLibrary.open(dllPath);
  final getInfo = lib
      .lookupFunction<_JlinkDeviceGetInfoNative, _JlinkDeviceGetInfoDart>(
        'JLINKARM_DEVICE_GetInfo',
      );
  final total = getInfo(-1, nullptr);
  if (total <= 0) return const [];

  final structSize = sizeOf<_JlinkDeviceInfoStruct>();
  final info = calloc<_JlinkDeviceInfoStruct>();
  final results = <(String, String, String, int, int)>[];
  try {
    for (var i = 0; i < total; i++) {
      info.ref.sizeOfStruct = structSize;
      if (getInfo(i, info) != 0) continue;
      if (info.ref.sName == nullptr) continue;
      final name = info.ref.sName.toDartString().trim();
      if (name.isEmpty) continue;
      final manu = info.ref.sManu == nullptr
          ? 'Unspecified'
          : info.ref.sManu.toDartString().trim();
      final coreName = decodeJlinkCoreName(info.ref.core);
      results.add((
        manu.isEmpty ? 'Unspecified' : manu,
        name,
        coreName,
        info.ref.flashSize,
        info.ref.ramSize,
      ));
    }
  } finally {
    calloc.free(info);
  }
  return results;
}
