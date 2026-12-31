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

/// J-Link RTT 烧录后安全续接状态机单拍决策动作（纯逻辑，零 FFI 依赖）。
enum JlinkHealthAction {
  /// 无需干预，继续安静轮询。
  none,

  /// 第 1 阶段：原地重配搜索范围并执行 `RTT_STOP → RTT_START`。
  rescanRtt,

  /// 第 2 阶段：原地重扫仍无恢复，触发一次完整 `transientTarget` 重连重建 DLL 会话。
  reconnectTarget,

  /// 目标连续通信失败，主动断开并让出探针由生命周期礼让重连。
  disconnectTarget,
}

/// 工具无关的 J-Link 烧录/复位后两阶段渐进恢复状态机。
///
/// - 烧录期间 Flash Loader 会反复在 Halt/Run 间切换，只有连续 3 拍（1.5s）稳定运行且无数据
///   才判定外部烧录已结束，避免中途抢占 SWD 打断烧录；
/// - 第 1 阶段零侵入原地重扫控制块；若再过 3 拍（1.5s）仍无任何接收，再进入第 2 阶段完整重连。
class JlinkPostFlashRecovery {
  JlinkPostFlashRecovery({bool initiallyAttached = false})
    : _seenValidRtt = initiallyAttached;

  static const int _kStableRunTicksForRescan = 3;
  static const int _kPostRescanQuietTicksForReconnect = 3;
  static const int _kConsecutiveErrorsForDisconnect = 2;
  static const int _kDetachedCbCheckStride = 4;
  static const int _kDetachedCbTicksThreshold = 2;

  int _consecutiveTargetErrors = 0;
  int _idleHealthTicks = 0;
  bool _sawExternalHalt = false;
  int _stableRunTicks = 0;
  bool _rescanAttempted = false;
  int _postRescanQuietTicks = 0;
  int _detachedCbTicks = 0;
  bool _seenValidRtt;

  void onRxData() {
    _consecutiveTargetErrors = 0;
    _sawExternalHalt = false;
    _stableRunTicks = 0;
    _rescanAttempted = false;
    _postRescanQuietTicks = 0;
    _detachedCbTicks = 0;
    _seenValidRtt = true;
  }

  void _markExternalInterruption() {
    _sawExternalHalt = true;
    _stableRunTicks = 0;
    _rescanAttempted = false;
    _postRescanQuietTicks = 0;
  }

  JlinkHealthAction onIdleTick({
    required int haltState,
    required bool userRequestedHalt,
    required int Function() readNumUpBuffers,
  }) {
    _idleHealthTicks++;
    if (haltState < 0) {
      _consecutiveTargetErrors++;
      return _consecutiveTargetErrors >= _kConsecutiveErrorsForDisconnect
          ? JlinkHealthAction.disconnectTarget
          : JlinkHealthAction.none;
    }

    final recoveredFromError = _consecutiveTargetErrors > 0;
    _consecutiveTargetErrors = 0;

    if (haltState > 0) {
      if (!userRequestedHalt) _markExternalInterruption();
      return JlinkHealthAction.none;
    }

    if (recoveredFromError && !userRequestedHalt) {
      // 刚从瞬时 SWD 异常恢复到运行态（外部烧录器刚释放探针），纳入烧录后恢复流程。
      _markExternalInterruption();
      return JlinkHealthAction.none;
    }

    if (_sawExternalHalt) {
      if (!_rescanAttempted) {
        _stableRunTicks++;
        if (_stableRunTicks >= _kStableRunTicksForRescan) {
          _rescanAttempted = true;
          _postRescanQuietTicks = 0;
          return JlinkHealthAction.rescanRtt;
        }
        return JlinkHealthAction.none;
      }
      _postRescanQuietTicks++;
      if (_postRescanQuietTicks >= _kPostRescanQuietTicksForReconnect) {
        return JlinkHealthAction.reconnectTarget;
      }
      return JlinkHealthAction.none;
    }

    // 兜底：若快速烧录/硬件复位未命中 Halt 采样，每 4 拍（2s）读取一次本地 DLL 控制块状态。
    if (_idleHealthTicks % _kDetachedCbCheckStride == 0) {
      final numUp = readNumUpBuffers();
      if (numUp > 0) {
        _seenValidRtt = true;
        _detachedCbTicks = 0;
      } else if (_seenValidRtt) {
        _detachedCbTicks++;
        if (_detachedCbTicks >= _kDetachedCbTicksThreshold) {
          _detachedCbTicks = 0;
          _sawExternalHalt = true;
          _stableRunTicks = _kStableRunTicksForRescan;
          _rescanAttempted = false;
          _postRescanQuietTicks = 0;
        }
      }
    }
    return JlinkHealthAction.none;
  }
}

/// 通过运行时动态加载本机 `JLink_x64.dll` 实现的窄后端适配器（专用后台 Isolate）。
///
/// 进程级串行化保护：`JLink_x64.dll` 内部维护进程全局 USB 驱动状态（非线程安全），
/// 必须确保前一个 Worker Isolate 完整执行 `JLINKARM_Close()` 并退出后，才允许打开下一个会话。
class JlinkRttBackendAdapter implements RttBackendAdapter {
  static Future<void> _pendingCleanup = Future<void>.value();

  JlinkRttBackendAdapter._(
    this._isolate,
    this._commandPort,
    this._eventPort,
    this._exitPort,
    this._exited,
    this._params,
    this.channels,
  ) {
    _eventSub = _eventPort.listen(_handleWorkerEvent);
  }

  final Isolate _isolate;
  final SendPort _commandPort;
  final ReceivePort _eventPort;
  final ReceivePort _exitPort;
  final Completer<void> _exited;
  final RttInterfaceParams _params;
  final _rawIncoming = StreamController<RttBackendInput>.broadcast(sync: true);
  final _errors = StreamController<RttBackendFailure>.broadcast();
  final _flashLogs = StreamController<String>.broadcast();
  final Map<int, Completer<Map<String, dynamic>>> _pendingRequests = {};
  StreamSubscription<dynamic>? _eventSub;
  @override
  final RttChannels channels;
  bool _closed = false;
  int _nextReqId = 1;

  static Future<JlinkRttBackendAdapter> open(RttInterfaceParams params) async {
    // 严格等待上一次 J-Link 会话彻底关闭（JLINKARM_Close 完成并退出 Isolate），
    // 防止并发重入 JLink_x64.dll 引发内核驱动竞态。
    await _pendingCleanup;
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
    final exitPort = ReceivePort();
    final exited = Completer<void>();
    exitPort.listen((_) {
      if (!exited.isCompleted) exited.complete();
    });
    final readyCompleter = Completer<Map<String, dynamic>>();
    final isolate = await Isolate.spawn<_JlinkWorkerConfig>(
      _jlinkWorkerEntry,
      _JlinkWorkerConfig(
        replyPort: eventPort.sendPort,
        dllPath: dllPath,
        paramsJson: params.toJson(),
      ),
      onExit: exitPort.sendPort,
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
      final upCount = (ready['upChannelCount'] as int?) ?? 0;
      final downCount = (ready['downChannelCount'] as int?) ?? 0;
      final runtimePort = ReceivePort();
      commandPort.send({'type': 'attachEventPort', 'port': runtimePort.sendPort});
      eventPort.close();
      return JlinkRttBackendAdapter._(
        isolate,
        commandPort,
        runtimePort,
        exitPort,
        exited,
        params,
        RttChannels.indexed(upCount, downCount),
      );
    } catch (_) {
      await firstEventSub.cancel();
      eventPort.close();
      // 优雅等待初始化失败后的 Worker 自行执行 JLINKARM_Close() 退出，避免强杀留下脏驱动句柄。
      try {
        await exited.future.timeout(const Duration(seconds: 3));
      } catch (_) {
        isolate.kill(priority: Isolate.immediate);
      }
      exitPort.close();
      rethrow;
    }
  }

  void _handleWorkerEvent(dynamic message) {
    if (_closed || message is! Map) return;
    final type = message['type'];
    if (type == 'rx') {
      final ttd = message['data'] as TransferableTypedData;
      _rawIncoming.add((bytes: ttd.materialize().asUint8List(), channel: message['channel'] as int?));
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
    if (type == 'flashLog') {
      final msg = message['message'] as String?;
      if (msg != null && msg.isNotEmpty) {
        _flashLogs.add(msg);
      }
      return;
    }
    if (type == 'error') {
      _errors.add(
        RttBackendFailure(
          message['error']?.toString() ?? 'J-Link RTT 会话异常断开',
          usbDisconnected: message['usbDisconnected'] == true,
        ),
      );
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
        return {'ok': false, 'timeout': true, 'error': 'J-Link 操作超时'};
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
  bool get supportsTargetControl => true;

  @override
  bool get supportsChannelSwitch => true;

  @override
  bool get supportsServerShare => true;

  @override
  bool get supportsFlash => true;

  @override
  String? get endpoint => null;

  @override
  String? get targetDevice => _params.targetDevice;

  @override
  Stream<RttBackendInput> get rawIncoming => _rawIncoming.stream;

  @override
  Stream<RttBackendFailure> get errors => _errors.stream;

  @override
  Stream<String> get flashLogs => _flashLogs.stream;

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
  Future<RttChannelSelection> setChannels(RttChannelSelection requested) async =>
      decodeRttSelection(await _sendRequest({
        'type': 'setChannels',
        'upChannel': requested.up,
        'downChannel': requested.down,
      }));

  @override
  Future<RttChannelSelection> readChannels() async =>
      decodeRttSelection(await _sendRequest({'type': 'readChannels'}));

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
      channels: RttChannels.indexed(
        res['upChannelCount'] as int? ?? 0, res['downChannelCount'] as int? ?? 0),
    );
  }

  @override
  Future<RttBackendActionResult> flashFirmware({
    required String firmwarePath,
    String? baseAddress,
  }) async {
    final res = await _sendRequest(
      {
        'type': 'flash',
        'firmwarePath': firmwarePath,
        if (baseAddress != null && baseAddress.trim().isNotEmpty)
          'baseAddress': baseAddress.trim(),
      },
      timeout: const Duration(seconds: 120),
    );
    if (res['ok'] != true) {
      throw StateError(res['error']?.toString() ?? 'J-Link 固件烧录失败');
    }
    return RttBackendActionResult(
      halted: false,
      channels: RttChannels.indexed(
        res['upChannelCount'] as int? ?? 0, res['downChannelCount'] as int? ?? 0),
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final cleanup = Completer<void>();
    _pendingCleanup = cleanup.future;
    try {
      for (final c in _pendingRequests.values) {
        if (!c.isCompleted) c.complete({'ok': false, 'error': '连接已关闭'});
      }
      _pendingRequests.clear();
      try {
        _commandPort.send({'type': 'close'});
      } catch (_) {}
      // 优雅等待 Worker Isolate 完成 JLINKARM_Close() 并自然退出，禁止在关闭驱动前强杀 Isolate。
      try {
        await _exited.future.timeout(const Duration(seconds: 3));
      } catch (_) {
        _isolate.kill(priority: Isolate.immediate);
      }
      await _eventSub?.cancel();
      _eventPort.close();
      _exitPort.close();
      await _rawIncoming.close();
      await _errors.close();
      await _flashLogs.close();
    } finally {
      if (!cleanup.isCompleted) cleanup.complete();
    }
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
typedef _JlinkStatusQueryNative = Int32 Function();
typedef _JlinkStatusQueryDart = int Function();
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
typedef _JlinkDownloadFileNative =
    Int32 Function(Pointer<Utf8> fileName, Uint32 addr);
typedef _JlinkDownloadFileDart = int Function(Pointer<Utf8> fileName, int addr);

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
  _JlinkStatusQueryDart? jlinkEmuIsConnected;
  _JlinkStatusQueryDart? jlinkIsConnected;
  _JlinkStatusQueryDart? jlinkIsHalted;
  _JlinkDownloadFileDart? jlinkDownloadFile;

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
    try {
      jlinkEmuIsConnected =
          lib.lookupFunction<_JlinkStatusQueryNative, _JlinkStatusQueryDart>(
            'JLINKARM_EMU_IsConnected',
          );
    } catch (_) {}
    try {
      jlinkIsConnected =
          lib.lookupFunction<_JlinkStatusQueryNative, _JlinkStatusQueryDart>(
            'JLINKARM_IsConnected',
          );
    } catch (_) {}
    try {
      jlinkIsHalted =
          lib.lookupFunction<_JlinkStatusQueryNative, _JlinkStatusQueryDart>(
            'JLINKARM_IsHalted',
          );
    } catch (_) {}
    try {
      jlinkDownloadFile =
          lib.lookupFunction<_JlinkDownloadFileNative, _JlinkDownloadFileDart>(
            'JLINK_DownloadFile',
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

  int queryNumBufRaw(int direction) {
    final dirPtr = calloc<Int32>();
    try {
      dirPtr.value = direction;
      return rttControl(_kRttCmdGetNumBuf, dirPtr.cast());
    } finally {
      calloc.free(dirPtr);
    }
  }

  int queryNumBuf(int direction) {
    final n = queryNumBufRaw(direction);
    return n > 0 ? n : 0;
  }

  void configureRttSearch({bool checkResult = false}) {
    if (params.controlBlockMode == RttControlBlockMode.exact) {
      final addr = RttInterfaceParams.parseAddress(params.controlBlockAddress);
      if (addr != null) {
        execCmd(
          'SetRTTAddr 0x${addr.toRadixString(16)}',
          checkResult: checkResult,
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
    if (params.hotAttach) {
      // 显式禁止 J-Link DLL 在 SWD 握手重试时擅自拉低 nRESET 复位目标芯片。
      execCmd('ConnectUnderReset = 0');
    }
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

    configureRttSearch(checkResult: true);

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

  bool isUsbGone() => jlinkEmuIsConnected != null && jlinkEmuIsConnected() == 0;

  /// 非侵入式健康检查：区分 USB 探针物理拔出与目标烧录/复位中断。
  ({String message, bool usbDisconnected})? checkLinkHealth({
    required bool probeTarget,
  }) {
    if (isUsbGone()) {
      return (message: 'J-Link 探针已断开（USB 已拔出）', usbDisconnected: true);
    }
    if (jlinkIsConnected != null && jlinkIsConnected() == 0) {
      return (message: 'J-Link 与目标芯片连接已断开', usbDisconnected: false);
    }
    if (probeTarget && jlinkIsHalted != null && jlinkIsHalted() < 0) {
      return (
        message: 'J-Link 目标通信中断（调试线已拔出或目标芯片正在烧录/断电）',
        usbDisconnected: false,
      );
    }
    return null;
  }

  var upChannel = params.upChannel;
  int? downChannel = params.downChannel < queryNumBuf(1) ? params.downChannel : null;
  var running = true;
  var usbDisconnected = false;
  var userRequestedHalt = false;
  final readBuf = calloc<Uint8>(_kRttReadChunkSize);

  void reportError(String message, {required bool usbGone}) {
    usbDisconnected = usbGone;
    running = false;
    eventPort.send({
      'type': 'error',
      'error': message,
      'usbDisconnected': usbGone,
    });
  }

  config.replyPort.send({
    'type': 'ready',
    'commandPort': commandPort.sendPort,
    'upChannelCount': queryNumBuf(0),
    'downChannelCount': queryNumBuf(1),
  });

  final recovery = JlinkPostFlashRecovery(
    initiallyAttached: queryNumBufRaw(0) > 0,
  );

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
    if (type == 'setChannels' || type == 'readChannels') {
      final upCount = queryNumBuf(0);
      final downCount = queryNumBuf(1);
      final nextUp = type == 'setChannels' ? message['upChannel'] as int : upChannel;
      final nextDown = type == 'setChannels' ? message['downChannel'] as int? : downChannel;
      final valid = nextUp >= 0 && nextUp < upCount &&
          (nextDown == null || (nextDown >= 0 && nextDown < downCount));
      if (valid) {
        upChannel = nextUp;
        downChannel = nextDown;
      }
      eventPort.send({
        'type': 'response', 'id': reqId, 'ok': valid,
        'upChannel': upChannel, 'downChannel': downChannel,
        if (!valid) 'error': 'J-Link RTT 目标通道不可用',
      });
      return;
    }
    if (type == 'write') {
      final ch = message['channel'] as int?;
      if (ch == null || ch != downChannel || ch >= queryNumBuf(1)) {
        eventPort.send({'type':'response','id':reqId,'ok':false,'error':'RTT 下行通道不可用或已切换'});
        return;
      }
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
        if (written < 0) {
          final err = checkLinkHealth(probeTarget: true);
          if (err != null) {
            reportError(err.message, usbGone: err.usbDisconnected);
          }
        }
      } finally {
        calloc.free(nativeBuf);
      }
      return;
    }
    if (type == 'action') {
      final action = message['action'] as String?;
      if (action == 'reset') {
        userRequestedHalt = false;
        jlinkReset();
        jlinkGo();
      } else if (action == 'halt') {
        userRequestedHalt = true;
        jlinkHalt();
      } else if (action == 'go') {
        userRequestedHalt = false;
        jlinkGo();
      } else if (action == 'rescanCb') {
        configureRttSearch();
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
      return;
    }
    if (type == 'flash') {
      void emitLog(String message) {
        eventPort.send({'type': 'flashLog', 'message': message});
      }
      final downloadFn = jlinkDownloadFile;
      if (downloadFn == null) {
        eventPort.send({
          'type': 'response',
          'id': reqId,
          'ok': false,
          'error': '当前 JLink_x64.dll 未导出 JLINK_DownloadFile 符号，无法执行内置烧录',
        });
        return;
      }
      final firmwarePath = (message['firmwarePath'] as String? ?? '').trim();
      final firmwareFile = File(firmwarePath);
      if (firmwarePath.isEmpty || !firmwareFile.existsSync()) {
        eventPort.send({
          'type': 'response',
          'id': reqId,
          'ok': false,
          'error': '固件文件不存在：$firmwarePath',
        });
        return;
      }
      final flashWatch = Stopwatch()..start();
      final fileSize = firmwareFile.lengthSync();
      final fileName = firmwarePath.split(RegExp(r'[/\\]')).last;
      final baseAddrRaw = (message['baseAddress'] as String? ?? '').trim();
      final lower = firmwarePath.toLowerCase();
      final isBin = lower.endsWith('.bin');
      final formatLabel = lower.endsWith('.hex') || lower.endsWith('.ihex')
          ? 'Intel HEX'
          : isBin
          ? 'RAW BIN'
          : lower.endsWith('.axf')
          ? 'ARM AXF (ELF)'
          : 'ELF';
      final addr = isBin
          ? (RttInterfaceParams.parseAddress(baseAddrRaw) ?? 0x08000000)
          : 0;
      emitLog(
        '[1/5] 准备烧录：$fileName（$fileSize 字节，格式：$formatLabel，目标芯片：${params.targetDevice}）',
      );
      if (isBin) {
        emitLog('BIN 烧录起始地址：0x${addr.toRadixString(16).toUpperCase().padLeft(8, '0')}');
      }
      emitLog('[2/5] 暂停 RTT 轮询并挂起目标内核（Halt）…');
      rttControl(_kRttCmdStop, nullptr);
      jlinkHalt();
      emitLog('[3/5] 正在通过 JLINK_DownloadFile 擦写并编程 Flash…');
      final dlWatch = Stopwatch()..start();
      final pathPtr = firmwarePath.toNativeUtf8();
      int rc;
      try {
        rc = downloadFn(pathPtr, addr);
      } finally {
        calloc.free(pathPtr);
      }
      dlWatch.stop();
      if (rc < 0) {
        emitLog('错误：JLINK_DownloadFile 返回错误码 $rc（耗时 ${dlWatch.elapsedMilliseconds} ms）');
        configureRttSearch();
        rttControl(_kRttCmdStart, nullptr);
        eventPort.send({
          'type': 'response',
          'id': reqId,
          'ok': false,
          'error': 'J-Link 固件烧录失败（JLINK_DownloadFile 返回 $rc）',
        });
        return;
      }
      final dlMs = dlWatch.elapsedMilliseconds;
      final kbps = dlMs > 0 ? (fileSize / 1024.0) / (dlMs / 1000.0) : 0.0;
      emitLog(
        'Flash 编程完成（返回码 $rc，耗时 $dlMs ms，估算速率 ${kbps.toStringAsFixed(1)} KB/s）',
      );
      emitLog('[4/5] 复位目标芯片并恢复运行（Reset + Go）…');
      userRequestedHalt = false;
      jlinkReset();
      jlinkGo();
      emitLog('[5/5] 等待目标启动并重新挂接 _SEGGER_RTT…');
      // 等待新固件完成启动并初始化 _SEGGER_RTT 控制块
      sleep(const Duration(milliseconds: 120));
      configureRttSearch();
      rttControl(_kRttCmdStart, nullptr);
      recovery.onRxData();
      final upCount = queryNumBuf(0);
      final downCount = queryNumBuf(1);
      emitLog(
        'RTT 续接成功（${upCount}U / ${downCount}D），总耗时 ${flashWatch.elapsedMilliseconds} ms',
      );
      eventPort.send({
        'type': 'response',
        'id': reqId,
        'ok': true,
        'upChannelCount': upCount,
        'downChannelCount': downCount,
      });
    }
  });

  try {
    final healthWatch = Stopwatch()..start();
    while (running) {
      final readCount = rttRead(upChannel, readBuf, _kRttReadChunkSize);
      if (readCount > 0) {
        recovery.onRxData();
        healthWatch.reset();
        final copy = Uint8List.fromList(readBuf.asTypedList(readCount));
        eventPort.send({
          'type': 'rx',
          'channel': upChannel,
          'data': TransferableTypedData.fromList([copy]),
        });
        // 高吞吐突发期间零退避连续排空，让出微任务以响应写入/关闭指令
        await Future<void>.delayed(Duration.zero);
      } else if (readCount < 0) {
        final usbGone = isUsbGone();
        reportError(
          usbGone
              ? 'J-Link 探针已断开（USB 已拔出）'
              : 'J-Link RTT 读取失败（错误码 $readCount），目标或探针连接中断',
          usbGone: usbGone,
        );
        break;
      } else {
        // 空闲每 500ms 执行一次非侵入式健康检查，交由 JlinkPostFlashRecovery 决策恢复阶段。
        if (healthWatch.elapsedMilliseconds >= 500) {
          healthWatch.reset();
          final immediateErr = checkLinkHealth(probeTarget: false);
          if (immediateErr != null) {
            reportError(
              immediateErr.message,
              usbGone: immediateErr.usbDisconnected,
            );
            break;
          }
          if (jlinkIsHalted != null) {
            final action = recovery.onIdleTick(
              haltState: jlinkIsHalted(),
              userRequestedHalt: userRequestedHalt,
              readNumUpBuffers: () => queryNumBufRaw(0),
            );
            switch (action) {
              case JlinkHealthAction.none:
                break;
              case JlinkHealthAction.rescanRtt:
                configureRttSearch();
                rttControl(_kRttCmdStop, nullptr);
                rttControl(_kRttCmdStart, nullptr);
              case JlinkHealthAction.reconnectTarget:
                reportError(
                  '烧录/复位后 RTT 无数据，正在自动重连…',
                  usbGone: false,
                );
                break;
              case JlinkHealthAction.disconnectTarget:
                final usbGone = isUsbGone();
                reportError(
                  usbGone
                      ? 'J-Link 探针已断开（USB 已拔出）'
                      : 'J-Link 目标通信中断（调试线已拔出或目标芯片正在烧录/断电）',
                  usbGone: usbGone,
                );
                break;
            }
            if (!running) break;
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    }
  } finally {
    await cmdSub.cancel();
    commandPort.close();
    calloc.free(readBuf);
    // USB 物理拔出时禁止向正在卸载的 jlink.sys 发送 RTT STOP IOCTL，直接调用 jlinkClose 释放本地句柄。
    if (!usbDisconnected) {
      try {
        rttControl(_kRttCmdStop, nullptr);
      } catch (_) {}
    }
    try {
      jlinkClose();
    } catch (_) {}
  }
}
