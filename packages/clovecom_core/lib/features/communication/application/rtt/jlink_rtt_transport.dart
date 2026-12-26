import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../../../../shared/transport/rtt_params.dart';
import '../serial/serial_write_result.dart';
import 'rtt_probe_scanner.dart';
import 'rtt_runtime_contract.dart';
import 'rtt_session_transport.dart';

// SEGGER J-Link DLL 标准常量（与 JLink_x64.dll 导出符号及 pylink 对齐）
const int _kJlinkTifJtag = 0;
const int _kJlinkTifSwd = 1;
const int _kRttCmdStart = 0;
const int _kRttCmdStop = 1;
const int _kRttCmdGetNumBuf = 3;
const int _kRttReadChunkSize = 16384;

/// 通过运行时动态加载本机 `JLink_x64.dll` 实现的窄后端适配器（专用后台 Isolate）。
class JlinkRttBackendAdapter implements RttBackendAdapter {
  JlinkRttBackendAdapter._(
    this._isolate,
    this._commandPort,
    this._eventPort,
    this._params,
    this._upChannelCount,
    this._downChannelCount,
  ) {
    _eventSub = _eventPort.listen(_handleWorkerEvent);
  }

  final Isolate _isolate;
  final SendPort _commandPort;
  final ReceivePort _eventPort;
  final RttInterfaceParams _params;
  final _rawIncoming = StreamController<Uint8List>.broadcast(sync: true);
  final _errors = StreamController<String>.broadcast();
  final Map<int, Completer<Map<String, dynamic>>> _pendingRequests = {};
  StreamSubscription<dynamic>? _eventSub;
  final int _upChannelCount;
  final int _downChannelCount;
  bool _closed = false;
  int _nextReqId = 1;

  static Future<JlinkRttBackendAdapter> open(RttInterfaceParams params) async {
    if (!Platform.isWindows) {
      throw StateError('JLink_x64.dll 直连目前仅支持 Windows 平台');
    }
    final scan = scanRttEnvironment(overrideDllPath: params.jlinkDllPath);
    final dllPath = scan.jlinkDllPath;
    if (dllPath == null || dllPath.isEmpty) {
      throw StateError(
        scan.warning ??
            '未找到本机 SEGGER JLink_x64.dll，请安装 SEGGER J-Link Software Pack 或手动指定路径',
      );
    }

    final eventPort = ReceivePort();
    final readyCompleter = Completer<Map<String, dynamic>>();
    final isolate = await Isolate.spawn<_JlinkWorkerConfig>(
      _jlinkWorkerEntry,
      _JlinkWorkerConfig(
        replyPort: eventPort.sendPort,
        dllPath: dllPath,
        paramsJson: params.toJson(),
      ),
      debugName: 'clovecom-jlink-rtt',
    );

    final firstEventSub = eventPort.listen((message) {
      if (message is Map && message['type'] == 'ready') {
        if (!readyCompleter.isCompleted) {
          readyCompleter.complete(Map<String, dynamic>.from(message));
        }
      } else if (message is Map && message['type'] == 'initError') {
        if (!readyCompleter.isCompleted) {
          readyCompleter.completeError(
            StateError(message['error']?.toString() ?? 'J-Link RTT 初始化失败'),
          );
        }
      }
    });

    try {
      final ready = await readyCompleter.future.timeout(
        const Duration(seconds: 10),
      );
      await firstEventSub.cancel();
      final commandPort = ready['commandPort'] as SendPort;
      final upCount = (ready['upChannelCount'] as int?) ?? 1;
      final downCount = (ready['downChannelCount'] as int?) ?? 1;
      final runtimePort = ReceivePort();
      commandPort.send({'type': 'attachEventPort', 'port': runtimePort.sendPort});
      eventPort.close();
      return JlinkRttBackendAdapter._(
        isolate,
        commandPort,
        runtimePort,
        params,
        upCount,
        downCount,
      );
    } catch (_) {
      await firstEventSub.cancel();
      eventPort.close();
      isolate.kill(priority: Isolate.immediate);
      rethrow;
    }
  }

  void _handleWorkerEvent(dynamic message) {
    if (_closed || message is! Map) return;
    final type = message['type'];
    if (type == 'rx') {
      final ttd = message['data'] as TransferableTypedData;
      _rawIncoming.add(ttd.materialize().asUint8List());
      return;
    }
    if (type == 'response') {
      final id = message['id'] as int?;
      final completer = id == null ? null : _pendingRequests.remove(id);
      if (completer != null && !completer.isCompleted) {
        completer.complete(Map<String, dynamic>.from(message));
      }
      return;
    }
    if (type == 'error') {
      _errors.add(message['error']?.toString() ?? 'J-Link RTT 会话异常断开');
    }
  }

  Future<Map<String, dynamic>> _sendRequest(
    Map<String, dynamic> payload, {
    Duration timeout = const Duration(seconds: 5),
  }) {
    final id = _nextReqId++;
    final completer = Completer<Map<String, dynamic>>();
    _pendingRequests[id] = completer;
    _commandPort.send({...payload, 'id': id});
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pendingRequests.remove(id);
        return {'ok': false, 'error': 'J-Link 操作超时'};
      },
    );
  }

  @override
  RttBackendKind get backend => RttBackendKind.jlinkDll;

  @override
  String get peer => 'J-Link · ${_params.targetDevice.trim()}';

  @override
  String get detail =>
      'J-Link DLL · ${_params.debugInterface.label} ${_params.speedKhz} kHz';

  @override
  String get controlBlockAddress =>
      _params.controlBlockMode == RttControlBlockMode.exact
      ? _params.controlBlockAddress.trim()
      : '自动扫描 (${_params.targetDevice})';

  @override
  int get upChannelCount => _upChannelCount;

  @override
  int get downChannelCount => _downChannelCount;

  @override
  bool get supportsTargetControl => true;

  @override
  bool get supportsChannelSwitch => true;

  @override
  bool get supportsServerShare => true;

  @override
  String? get endpoint => null;

  @override
  String? get targetDevice => _params.targetDevice;

  @override
  Stream<Uint8List> get rawIncoming => _rawIncoming.stream;

  @override
  Stream<String> get errors => _errors.stream;

  @override
  Future<SerialWriteResult> writeChannel(
    int downChannel,
    Uint8List bytes,
    int timeoutMs,
  ) async {
    final res = await _sendRequest(
      {
        'type': 'write',
        'channel': downChannel,
        'data': TransferableTypedData.fromList([bytes]),
      },
      timeout: Duration(milliseconds: timeoutMs.clamp(500, 30000)),
    );
    if (res['ok'] == true) {
      return SerialWriteResult.success((res['written'] as int?) ?? 0);
    }
    return SerialWriteResult.failure(
      res['error']?.toString() ?? 'J-Link RTT 写入失败',
      acceptedBytes: 0,
    );
  }

  @override
  Future<void> setChannels({
    required int upChannel,
    required int downChannel,
  }) async {
    await _sendRequest({'type': 'setUpChannel', 'channel': upChannel});
  }

  @override
  Future<RttBackendActionResult> performAction(RttRuntimeAction action) async {
    final res = await _sendRequest({
      'type': 'action',
      'action': action.wireName,
    });
    if (res['ok'] != true) {
      throw StateError(res['error']?.toString() ?? 'J-Link 控制动作失败');
    }
    return RttBackendActionResult(
      halted: action == RttRuntimeAction.halt
          ? true
          : (action == RttRuntimeAction.go || action == RttRuntimeAction.reset
                ? false
                : null),
      upChannelCount: res['upChannelCount'] as int?,
      downChannelCount: res['downChannelCount'] as int?,
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final c in _pendingRequests.values) {
      if (!c.isCompleted) c.complete({'ok': false, 'error': '连接已关闭'});
    }
    _pendingRequests.clear();
    try {
      _commandPort.send({'type': 'close'});
    } catch (_) {}
    await _eventSub?.cancel();
    _eventPort.close();
    _isolate.kill(priority: Isolate.beforeNextEvent);
    await _rawIncoming.close();
    await _errors.close();
  }
}

class _JlinkWorkerConfig {
  const _JlinkWorkerConfig({
    required this.replyPort,
    required this.dllPath,
    required this.paramsJson,
  });

  final SendPort replyPort;
  final String dllPath;
  final Map<String, dynamic> paramsJson;
}

typedef _JlinkOpenNative = Pointer<Utf8> Function();
typedef _JlinkOpenDart = Pointer<Utf8> Function();
typedef _JlinkCloseNative = Void Function();
typedef _JlinkCloseDart = void Function();
typedef _JlinkSelectBySnNative = Int32 Function(Uint32 sn);
typedef _JlinkSelectBySnDart = int Function(int sn);
typedef _JlinkExecCmdNative =
    Int32 Function(Pointer<Utf8> cmd, Pointer<Utf8> errBuf, Int32 errBufSize);
typedef _JlinkExecCmdDart =
    int Function(Pointer<Utf8> cmd, Pointer<Utf8> errBuf, int errBufSize);
typedef _JlinkTifSelectNative = Int32 Function(Int32 tif);
typedef _JlinkTifSelectDart = int Function(int tif);
typedef _JlinkSetSpeedNative = Void Function(Uint32 speed);
typedef _JlinkSetSpeedDart = void Function(int speed);
typedef _JlinkConnectNative = Int32 Function();
typedef _JlinkConnectDart = int Function();
typedef _JlinkResetNative = Int32 Function();
typedef _JlinkResetDart = int Function();
typedef _JlinkHaltNative = Uint8 Function();
typedef _JlinkHaltDart = int Function();
typedef _JlinkGoNative = Void Function();
typedef _JlinkGoDart = void Function();
typedef _JlinkRttCtrlNative = Int32 Function(Uint32 cmd, Pointer<Void> data);
typedef _JlinkRttCtrlDart = int Function(int cmd, Pointer<Void> data);
typedef _JlinkRttReadNative =
    Int32 Function(Uint32 bufIndex, Pointer<Uint8> buf, Uint32 bufSize);
typedef _JlinkRttReadDart =
    int Function(int bufIndex, Pointer<Uint8> buf, int bufSize);
typedef _JlinkRttWriteNative =
    Int32 Function(Uint32 bufIndex, Pointer<Uint8> buf, Uint32 numBytes);
typedef _JlinkRttWriteDart =
    int Function(int bufIndex, Pointer<Uint8> buf, int numBytes);

Future<void> _jlinkWorkerEntry(_JlinkWorkerConfig config) async {
  final params = RttInterfaceParams.fromJson(config.paramsJson);
  final commandPort = ReceivePort();
  SendPort eventPort = config.replyPort;

  DynamicLibrary lib;
  try {
    lib = DynamicLibrary.open(config.dllPath);
  } catch (error) {
    config.replyPort.send({
      'type': 'initError',
      'error': '加载 JLink_x64.dll 失败（${config.dllPath}）：$error',
    });
    commandPort.close();
    return;
  }

  late final _JlinkOpenDart jlinkOpen;
  late final _JlinkCloseDart jlinkClose;
  late final _JlinkExecCmdDart jlinkExecCmd;
  late final _JlinkTifSelectDart jlinkTifSelect;
  late final _JlinkSetSpeedDart jlinkSetSpeed;
  late final _JlinkConnectDart jlinkConnect;
  late final _JlinkResetDart jlinkReset;
  late final _JlinkHaltDart jlinkHalt;
  late final _JlinkGoDart jlinkGo;
  late final _JlinkRttCtrlDart rttControl;
  late final _JlinkRttReadDart rttRead;
  late final _JlinkRttWriteDart rttWrite;
  _JlinkSelectBySnDart? jlinkSelectBySn;

  try {
    jlinkOpen = lib.lookupFunction<_JlinkOpenNative, _JlinkOpenDart>('JLINKARM_Open');
    jlinkClose = lib.lookupFunction<_JlinkCloseNative, _JlinkCloseDart>('JLINKARM_Close');
    jlinkExecCmd = lib.lookupFunction<_JlinkExecCmdNative, _JlinkExecCmdDart>(
      'JLINKARM_ExecCommand',
    );
    jlinkTifSelect = lib.lookupFunction<_JlinkTifSelectNative, _JlinkTifSelectDart>(
      'JLINKARM_TIF_Select',
    );
    jlinkSetSpeed = lib.lookupFunction<_JlinkSetSpeedNative, _JlinkSetSpeedDart>(
      'JLINKARM_SetSpeed',
    );
    jlinkConnect = lib.lookupFunction<_JlinkConnectNative, _JlinkConnectDart>(
      'JLINKARM_Connect',
    );
    jlinkReset = lib.lookupFunction<_JlinkResetNative, _JlinkResetDart>('JLINKARM_Reset');
    jlinkHalt = lib.lookupFunction<_JlinkHaltNative, _JlinkHaltDart>('JLINKARM_Halt');
    jlinkGo = lib.lookupFunction<_JlinkGoNative, _JlinkGoDart>('JLINKARM_Go');
    rttControl = lib.lookupFunction<_JlinkRttCtrlNative, _JlinkRttCtrlDart>(
      'JLINK_RTTERMINAL_Control',
    );
    rttRead = lib.lookupFunction<_JlinkRttReadNative, _JlinkRttReadDart>(
      'JLINK_RTTERMINAL_Read',
    );
    rttWrite = lib.lookupFunction<_JlinkRttWriteNative, _JlinkRttWriteDart>(
      'JLINK_RTTERMINAL_Write',
    );
    try {
      jlinkSelectBySn =
          lib.lookupFunction<_JlinkSelectBySnNative, _JlinkSelectBySnDart>(
            'JLINKARM_EMU_SelectByUSBSN',
          );
    } catch (_) {}
  } catch (error) {
    config.replyPort.send({
      'type': 'initError',
      'error': 'JLink_x64.dll 缺少必要 RTT 导出符号：$error',
    });
    commandPort.close();
    return;
  }

  void execCmd(String cmd, {bool checkResult = false}) {
    final cmdPtr = cmd.toNativeUtf8();
    final errBuf = calloc<Uint8>(257).cast<Utf8>();
    try {
      final result = jlinkExecCmd(cmdPtr, errBuf, 256);
      if (checkResult && result < 0) {
        final reason = errBuf.toDartString();
        throw StateError('J-Link 设置 RTT 控制块地址失败（$result）：$reason');
      }
    } finally {
      calloc.free(cmdPtr);
      calloc.free(errBuf);
    }
  }

  int queryNumBuf(int direction) {
    final dirPtr = calloc<Int32>();
    try {
      dirPtr.value = direction;
      final n = rttControl(_kRttCmdGetNumBuf, dirPtr.cast());
      return n > 0 ? n : 1;
    } finally {
      calloc.free(dirPtr);
    }
  }

  var opened = false;
  var rttStarted = false;
  try {
    final sn = int.tryParse(params.probeSerial.trim());
    if (sn != null && sn > 0 && jlinkSelectBySn != null) {
      jlinkSelectBySn(sn);
    }
    final openErr = jlinkOpen();
    if (openErr != nullptr) {
      final msg = openErr.toDartString().trim();
      if (msg.isNotEmpty) {
        throw StateError('无法打开 J-Link 探针：$msg');
      }
    }
    opened = true;

    execCmd('Device = ${params.targetDevice.trim()}');
    jlinkTifSelect(
      params.debugInterface == RttDebugInterface.jtag
          ? _kJlinkTifJtag
          : _kJlinkTifSwd,
    );
    jlinkSetSpeed(params.speedKhz);
    if (jlinkConnect() < 0) {
      throw StateError('连接目标芯片 ${params.targetDevice} 失败，请检查接线与供电');
    }
    if (!params.hotAttach) {
      jlinkReset();
      jlinkGo();
    }

    if (params.controlBlockMode == RttControlBlockMode.exact) {
      final addr = RttInterfaceParams.parseAddress(params.controlBlockAddress);
      if (addr != null) {
        execCmd(
          'SetRTTAddr 0x${addr.toRadixString(16)}',
          checkResult: true,
        );
      }
    } else if (params.controlBlockMode == RttControlBlockMode.range) {
      final addr = RttInterfaceParams.parseAddress(params.controlBlockAddress);
      final size = RttInterfaceParams.parseAddress(params.controlBlockRangeSize);
      if (addr != null && size != null) {
        execCmd(
          'SetRTTSearchRanges 0x${addr.toRadixString(16)} 0x${size.toRadixString(16)}',
        );
      }
    }

    if (rttControl(_kRttCmdStart, nullptr) < 0) {
      throw StateError('启动 J-Link RTT 失败');
    }
    rttStarted = true;
  } catch (error) {
    if (rttStarted) rttControl(_kRttCmdStop, nullptr);
    if (opened) jlinkClose();
    config.replyPort.send({'type': 'initError', 'error': '$error'});
    commandPort.close();
    return;
  }

  var upChannel = params.upChannel;
  var running = true;
  final readBuf = calloc<Uint8>(_kRttReadChunkSize);

  config.replyPort.send({
    'type': 'ready',
    'commandPort': commandPort.sendPort,
    'upChannelCount': queryNumBuf(0),
    'downChannelCount': queryNumBuf(1),
  });

  final cmdSub = commandPort.listen((message) {
    if (message is! Map) return;
    final type = message['type'];
    if (type == 'attachEventPort') {
      eventPort = message['port'] as SendPort;
      return;
    }
    if (type == 'close') {
      running = false;
      return;
    }
    final reqId = message['id'];
    if (type == 'setUpChannel') {
      upChannel = (message['channel'] as int?) ?? 0;
      eventPort.send({'type': 'response', 'id': reqId, 'ok': true});
      return;
    }
    if (type == 'write') {
      final ch = (message['channel'] as int?) ?? 0;
      final ttd = message['data'] as TransferableTypedData;
      final data = ttd.materialize().asUint8List();
      final nativeBuf = calloc<Uint8>(data.length);
      try {
        nativeBuf.asTypedList(data.length).setAll(0, data);
        final written = rttWrite(ch, nativeBuf, data.length);
        eventPort.send({
          'type': 'response',
          'id': reqId,
          'ok': written >= 0,
          'written': written >= 0 ? written : 0,
          if (written < 0) 'error': 'JLINK_RTTERMINAL_Write 返回错误码 $written',
        });
      } finally {
        calloc.free(nativeBuf);
      }
      return;
    }
    if (type == 'action') {
      final action = message['action'] as String?;
      if (action == 'reset') {
        jlinkReset();
        jlinkGo();
      } else if (action == 'halt') {
        jlinkHalt();
      } else if (action == 'go') {
        jlinkGo();
      } else if (action == 'rescanCb') {
        rttControl(_kRttCmdStop, nullptr);
        rttControl(_kRttCmdStart, nullptr);
      }
      eventPort.send({
        'type': 'response',
        'id': reqId,
        'ok': true,
        'upChannelCount': queryNumBuf(0),
        'downChannelCount': queryNumBuf(1),
      });
    }
  });

  try {
    while (running) {
      final readCount = rttRead(upChannel, readBuf, _kRttReadChunkSize);
      if (readCount > 0) {
        final copy = Uint8List.fromList(readBuf.asTypedList(readCount));
        eventPort.send({
          'type': 'rx',
          'data': TransferableTypedData.fromList([copy]),
        });
        // 高吞吐突发期间零退避连续排空，让出微任务以响应写入/关闭指令
        await Future<void>.delayed(Duration.zero);
      } else if (readCount < 0) {
        eventPort.send({
          'type': 'error',
          'error': 'J-Link RTT 读取失败（错误码 $readCount），探针或目标已断开',
        });
        break;
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    }
  } finally {
    await cmdSub.cancel();
    commandPort.close();
    calloc.free(readBuf);
    try {
      rttControl(_kRttCmdStop, nullptr);
    } catch (_) {}
    try {
      jlinkClose();
    } catch (_) {}
  }
}
