import 'dart:async';
import 'dart:isolate';

import '../domain/ch341_device_info.dart';
import '../domain/ch341_operation_result.dart';
import 'ch341_service_base.dart';
import 'ch341_service_win32.dart';

/// CH341 异步硬件执行接缝：对外彻底屏蔽同步 Win32 FFI 阻塞与 USB 句柄并发竞争。
abstract class Ch341AsyncGateway {
  Future<bool> loadDriver();
  Future<void> unloadDriver();
  Future<List<Ch341DeviceInfo>> enumerateDevices();
  Future<bool> openDevice(int deviceIndex, {int speed = 2});
  Future<void> closeDevice(int deviceIndex);
  Future<Ch341OperationResult> i2cWriteRegister(
    int deviceIndex,
    int deviceAddr,
    int regAddr,
    List<int> data,
  );
  Future<Ch341OperationResult> i2cReadRegister(
    int deviceIndex,
    int deviceAddr,
    int regAddr,
    int length,
  );
  Future<bool> probeI2cAddress(int deviceIndex, int deviceAddr);
  Future<void> dispose();
}

/// 测试/注入适配器：将同步 `Ch341ServiceBase`（如单元测试假实现）包装为异步接缝，
/// 并在循环批量操作时让出事件循环，保持与生产 Worker 一致的异步调度语义。
class DirectCh341AsyncGateway implements Ch341AsyncGateway {
  DirectCh341AsyncGateway(this._service);

  final Ch341ServiceBase _service;

  @override
  Future<bool> loadDriver() => Future<bool>.value(_service.loadDriver());

  @override
  Future<void> unloadDriver() {
    _service.unloadDriver();
    return Future<void>.value();
  }

  @override
  Future<List<Ch341DeviceInfo>> enumerateDevices() =>
      Future<List<Ch341DeviceInfo>>.value(_service.enumerateDevices());

  @override
  Future<bool> openDevice(int deviceIndex, {int speed = 2}) =>
      Future<bool>.value(_service.openDevice(deviceIndex, speed: speed));

  @override
  Future<void> closeDevice(int deviceIndex) {
    _service.closeDevice(deviceIndex);
    return Future<void>.value();
  }

  @override
  Future<Ch341OperationResult> i2cWriteRegister(
    int deviceIndex,
    int deviceAddr,
    int regAddr,
    List<int> data,
  ) async {
    await Future<void>.delayed(Duration.zero);
    return _service.i2cWriteRegister(deviceIndex, deviceAddr, regAddr, data);
  }

  @override
  Future<Ch341OperationResult> i2cReadRegister(
    int deviceIndex,
    int deviceAddr,
    int regAddr,
    int length,
  ) async {
    await Future<void>.delayed(Duration.zero);
    return _service.i2cReadRegister(deviceIndex, deviceAddr, regAddr, length);
  }

  @override
  Future<bool> probeI2cAddress(int deviceIndex, int deviceAddr) async {
    await Future<void>.delayed(Duration.zero);
    return _service.probeI2cAddress(deviceIndex, deviceAddr);
  }

  @override
  Future<void> dispose() {
    _service.unloadDriver();
    _service.dispose();
    return Future<void>.value();
  }
}

/// 生产适配器：在独立常驻串行 Worker Isolate 中独占持有 `Ch341ServiceWin32`，
/// 避免设备枚举、I2C 总线扫描与批量寄存器读写在主 UI 线程同步阻塞 Win32 FFI。
class Ch341WorkerGateway implements Ch341AsyncGateway {
  Isolate? _isolate;
  SendPort? _workerPort;
  ReceivePort? _receivePort;
  Future<SendPort>? _starting;
  bool _disposed = false;
  int _nextId = 1;
  final Map<int, Completer<Object?>> _pending = <int, Completer<Object?>>{};

  Future<SendPort> _ensureStarted() {
    if (_disposed) {
      return Future<SendPort>.error(StateError('Ch341WorkerGateway 已释放'));
    }
    if (_workerPort != null) return Future<SendPort>.value(_workerPort!);
    return _starting ??= _spawn();
  }

  Future<SendPort> _spawn() async {
    final ready = Completer<SendPort>();
    final rx = ReceivePort();
    _receivePort = rx;
    rx.listen((message) {
      if (message is SendPort) {
        _workerPort = message;
        if (!ready.isCompleted) ready.complete(message);
        return;
      }
      if (message is List && message.length == 3) {
        final id = message[0] as int;
        final ok = message[1] as bool;
        final payload = message[2];
        final completer = _pending.remove(id);
        if (completer == null || completer.isCompleted) return;
        if (ok) {
          completer.complete(payload);
        } else {
          completer.completeError(StateError('$payload'));
        }
      }
    });
    final spawned = await Isolate.spawn(
      _ch341WorkerEntry,
      rx.sendPort,
      debugName: 'ch341-i2c-worker',
    );
    if (_disposed) {
      spawned.kill(priority: Isolate.immediate);
      rx.close();
      throw StateError('Ch341WorkerGateway 已释放');
    }
    _isolate = spawned;
    return ready.future;
  }

  Future<T> _call<T>(String op, [List<Object?> args = const []]) async {
    if (_disposed) throw StateError('Ch341WorkerGateway 已释放');
    final port = await _ensureStarted();
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    port.send(<Object?>[id, op, args]);
    final result = await completer.future;
    return result as T;
  }

  @override
  Future<bool> loadDriver() => _call<bool>('loadDriver');

  @override
  Future<void> unloadDriver() async {
    if (_workerPort == null && _starting == null) return;
    await _call<Object?>('unloadDriver');
  }

  @override
  Future<List<Ch341DeviceInfo>> enumerateDevices() async {
    final raw = await _call<List<Object?>>('enumerateDevices');
    return [
      for (final item in raw)
        Ch341DeviceInfo(
          deviceIndex: (item as List)[0] as int,
          description: item[1] as String,
          vid: item[2] as int,
          pid: item[3] as int,
          devicePath: item[4] as String?,
        ),
    ];
  }

  @override
  Future<bool> openDevice(int deviceIndex, {int speed = 2}) =>
      _call<bool>('openDevice', [deviceIndex, speed]);

  @override
  Future<void> closeDevice(int deviceIndex) async {
    if (_workerPort == null && _starting == null) return;
    await _call<Object?>('closeDevice', [deviceIndex]);
  }

  @override
  Future<Ch341OperationResult> i2cWriteRegister(
    int deviceIndex,
    int deviceAddr,
    int regAddr,
    List<int> data,
  ) async {
    final raw = await _call<List<Object?>>('i2cWriteRegister', [
      deviceIndex,
      deviceAddr,
      regAddr,
      List<int>.from(data),
    ]);
    return _decodeResult(raw);
  }

  @override
  Future<Ch341OperationResult> i2cReadRegister(
    int deviceIndex,
    int deviceAddr,
    int regAddr,
    int length,
  ) async {
    final raw = await _call<List<Object?>>('i2cReadRegister', [
      deviceIndex,
      deviceAddr,
      regAddr,
      length,
    ]);
    return _decodeResult(raw);
  }

  @override
  Future<bool> probeI2cAddress(int deviceIndex, int deviceAddr) =>
      _call<bool>('probeI2cAddress', [deviceIndex, deviceAddr]);

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final port = _workerPort;
    if (port != null) {
      port.send(const <Object?>[0, 'shutdown', <Object?>[]]);
    }
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('Ch341WorkerGateway 已释放'));
      }
    }
    _pending.clear();
    _receivePort?.close();
    _receivePort = null;
    _workerPort = null;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
  }

  static Ch341OperationResult _decodeResult(List<Object?> raw) {
    return Ch341OperationResult(
      success: raw[0] as bool,
      errorMessage: raw[1] as String?,
      data: (raw[2] as List?)?.cast<int>(),
      duration: Duration(microseconds: raw[3] as int),
      timestamp: DateTime.fromMicrosecondsSinceEpoch(raw[4] as int),
      description: raw[5] as String,
    );
  }
}

void _ch341WorkerEntry(SendPort replyPort) {
  final service = Ch341ServiceWin32();
  final inbox = ReceivePort();
  replyPort.send(inbox.sendPort);

  List<Object?> encodeResult(Ch341OperationResult r) => <Object?>[
    r.success,
    r.errorMessage,
    r.data,
    r.duration.inMicroseconds,
    r.timestamp.microsecondsSinceEpoch,
    r.description,
  ];

  inbox.listen((message) {
    if (message is! List || message.length != 3) return;
    final id = message[0] as int;
    final op = message[1] as String;
    final args = message[2] as List<Object?>;
    if (op == 'shutdown') {
      service.unloadDriver();
      service.dispose();
      inbox.close();
      return;
    }
    try {
      final Object? result = switch (op) {
        'loadDriver' => service.loadDriver(),
        'unloadDriver' => () {
          service.unloadDriver();
          return null;
        }(),
        'enumerateDevices' => [
          for (final d in service.enumerateDevices())
            <Object?>[
              d.deviceIndex,
              d.description,
              d.vid,
              d.pid,
              d.devicePath,
            ],
        ],
        'openDevice' => service.openDevice(
          args[0] as int,
          speed: args[1] as int,
        ),
        'closeDevice' => () {
          service.closeDevice(args[0] as int);
          return null;
        }(),
        'i2cWriteRegister' => encodeResult(
          service.i2cWriteRegister(
            args[0] as int,
            args[1] as int,
            args[2] as int,
            (args[3] as List).cast<int>(),
          ),
        ),
        'i2cReadRegister' => encodeResult(
          service.i2cReadRegister(
            args[0] as int,
            args[1] as int,
            args[2] as int,
            args[3] as int,
          ),
        ),
        'probeI2cAddress' => service.probeI2cAddress(
          args[0] as int,
          args[1] as int,
        ),
        _ => throw UnsupportedError('未知 CH341 操作: $op'),
      };
      replyPort.send(<Object?>[id, true, result]);
    } catch (error) {
      replyPort.send(<Object?>[id, false, error.toString()]);
    }
  });
}
