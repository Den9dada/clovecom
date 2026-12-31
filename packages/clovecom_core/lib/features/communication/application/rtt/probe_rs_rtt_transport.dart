import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../../shared/transport/rtt_params.dart';
import '../serial/serial_write_result.dart';
import 'rtt_probe_scanner.dart';
import 'rtt_runtime_contract.dart';
import 'rtt_session_transport.dart';
import 'win32_job_object.dart';

/// 基于 `probe-rs` Rust Sidecar (`clovecom_rtt_probe.exe`) 的窄后端适配器。
class ProbeRsRttBackendAdapter implements RttBackendAdapter {
  /// 缓存同进程内各目标最近一次成功锁定的 RTT 控制块地址，重连/二次连接时通过 `--cb-hint`
  /// 16 字节定点快探，命中即可跳过全量 RAM 扫描大幅提速。
  static final Map<String, String> _lastKnownCbByTarget = {};

  static String _cbCacheKey(RttInterfaceParams params) =>
      '${params.targetDevice.trim().toLowerCase()}|${params.probeSerial.trim().toLowerCase()}';

  ProbeRsRttBackendAdapter._(
    this._process,
    this._job,
    this._params,
    this._controlBlockAddress,
    this.channels,
    Stream<String> stdoutLines,
  ) {
    _stdoutSub = stdoutLines.listen(
      _onLine,
      onDone: _onProcessGone,
      onError: (Object error) => _fail('probe-rs 通信流异常：$error'),
    );
    unawaited(_process.exitCode.then((_) => _onProcessGone()));
  }

  final Process _process;
  final Win32ProcessJob? _job;
  final RttInterfaceParams _params;
  final _rawIncoming = StreamController<RttBackendInput>.broadcast(sync: true);
  final _errors = StreamController<RttBackendFailure>.broadcast();
  final _flashLogs = StreamController<String>.broadcast();
  final Map<int, Completer<Map<String, dynamic>>> _pendingRequests = {};
  StreamSubscription<String>? _stdoutSub;
  final String _controlBlockAddress;
  @override
  final RttChannels channels;
  bool _closed = false;
  bool _failed = false;
  int _nextReqId = 1;

  static Future<ProbeRsRttBackendAdapter> open(
    RttInterfaceParams params, {
    String? overrideExePath,
  }) async {
    final exePath = overrideExePath?.trim().isNotEmpty == true
        ? overrideExePath!.trim()
        : resolveProbeRsSidecarPath();
    if (exePath == null || exePath.isEmpty) {
      throw StateError(
        '未找到 probe-rs Sidecar（clovecom_rtt_probe.exe）。'
        '请先在 packages/clovecom_core/native/rtt_probe 执行 cargo build --release',
      );
    }

    final cbHint = params.controlBlockMode == RttControlBlockMode.auto
        ? _lastKnownCbByTarget[_cbCacheKey(params)]
        : null;

    final args = <String>[
      'attach',
      '--target',
      params.targetDevice.trim(),
      '--interface',
      params.debugInterface.name,
      '--speed',
      '${params.speedKhz}',
      if (params.probeSerial.trim().isNotEmpty) ...[
        '--probe',
        params.probeSerial.trim(),
      ],
      params.hotAttach ? '--hot-attach' : '--connect-under-reset',
      '--cb-mode',
      params.controlBlockMode.name,
      if (params.controlBlockAddress.trim().isNotEmpty) ...[
        '--cb-addr',
        params.controlBlockAddress.trim(),
      ],
      if (params.controlBlockRangeSize.trim().isNotEmpty) ...[
        '--cb-size',
        params.controlBlockRangeSize.trim(),
      ],
      if (cbHint != null && cbHint.isNotEmpty) ...['--cb-hint', cbHint],
      if (params.elfPath.trim().isNotEmpty) ...['--elf', params.elfPath.trim()],
      '--up',
      '${params.upChannel}',
      '--down',
      '${params.downChannel}',
    ];

    final process = await Process.start(exePath, args);
    final job = Win32ProcessJob.createKillOnClose();
    job?.assignPid(process.pid);

    final stderrBuf = StringBuffer();
    final stderrSub = process.stderr
        .transform(utf8.decoder)
        .listen(stderrBuf.write);

    final broadcastLines = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .asBroadcastStream();

    final readyCompleter = Completer<Map<String, dynamic>>();
    final initSub = broadcastLines.listen(
      (line) {
        if (readyCompleter.isCompleted) return;
        final trimmed = line.trim();
        if (trimmed.isEmpty) return;
        try {
          final json = jsonDecode(trimmed);
          if (json is Map<String, dynamic>) {
            final type = json['type'];
            if (type == 'ready') {
              readyCompleter.complete(json);
            } else if (type == 'error') {
              readyCompleter.completeError(
                StateError(json['message']?.toString() ?? 'probe-rs 连接失败'),
              );
            }
          }
        } catch (_) {}
      },
      onDone: () {
        if (!readyCompleter.isCompleted) {
          final err = stderrBuf.toString().trim();
          readyCompleter.completeError(
            StateError(err.isEmpty ? 'probe-rs Sidecar 提前退出' : err),
          );
        }
      },
    );

    try {
      final ready = await readyCompleter.future.timeout(
        const Duration(seconds: 15),
      );
      await initSub.cancel();
      unawaited(stderrSub.cancel());
      final cbAddr = (ready['controlBlockAddress'] as String?) ?? '已锁定';
      if (cbAddr.startsWith('0x') || cbAddr.startsWith('0X')) {
        _lastKnownCbByTarget[_cbCacheKey(params)] = cbAddr;
      }
      return ProbeRsRttBackendAdapter._(
        process,
        job,
        params,
        cbAddr,
        RttChannels.fromMap(ready),
        broadcastLines,
      );
    } catch (_) {
      await initSub.cancel();
      await stderrSub.cancel();
      try {
        process.kill();
      } catch (_) {}
      job?.close();
      rethrow;
    }
  }

  void _onLine(String line) {
    if (_closed) return;
    final trimmed = line.trim();
    if (trimmed.isEmpty) return;
    Map<String, dynamic> msg;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, dynamic>) return;
      msg = decoded;
    } catch (_) {
      return;
    }
    final type = msg['type'];
    if (type == 'rx') {
      final b64 = msg['data'] as String?;
      if (b64 == null || b64.isEmpty) return;
      _rawIncoming.add((bytes: base64Decode(b64), channel: msg['channel'] as int?));
      return;
    }
    if (type == 'resp') {
      final id = (msg['id'] as num?)?.toInt();
      final completer = id == null ? null : _pendingRequests.remove(id);
      if (completer != null && !completer.isCompleted) {
        completer.complete(msg);
      }
      return;
    }
    if (type == 'flashLog') {
      final message = msg['message'] as String?;
      if (message != null && message.isNotEmpty) {
        _flashLogs.add(message);
      }
      return;
    }
    if (type == 'error') {
      _fail(
        msg['message']?.toString() ?? 'probe-rs 会话异常',
        usbDisconnected: msg['usbDisconnected'] == true,
      );
    }
  }

  void _onProcessGone() {
    if (!_closed) _fail('probe-rs 调试进程已断开');
  }

  void _fail(String reason, {bool usbDisconnected = false}) {
    if (_closed || _failed) return;
    _failed = true;
    _errors.add(RttBackendFailure(reason, usbDisconnected: usbDisconnected));
    for (final c in _pendingRequests.values) {
      if (!c.isCompleted) c.complete({'ok': false, 'error': reason});
    }
    _pendingRequests.clear();
  }

  Future<Map<String, dynamic>> _sendCommand(
    Map<String, dynamic> payload, {
    Duration timeout = const Duration(seconds: 5),
  }) {
    final id = _nextReqId++;
    final completer = Completer<Map<String, dynamic>>();
    _pendingRequests[id] = completer;
    try {
      _process.stdin.writeln(jsonEncode({...payload, 'id': id}));
    } catch (error) {
      _pendingRequests.remove(id);
      return Future.value({'ok': false, 'error': '向 probe-rs 发送指令失败：$error'});
    }
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pendingRequests.remove(id);
        return {'ok': false, 'timeout': true, 'error': 'probe-rs 操作超时'};
      },
    );
  }

  @override
  RttBackendKind get backend => RttBackendKind.probeRs;

  @override
  String get peer => 'probe-rs · ${_params.targetDevice.trim()}';

  @override
  String get detail =>
      'probe-rs · ${_params.debugInterface.label} ${_params.speedKhz} kHz';

  @override
  String get controlBlockAddress => _controlBlockAddress;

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
    final res = await _sendCommand(
      {
        'cmd': 'write',
        'channel': downChannel,
        'data': base64Encode(bytes),
      },
      timeout: Duration(milliseconds: timeoutMs.clamp(500, 30000)),
    );
    if (res['ok'] == true) {
      return SerialWriteResult.success((res['written'] as num?)?.toInt() ?? 0);
    }
    return SerialWriteResult.failure(
      res['error']?.toString() ?? 'probe-rs RTT 写入失败',
      acceptedBytes: 0,
    );
  }

  @override
  Future<RttChannelSelection> setChannels(RttChannelSelection requested) async =>
      decodeRttSelection(await _sendCommand({
        'cmd': 'setChannel',
        'upChannel': requested.up,
        'downChannel': requested.down,
      }));

  @override
  Future<RttChannelSelection> readChannels() async =>
      decodeRttSelection(await _sendCommand({'cmd': 'readChannels'}));

  @override
  Future<RttBackendActionResult> performAction(RttRuntimeAction action) async {
    final res = await _sendCommand({'cmd': 'action', 'action': action.wireName});
    if (res['ok'] != true) {
      throw StateError(res['error']?.toString() ?? 'probe-rs 控制动作失败');
    }
    return RttBackendActionResult(
      halted: res['halted'] as bool?,
      controlBlockAddress: res['controlBlockAddress'] as String?,
      channels: res.containsKey('upChannels') ? RttChannels.fromMap(res) : null,
    );
  }

  @override
  Future<RttBackendActionResult> flashFirmware({
    required String firmwarePath,
    String? baseAddress,
  }) async {
    final res = await _sendCommand(
      {
        'cmd': 'flash',
        'firmwarePath': firmwarePath,
        if (baseAddress != null && baseAddress.trim().isNotEmpty)
          'baseAddress': baseAddress.trim(),
      },
      timeout: const Duration(seconds: 120),
    );
    if (res['ok'] != true) {
      throw StateError(res['error']?.toString() ?? 'probe-rs 固件烧录失败');
    }
    final cbAddr = res['controlBlockAddress'] as String?;
    if (cbAddr != null && (cbAddr.startsWith('0x') || cbAddr.startsWith('0X'))) {
      _lastKnownCbByTarget[_cbCacheKey(_params)] = cbAddr;
    }
    return RttBackendActionResult(
      halted: false,
      controlBlockAddress: cbAddr,
      channels: res.containsKey('upChannels') ? RttChannels.fromMap(res) : null,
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
      _process.stdin.writeln(jsonEncode({'id': _nextReqId++, 'cmd': 'close'}));
      await _process.stdin.flush();
      await _process.stdin.close();
    } catch (_) {}
    await _stdoutSub?.cancel();
    try {
      await _process.exitCode.timeout(const Duration(milliseconds: 600));
    } catch (_) {
      try {
        _process.kill();
      } catch (_) {}
    }
    _job?.close();
    await _rawIncoming.close();
    await _errors.close();
    await _flashLogs.close();
  }
}
