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
  ProbeRsRttBackendAdapter._(
    this._process,
    this._job,
    this._params,
    this._controlBlockAddress,
    this._upChannelCount,
    this._downChannelCount,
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
  final _rawIncoming = StreamController<Uint8List>.broadcast(sync: true);
  final _errors = StreamController<RttBackendFailure>.broadcast();
  final Map<int, Completer<Map<String, dynamic>>> _pendingRequests = {};
  StreamSubscription<String>? _stdoutSub;
  final String _controlBlockAddress;
  final int _upChannelCount;
  final int _downChannelCount;
  bool _closed = false;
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
      final upList = ready['upChannels'] as List?;
      final downList = ready['downChannels'] as List?;
      return ProbeRsRttBackendAdapter._(
        process,
        job,
        params,
        cbAddr,
        upList?.length ?? 1,
        downList?.length ?? 1,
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
      _rawIncoming.add(base64Decode(b64));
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
    if (_closed) return;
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
        return {'ok': false, 'error': 'probe-rs 操作超时'};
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
  Stream<RttBackendFailure> get errors => _errors.stream;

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
  Future<void> setChannels({
    required int upChannel,
    required int downChannel,
  }) async {
    await _sendCommand({
      'cmd': 'setChannel',
      'upChannel': upChannel,
      'downChannel': downChannel,
    });
  }

  @override
  Future<RttBackendActionResult> performAction(RttRuntimeAction action) async {
    final res = await _sendCommand({'cmd': 'action', 'action': action.wireName});
    if (res['ok'] != true) {
      throw StateError(res['error']?.toString() ?? 'probe-rs 控制动作失败');
    }
    return RttBackendActionResult(
      halted: res['halted'] as bool?,
      controlBlockAddress: res['controlBlockAddress'] as String?,
      upChannelCount: (res['upChannelCount'] as num?)?.toInt(),
      downChannelCount: (res['downChannelCount'] as num?)?.toInt(),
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
  }
}
