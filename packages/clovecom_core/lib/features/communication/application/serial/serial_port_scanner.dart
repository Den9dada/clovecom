import 'dart:io';
import 'dart:isolate';

import '../../domain/serial_port_model.dart';
import 'win32_serial_scan.dart';
export 'win32_serial_scan.dart'
    show SerialPortOccupancy, probeWin32SerialPortOccupancy;

class SerialPortScan {
  SerialPortScan(List<PortDetailInfo> devices, {this.warning})
    : devices = List.unmodifiable(devices);
  final List<PortDetailInfo> devices;
  final String? warning;
}

/// 纯 Dart Win32 串口接口扫描器（零 Flutter SDK 依赖），供 CLI 与 GUI 共用。
class SerialPortScanner {
  const SerialPortScanner({
    Future<List<PortDetailInfo>> Function() scanNative = _scanWin32,
    Future<List<PortDetailInfo>> Function() scanBackup = _scanFallback,
  }) : _scanNative = scanNative,
       _scanBackup = scanBackup;

  final Future<List<PortDetailInfo>> Function() _scanNative;
  final Future<List<PortDetailInfo>> Function() _scanBackup;

  Future<SerialPortScan> scan() async {
    if (!Platform.isWindows) return SerialPortScan([]);
    try {
      return _sorted(await _scanNative());
    } catch (nativeError) {
      try {
        return _sorted(
          await _scanBackup(),
          warning: '原生枚举不可用，已使用备用枚举：$nativeError',
        );
      } catch (error) {
        // 两路均失败时不能把空快照当作真实拔出。
        throw StateError('串口枚举失败：$nativeError；$error');
      }
    }
  }

  SerialPortScan _sorted(List<PortDetailInfo> ports, {String? warning}) {
    final unique = {for (final port in ports) port.portName: port};
    final result = unique.values.toList()
      ..sort((a, b) {
        final pattern = RegExp(r'^COM(\d+)$', caseSensitive: false);
        final left = pattern.firstMatch(a.portName);
        final right = pattern.firstMatch(b.portName);
        if (left != null && right != null) {
          return int.parse(left[1]!).compareTo(int.parse(right[1]!));
        }
        return a.portName.compareTo(b.portName);
      });
    return SerialPortScan(result, warning: warning);
  }
}

Future<List<PortDetailInfo>> _scanWin32() =>
    Isolate.run(scanWin32SerialPorts, debugName: '串口扫描');

Future<List<PortDetailInfo>> _scanFallback() =>
    Isolate.run(scanWin32SerialPortsFallback, debugName: '备用串口扫描');
