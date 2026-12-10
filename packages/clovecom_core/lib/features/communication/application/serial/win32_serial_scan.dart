import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import '../../domain/serial_port_model.dart';

final _comPort = RegExp(r'^COM[0-9]+$');

/// 合并 DOS 设备名和当前设备信息，在扫描 isolate 内释放原生资源。
List<PortDetailInfo> scanWin32SerialPorts() {
  final ports = _queryDosPorts();
  final opened = SetupDiGetClassDevs(
    null,
    null,
    null,
    DIGCF_PRESENT | DIGCF_ALLCLASSES,
  );
  final devices = opened.value;
  if (!devices.isValid) {
    throw StateError('SetupDiGetClassDevsW 失败：${opened.error}');
  }

  try {
    using((arena) {
      final info = arena<SP_DEVINFO_DATA>();
      info.ref.cbSize = sizeOf<SP_DEVINFO_DATA>();
      final valueName = PCWSTR('PortName'.toNativeUtf16(allocator: arena));
      const portCapacity = 256;
      const descriptionCapacity = 2048;
      final portBuffer = arena<Uint16>(portCapacity);
      final description = arena<Uint16>(descriptionCapacity);
      final bytes = arena<Uint32>();
      final type = arena<Uint32>();

      for (var index = 0; ; index++) {
        final next = SetupDiEnumDeviceInfo(devices, index, info);
        if (!next.value) {
          if (next.error == ERROR_NO_MORE_ITEMS) break;
          throw StateError('SetupDiEnumDeviceInfo 失败：${next.error}');
        }
        final key = SetupDiOpenDevRegKey(
          devices,
          info,
          DICS_FLAG_GLOBAL,
          0,
          DIREG_DEV,
          KEY_QUERY_VALUE,
        ).value;
        if (!key.isValid) continue;

        bytes.value = portCapacity * sizeOf<Uint16>();
        try {
          final status = RegQueryValueEx(
            key,
            valueName,
            type,
            portBuffer.cast(),
            bytes,
          );
          if (status != ERROR_SUCCESS || type.value != REG_SZ) continue;
        } finally {
          key.close();
        }

        final portLength = bytes.value ~/ sizeOf<Uint16>();
        portBuffer[portLength.clamp(0, portCapacity - 1)] = 0;
        final port = portBuffer.cast<Utf16>().toDartString();
        if (!_comPort.hasMatch(port)) continue;

        final friendlyName = SetupDiGetDeviceRegistryProperty(
          devices,
          info,
          SPDRP_FRIENDLYNAME,
          null,
          description.cast(),
          descriptionCapacity * sizeOf<Uint16>(),
          bytes,
        );
        if (friendlyName.value) {
          final length = bytes.value ~/ sizeOf<Uint16>();
          description[length.clamp(0, descriptionCapacity - 1)] = 0;
          ports[port] = description.cast<Utf16>().toDartString();
        } else {
          ports.putIfAbsent(port, () => port);
        }
      }
    });
  } finally {
    devices.close();
  }

  return _describePorts(ports);
}

/// 备用扫描从串口设备映射读取，DOS 别名补充虚拟串口。
List<PortDetailInfo> scanWin32SerialPortsFallback() {
  Map<String, String>? registryPorts;
  Object? registryError;
  try {
    registryPorts = _querySerialRegistry();
  } catch (error) {
    registryError = error;
  }
  try {
    return _describePorts({..._queryDosPorts(), ...?registryPorts});
  } catch (dosError) {
    if (registryPorts != null) return _describePorts(registryPorts);
    throw StateError('串口设备映射读取失败：$registryError；DOS 设备枚举失败：$dosError');
  }
}

List<PortDetailInfo> _describePorts(Map<String, String> ports) => [
  for (final MapEntry(:key, :value) in ports.entries)
    PortDetailInfo(
      portName: key,
      friendlyName: value,
      hardwareID: '',
      manufactureName: '',
    ),
];

Map<String, String> _querySerialRegistry() => using((arena) {
  final path = PCWSTR(
    r'HARDWARE\DEVICEMAP\SERIALCOMM'.toNativeUtf16(allocator: arena),
  );
  final result = arena<Pointer>();
  final opened = RegOpenKeyEx(
    HKEY_LOCAL_MACHINE,
    path,
    null,
    KEY_QUERY_VALUE,
    result,
  );
  if (opened == ERROR_FILE_NOT_FOUND) return <String, String>{};
  if (opened != ERROR_SUCCESS) {
    throw StateError('RegOpenKeyExW 失败：$opened');
  }
  final key = HKEY(result.value);
  try {
    const nameCapacity = 16384;
    const dataCapacity = 1024;
    final name = arena<Uint16>(nameCapacity);
    final data = arena<Uint16>(dataCapacity);
    final nameLength = arena<Uint32>();
    final dataLength = arena<Uint32>();
    final dataType = arena<Uint32>();
    final ports = <String, String>{};
    for (var index = 0; ; index++) {
      nameLength.value = nameCapacity;
      dataLength.value = dataCapacity * sizeOf<Uint16>();
      final status = RegEnumValue(
        key,
        index,
        PWSTR(name.cast()),
        nameLength,
        dataType,
        data.cast(),
        dataLength,
      );
      if (status == ERROR_NO_MORE_ITEMS) break;
      if (status != ERROR_SUCCESS) {
        throw StateError('RegEnumValueW 失败：$status');
      }
      if (dataType.value != REG_SZ) continue;
      final units = dataLength.value ~/ sizeOf<Uint16>();
      final port = String.fromCharCodes(data.asTypedList(units))
          .split('\u0000')
          .first
          .toUpperCase();
      if (_comPort.hasMatch(port)) ports[port] = port;
    }
    return ports;
  } finally {
    key.close();
  }
});

Map<String, String> _queryDosPorts() {
  const maxCapacity = 1048576;
  for (var capacity = 65536; ; capacity *= 2) {
    final buffer = calloc<Uint16>(capacity);
    try {
      final result = QueryDosDevice(null, PWSTR(buffer.cast()), capacity);
      if (result.value > 0) {
        final names = String.fromCharCodes(buffer.asTypedList(result.value))
            .split('\u0000');
        return {for (final name in names.where(_comPort.hasMatch)) name: name};
      }
      if (result.error != ERROR_INSUFFICIENT_BUFFER ||
          capacity >= maxCapacity) {
        throw StateError('QueryDosDeviceW 失败：${result.error}');
      }
    } finally {
      calloc.free(buffer);
    }
  }
}

/// 串口物理占用探测结果。
enum SerialPortOccupancy { available, inUse, unavailable }

/// 通过 Win32 `CreateFileW` 以独占方式快速探测串口是否空闲，打开成功后立即关闭句柄。
({SerialPortOccupancy status, int errorCode}) probeWin32SerialPortOccupancy(
  String portName,
) {
  final normalized = portName.trim().toUpperCase();
  if (normalized.isEmpty) {
    return (
      status: SerialPortOccupancy.unavailable,
      errorCode: ERROR_INVALID_PARAMETER,
    );
  }
  return using((arena) {
    final devicePath = r'\\.\' + normalized;
    final opened = CreateFile(
      PCWSTR(devicePath.toNativeUtf16(allocator: arena)),
      GENERIC_READ | GENERIC_WRITE,
      const FILE_SHARE_MODE(0),
      null,
      OPEN_EXISTING,
      const FILE_FLAGS_AND_ATTRIBUTES(0),
      null,
    );
    if (opened.value.isValid) {
      CloseHandle(opened.value);
      return (status: SerialPortOccupancy.available, errorCode: 0);
    }
    if (opened.error == ERROR_ACCESS_DENIED) {
      return (status: SerialPortOccupancy.inUse, errorCode: opened.error);
    }
    return (status: SerialPortOccupancy.unavailable, errorCode: opened.error);
  });
}
