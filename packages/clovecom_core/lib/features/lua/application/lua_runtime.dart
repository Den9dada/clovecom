// 公开依赖参数映射到私有实现字段。
// ignore_for_file: prefer_initializing_formals
import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../shared/scripting/lua_script_contract.dart';
import '../../../shared/transport/connections.dart';
import '../../../shared/transport/lua_source.dart';
import '../../../shared/transport/recording.dart';
import '../domain/interaction_protocol.dart';
import 'lua_general_run.dart';
import 'lua_ipc_codec.dart';
import 'lua_worker_process.dart';

enum ProtocolRunTerminal { done, failed, cancelled }

class ProtocolRunEvent {
  ProtocolRunEvent._({
    this.progress,
    this.transferredBytes,
    this.log,
    this.terminal,
    this.error,
  });
  factory ProtocolRunEvent.progress(int value, {int? transferredBytes}) =>
      ProtocolRunEvent._(progress: value, transferredBytes: transferredBytes);
  factory ProtocolRunEvent.transferred(int bytes) =>
      ProtocolRunEvent._(transferredBytes: bytes);
  factory ProtocolRunEvent.log(String message) =>
      ProtocolRunEvent._(log: message);
  factory ProtocolRunEvent.finished(
    ProtocolRunTerminal terminal, {
    String? error,
  }) => ProtocolRunEvent._(terminal: terminal, error: error);
  final int? progress;
  final int? transferredBytes;
  final String? log;
  final ProtocolRunTerminal? terminal;
  final String? error;
}

abstract interface class ProtocolRun {
  Stream<ProtocolRunEvent> get events;
  Future<void> get released;
  Future<void> cancel();
}

class LuaHostError implements Exception {
  const LuaHostError(this.code, this.message, [this.details]);
  final String code;
  final String message;
  final Object? details;
  Map<String, dynamic> toJson() => {
    'code': code,
    'message': message,
    if (details != null) 'details': details,
  };
  @override
  String toString() => '$code：$message';
}

/// 每次执行固定一个物理会话；测试可注入同样的字节、写入及运行时接口。
class LuaRunContext {
  LuaRunContext({
    ConnectionConfig? config,
    LuaSource? source,
    required this.inbound,
    required this.send,
    this.sendWithTimeout,
    this.sendTo,
    this.lastPeer,
    Map<String, dynamic> runtimeSchema = const {},
    this.readRuntime,
    this.writeRuntime,
    this.isClosed,
    Uint8List? inputFile,
    bool inputFileOwned = false,
    this.inputFileName = 'data.bin',
    this.outputDirectory,
    Map<String, dynamic> target = const {},
    this.peerIsManaged = false,
  }) : assert(config == null || source == null),
       source =
           source ??
           LuaSource.fromLegacy(
             config ?? (throw ArgumentError('缺少 Lua 连接来源')),
           ),
       inputFile = _inputFileSnapshot(inputFile, owned: inputFileOwned),
       target = _frozenMap(target),
       runtimeSchema = _frozenMap(runtimeSchema);
  final LuaSource source;
  final Stream<RawPacket> inbound;
  final Future<void> Function(Uint8List) send;

  /// 可选带剩余超时毫秒数的写入回调，使底层传输尊重 Lua 侧 deadline。
  final Future<void> Function(Uint8List data, int timeoutMs)? sendWithTimeout;
  final Future<void> Function(Uint8List, String, int)? sendTo;
  final String? lastPeer;
  final Map<String, dynamic> runtimeSchema;
  final Future<Map<String, dynamic>> Function()? readRuntime;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>)?
  writeRuntime;
  final bool Function()? isClosed;
  final Uint8List? inputFile;
  final String inputFileName;
  final Directory? outputDirectory;
  final Map<String, dynamic> target;
  final bool peerIsManaged;
}

/// 发布版只使用应用随附的解释器，开发/测试允许使用本工作区构建产物。
class LuaRuntime {
  LuaRuntime({String? executable, String? sdk})
    : _executable = executable,
      _sdk = sdk;
  final String? _executable;
  final String? _sdk;

  static const limits = <String, int>{
    'max_frame_bytes': 65536,
    'max_rx_bytes': 1048576,
    'max_queued_frames': 4096,
    'max_write_bytes': 65536,
    'max_artifact_read_bytes': 65536,
    'max_log_entry_bytes': 4096,
    'max_processes': 4,
    'max_file_bytes': 16777216,
    'max_rx_packets': 4096,
  };

  static int _processes = 0;
  static final Map<String, LuaSyntaxValidator> _validators = {};

  static bool _reserveProcess() {
    if (_processes >= limits['max_processes']!) return false;
    _processes++;
    return true;
  }

  static Future<void> disposeValidators() async {
    final active = _validators.values.toList();
    _validators.clear();
    await Future.wait(active.map((v) => v.dispose()));
  }

  ({String executable, String sdk}) get paths {
    final appDir = File(Platform.resolvedExecutable).parent;
    final app = appDir.path;
    final parentApp = appDir.parent.path;
    final executableCandidates = [
      ?_executable,
      '$app/lua/clovecom_lua_runner.exe',
      // CLI 位于 <安装目录>/bin/clovecom.exe 时，向上一级目录查找共享 lua/ 资源。
      '$parentApp/lua/clovecom_lua_runner.exe',
      if (!const bool.fromEnvironment('dart.vm.product')) ...[
        '${Directory.current.path}/build/lua_runner/Release/clovecom_lua_runner.exe',
        '${Directory.current.path}/build/lua_runner/clovecom_lua_runner',
      ],
    ];
    final executable = executableCandidates
        .where((path) => File(path).existsSync())
        .firstOrNull;
    final sdkCandidates = [
      ?_sdk,
      if (executable != null) '${File(executable).parent.path}/host_sdk.lua',
      if (!const bool.fromEnvironment('dart.vm.product'))
        '${Directory.current.path}/native/lua_runner/host_sdk.lua',
    ];
    final sdk = sdkCandidates
        .where((path) => File(path).existsSync())
        .firstOrNull;
    if (executable == null || sdk == null) {
      throw const LuaHostError(
        'RuntimeUnavailable',
        'Lua 工作进程未随应用安装，请重新构建 Windows 应用',
      );
    }
    return (
      executable: File(executable).absolute.path,
      sdk: File(sdk).absolute.path,
    );
  }

  Future<List<ScriptDiagnostic>> validate(InteractionProtocol protocol) async {
    final diagnostics = <ScriptDiagnostic>[];
    try {
      protocol.metadata;
    } catch (error) {
      diagnostics.add(ScriptDiagnostic('$error', line: 1));
    }
    try {
      final location = paths;
      final key = '${location.executable}|${location.sdk}';
      final validator = _validators.putIfAbsent(
        key,
        () => LuaSyntaxValidator(
          executable: location.executable,
          sdk: location.sdk,
        ),
      );
      final result = await validator.validateSource(protocol.source);
      if (result['valid'] != true) {
        final message = result['error'] as String? ?? 'Lua语法错误';
        final line = RegExp(r'protocol\.lua:(\d+):').firstMatch(message);
        diagnostics.add(
          ScriptDiagnostic(
            message,
            line: line == null ? null : int.parse(line.group(1)!),
          ),
        );
      }
    } catch (error) {
      diagnostics.add(ScriptDiagnostic('无法校验脚本：$error'));
    }
    return List.unmodifiable(diagnostics);
  }

  Future<List<ScriptDiagnostic>> validateSyntaxOnly(String source) async {
    final diagnostics = <ScriptDiagnostic>[];
    try {
      final location = paths;
      final key = '${location.executable}|${location.sdk}';
      final validator = _validators.putIfAbsent(
        key,
        () => LuaSyntaxValidator(
          executable: location.executable,
          sdk: location.sdk,
        ),
      );
      final result = await validator.validateSource(source);
      if (result['valid'] != true) {
        final message = result['error'] as String? ?? 'Lua语法错误';
        final line = RegExp(r'(?:protocol|script)\.lua:(\d+):').firstMatch(message);
        diagnostics.add(
          ScriptDiagnostic(
            message,
            line: line == null ? null : int.parse(line.group(1)!),
          ),
        );
      }
    } catch (error) {
      diagnostics.add(ScriptDiagnostic('无法校验脚本：$error'));
    }
    return List.unmodifiable(diagnostics);
  }

  LuaRun start(InteractionProtocol protocol, LuaRunContext context) =>
      LuaRun._(this, protocol, context);

  LuaGeneralRun startGeneral(String source, {String? workingDirectory}) =>
      LuaGeneralProcessRun(
        runtime: this,
        source: source,
        workingDirectory: workingDirectory,
      );
}

Map<String, dynamic> scriptSourceConfig(ConnectionConfig config) =>
    LuaSource.fromLegacy(config).toJson();

class _QueuedPacket {
  const _QueuedPacket({
    required this.bytes,
    required this.packet,
    required this.rxSeq,
    required this.sessionId,
    required this.receivedAtMs,
  });

  final Uint8List bytes;
  final RawPacket packet;
  final int rxSeq;
  final String sessionId;
  final int receivedAtMs;

  /// 仅单包模式（link:recv / reader(mode='packet')）按需物化元数据，流式读取零分配。
  Map<String, dynamic> buildMetadata() => {
    'connection_id': packet.connectionId,
    'epoch': packet.epoch,
    'source_sequence': packet.sequence,
    'received_at': packet.receivedAt.toUtc().toIso8601String(),
    'byte_length': bytes.length,
    'datagram': packet.datagram,
    'peer': packet.peer,
    'rx_seq': rxSeq,
    'session_id': sessionId,
    'first_received_at': receivedAtMs,
    'last_received_at': receivedAtMs,
  };
}

class LuaRun implements ProtocolRun {
  LuaRun._(this.runtime, this.protocol, this.context) {
    _subscription = context.inbound.listen(
      _receive,
      onError: (Object error) =>
          _finish(ProtocolRunTerminal.failed, error: 'Disconnected：$error'),
      onDone: () =>
          _finish(ProtocolRunTerminal.failed, error: 'SessionLost：物理会话已关闭'),
    );
    _hasProcessPermit = LuaRuntime._reserveProcess();
    _pin = _configuredPeer();
    // 返回句柄后再启动，订阅者不会错过同步失败或第一个进度事件。
    unawaited(Future<void>.delayed(Duration.zero, _start));
  }

  static const int _outputFlushThresholdBytes = 256 * 1024;
  static const int _maxLogsPerSecond = 1000;

  final LuaRuntime runtime;
  late final bool _hasProcessPermit;
  final InteractionProtocol protocol;
  final LuaRunContext context;
  final _events = StreamController<ProtocolRunEvent>.broadcast(sync: true);
  final _released = Completer<void>();
  final _interruptions = StreamController<void>.broadcast(sync: true);
  final _clock = Stopwatch()..start();
  final Queue<_QueuedPacket> _incoming = Queue();
  final Set<Future<void>> _writes = {};
  late final StreamSubscription<RawPacket> _subscription;
  Completer<void>? _available;
  LuaWorkerProcess? _worker;
  Future<LuaWorkerProcess>? _spawning;
  Timer? _watchdog;
  bool _revoked = false;
  bool _cancelled = false;
  int _queuedBytes = 0;
  int _sequence = 0;
  int _operationCount = 0;
  int _logWindowStartMs = 0;
  int _logWindowCount = 0;
  int _runLimit = 3600000;
  Map<String, dynamic>? _pin;
  Map<String, dynamic>? _baseline;
  IOSink? _outputSink;
  File? _outputTempFile;
  File? _outputTargetFile;
  int _outputWrittenBytes = 0;
  int _unflushedOutputBytes = 0;
  bool _outputFinished = false;
  Map<String, dynamic>? resultData;
  Map<String, dynamic>? progress;
  final String sessionId = 'run-${DateTime.now().microsecondsSinceEpoch}';

  @override
  Stream<ProtocolRunEvent> get events => Stream.multi((controller) {
    final subscription = _events.stream.listen(
      controller.addSync,
      onError: controller.addErrorSync,
      onDone: controller.closeSync,
    );
    controller.onCancel = subscription.cancel;
    controller.onPause = () {
      // 立刻脱离事件源；只保留关闭通知，暂停不能变成无界Stream邮箱。
      unawaited(subscription.cancel());
      controller.closeSync();
      scheduleMicrotask(
        () => _finish(
          ProtocolRunTerminal.failed,
          error: 'ResourceLimit：Lua事件观察已暂停',
        ),
      );
    };
  }, isBroadcast: true);

  @override
  Future<void> get released => _released.future;

  Map<String, dynamic>? _configuredPeer() {
    final c = context.source;
    if (!c.datagram) return null;
    if (c.remoteHost != null) {
      return {'host': c.remoteHost, 'port': c.remotePort};
    }
    final peer = context.lastPeer;
    if (peer == null) return null;
    final split = peer.lastIndexOf(':');
    if (split < 0) return null;
    final port = int.tryParse(peer.substring(split + 1));
    return port == null
        ? null
        : {'host': peer.substring(0, split), 'port': port};
  }

  void _receive(RawPacket packet) {
    if (_revoked) return;
    if (!context.peerIsManaged && packet.datagram && packet.peer != null) {
      final split = packet.peer!.lastIndexOf(':');
      if (split >= 0) {
        final peer = {
          'host': packet.peer!.substring(0, split),
          'port': int.tryParse(packet.peer!.substring(split + 1)),
        };
        _pin ??= peer;
        if (peer['host'] != _pin!['host'] || peer['port'] != _pin!['port']) {
          return;
        }
      }
    }
    if (_queuedBytes + packet.bytes.length >
            LuaRuntime.limits['max_rx_bytes']! ||
        _incoming.length >= LuaRuntime.limits['max_rx_packets']!) {
      _finish(ProtocolRunTerminal.failed, error: 'BufferOverflow：脚本接收队列超限');
      return;
    }
    _queuedBytes += packet.bytes.length;
    final nowMs = _clock.elapsedMilliseconds;
    final rawBytes = packet.bytes is Uint8List
        ? packet.bytes as Uint8List
        : Uint8List.fromList(packet.bytes);
    _incoming.add(
      _QueuedPacket(
        bytes: rawBytes,
        packet: packet,
        rxSeq: ++_sequence,
        sessionId: sessionId,
        receivedAtMs: nowMs,
      ),
    );
    _available?.complete();
    _available = null;
  }

  Future<void> _start() async {
    try {
      _ensureActive();
      if (!_hasProcessPermit) {
        throw const LuaHostError('ResourceLimit', 'Lua进程总量超过4个，请等待其他运行释放');
      }
      if ((context.inputFile?.length ?? 0) >
          LuaRuntime.limits['max_file_bytes']!) {
        throw const LuaHostError('ResourceLimit', '单次文件超过 16 MiB 上限');
      }
      final metadata = protocol.metadata;
      final limit = metadata.limits['run_timeout_ms'];
      if (limit != null) _runLimit = _int(limit, 'run_timeout_ms', 1, 86400000);
      _watchdog = Timer(
        Duration(milliseconds: _runLimit),
        () => _finish(
          ProtocolRunTerminal.failed,
          error: 'ResourceLimit：脚本总运行期限已到',
        ),
      );
      final capabilities = <String, bool>{
        'link.channel': true,
        'link.raw': true,
        'data_source.config.read': true,
        'data_source.runtime.read': true,
        'data_source.runtime.serial.lines': context.runtimeSchema.isNotEmpty,
        'input.file': context.inputFile != null,
        'output.file': context.outputDirectory != null,
      };
      for (final required in metadata.requiredCapabilities) {
        if (capabilities[required] != true) {
          throw LuaHostError('CapabilityDenied', '缺少必需能力：$required');
        }
      }
      final initial = metadata.dataSource['runtime_initial'];
      if (initial is Map && initial.isNotEmpty) {
        await _setRuntime(Map<String, dynamic>.from(initial), _runLimit);
      }
      _ensureActive();
      final location = runtime.paths;
      _spawning = LuaWorkerProcess.start(location.executable, [location.sdk]);
      final worker = await _spawning!;
      _worker = worker;
      if (_revoked) {
        return;
      }
      await worker.sendBytes(
        LuaBinaryCodec.encodeJson(LuaFrameType.jsonResp, 0, {
          'source': protocol.source,
          'limits': LuaRuntime.limits,
          'capabilities': capabilities,
          'source_config': context.source.toJson(),
          'link': {
            'transport': context.source.transport,
            'datagram': context.source.datagram,
            'session_id': sessionId,
            'peer': _pin,
          },
          'target': context.target,
          if (context.inputFile != null)
            'input_file': {
              'id': 'input_file',
              'display_name': context.inputFileName,
              'size': context.inputFile!.length,
            },
          if (context.outputDirectory != null)
            'output_file': {'directory': context.outputDirectory!.path},
        }),
      );
      _log('[Lua ${protocol.name} ${protocol.digest.substring(0, 8)}] 开始执行');
      await for (final frame in worker.frames) {
        if (_revoked) break;
        await _handleFrame(frame);
      }
      final exit = await worker.exitCode;
      if (!_revoked) {
        _finish(
          ProtocolRunTerminal.failed,
          error: 'ScriptError：脚本未提供终态，退出码 $exit ${worker.stderrText}',
        );
      }
    } catch (error) {
      _finish(
        _cancelled ? ProtocolRunTerminal.cancelled : ProtocolRunTerminal.failed,
        error: '$error',
      );
    }
  }

  void _log(String message) {
    final bytes = utf8.encode(message);
    var clipped = message;
    if (bytes.length > LuaRuntime.limits['max_log_entry_bytes']!) {
      // 留出截断提示及半个UTF8字符的替换空间，最终仍不超过4KiB。
      final prefix = utf8.decode(bytes.sublist(0, 4064), allowMalformed: true);
      clipped = '$prefix…（截断）';
    }
    _events.add(ProtocolRunEvent.log(clipped));
  }

  void _ensureActive() {
    if (_revoked || _cancelled) {
      throw const LuaHostError('Cancelled', '运行权限已撤销');
    }
    if (context.isClosed?.call() == true) {
      throw const LuaHostError('SessionLost', '物理会话已关闭');
    }
  }

  /// 根据相对超时毫秒数（-1 表示无期限）计算本次宿主时钟下的绝对截止点。
  int _deadlineFromTimeout(int timeoutMs) {
    if (timeoutMs < 0) return _runLimit;
    final target = _clock.elapsedMilliseconds + timeoutMs;
    return target > _runLimit ? _runLimit : target;
  }

  int _deadlineFromArgs(Map<String, dynamic> args) {
    final timeout = args['timeout_ms'];
    if (timeout != null) {
      return _deadlineFromTimeout(_int(timeout, 'timeout_ms', -1, 86400000));
    }
    final legacy = args['deadline'];
    return legacy == null
        ? _runLimit
        : _int(legacy, 'deadline', 0, 9007199254740991).clamp(0, _runLimit);
  }

  Future<T> _wait<T>(
    Future<T> operation,
    int deadline, {
    bool write = false,
  }) async {
    _ensureActive();
    final result = Completer<T>();
    final left = deadline - _clock.elapsedMilliseconds;
    if (left <= 0) {
      throw LuaHostError(write ? 'OutcomeUnknown' : 'Timeout', '操作期限已到');
    }
    final timer = Timer(Duration(milliseconds: left), () {
      if (!result.isCompleted) {
        result.completeError(
          LuaHostError(
            write ? 'OutcomeUnknown' : 'Timeout',
            '操作超时',
            write ? {'write_state': 'unknown'} : null,
          ),
        );
      }
    });
    final subscription = _interruptions.stream.listen((_) {
      if (!result.isCompleted) {
        result.completeError(const LuaHostError('Cancelled', '运行已停止'));
      }
    });
    unawaited(
      operation.then(
        (value) {
          if (!result.isCompleted) result.complete(value);
        },
        onError: (Object error, StackTrace stack) {
          if (!result.isCompleted) result.completeError(error, stack);
        },
      ),
    );
    try {
      return await result.future;
    } finally {
      timer.cancel();
      await subscription.cancel();
    }
  }

  Future<void> _sendError(int id, Object error) async {
    if (_revoked || _worker == null) return;
    final detail = error is LuaHostError
        ? error.toJson()
        : {
            'code': error is UnsupportedError
                ? 'UnsupportedSetting'
                : 'HostError',
            'message': '$error',
          };
    await _worker!.sendBytes(LuaBinaryCodec.encodeErrorReply(id, detail));
  }

  Future<void> _handleFrame(LuaIpcFrame frame) async {
    if (_revoked) return;
    if (frame.type == LuaFrameType.jsonReq && frame.id == 0) {
      final message = jsonDecode(utf8.decode(frame.body)) as Map<String, dynamic>;
      if (message['event'] == 'result') {
        if (message['ok'] == true && !_cancelled) {
          resultData = _frozenMap(
            Map<String, dynamic>.from(message['value'] as Map),
          );
          if (jsonEncode(resultData).length > 65536) {
            throw const LuaHostError('ResourceLimit', '流程结果超过 64 KiB');
          }
          _finish(ProtocolRunTerminal.done);
        } else {
          _finish(
            _cancelled
                ? ProtocolRunTerminal.cancelled
                : ProtocolRunTerminal.failed,
            error: jsonEncode(message['error']),
          );
        }
        return;
      }
    }

    if (frame.id != ++_operationCount) {
      throw const LuaHostError('ProtocolViolation', 'IPC 请求编号无效');
    }

    try {
      switch (frame.type) {
        case LuaFrameType.sendReq:
          if (frame.body.length < 8) {
            throw const LuaHostError('ProtocolViolation', '发送请求帧截断');
          }
          final timeoutMs = LuaBinaryCodec.readInt64(frame.body, 0);
          final data = Uint8List.sublistView(frame.body, 8);
          final receipt = await _handleSend(data, _deadlineFromTimeout(timeoutMs));
          if (!_revoked) {
            await _worker!.sendBytes(
              LuaBinaryCodec.encodeJsonReply(frame.id, receipt),
            );
          }
        case LuaFrameType.recvReq:
          if (frame.body.length < 8) {
            throw const LuaHostError('ProtocolViolation', '接收请求帧截断');
          }
          final timeoutMs = LuaBinaryCodec.readInt64(frame.body, 0);
          final packet = await _handleReceive(_deadlineFromTimeout(timeoutMs));
          if (!_revoked) {
            await _worker!.sendBytes(
              LuaBinaryCodec.encodeRecvReply(
                frame.id,
                packet.buildMetadata(),
                packet.bytes,
              ),
            );
          }
        case LuaFrameType.recvStreamReq:
          if (frame.body.length < 12) {
            throw const LuaHostError('ProtocolViolation', '流式接收请求帧截断');
          }
          final timeoutMs = LuaBinaryCodec.readInt64(frame.body, 0);
          final maxBytes = LuaBinaryCodec.readUint32(frame.body, 8);
          final chunk = await _handleReceiveStream(
            _deadlineFromTimeout(timeoutMs),
            maxBytes,
          );
          if (!_revoked) {
            await _worker!.sendBytes(
              LuaBinaryCodec.encodeBytesReply(frame.id, chunk),
            );
          }
        case LuaFrameType.fileReadReq:
          if (frame.body.length < 20) {
            throw const LuaHostError('ProtocolViolation', '文件读取请求帧截断');
          }
          final offset = LuaBinaryCodec.readInt64(frame.body, 8);
          final count = LuaBinaryCodec.readUint32(frame.body, 16);
          final chunk = _handleFileRead(offset, count);
          if (!_revoked) {
            await _worker!.sendBytes(
              LuaBinaryCodec.encodeBytesReply(frame.id, chunk),
            );
          }
        case LuaFrameType.outputWriteReq:
          if (frame.body.length < 8) {
            throw const LuaHostError('ProtocolViolation', '输出写入请求帧截断');
          }
          final timeoutMs = LuaBinaryCodec.readInt64(frame.body, 0);
          final chunk = Uint8List.sublistView(frame.body, 8);
          final receipt = await _handleOutputWrite(
            chunk,
            _deadlineFromTimeout(timeoutMs),
          );
          if (!_revoked) {
            await _worker!.sendBytes(
              LuaBinaryCodec.encodeJsonReply(frame.id, receipt),
            );
          }
        case LuaFrameType.jsonReq:
          final message =
              jsonDecode(utf8.decode(frame.body)) as Map<String, dynamic>;
          final args = Map<String, dynamic>.from(
            message['args'] as Map? ?? const {},
          );
          final value = await _dispatchJson(message['op'] as String, args);
          if (!_revoked) {
            await _worker!.sendBytes(
              LuaBinaryCodec.encodeJsonReply(frame.id, value),
            );
          }
        default:
          throw LuaHostError('ProtocolViolation', '不支持的 IPC 帧类型：${frame.type}');
      }
    } catch (error) {
      await _sendError(frame.id, error);
    }
  }

  Future<Map<String, dynamic>> _handleSend(Uint8List data, int deadline) async {
    _ensureActive();
    final remaining = deadline - _clock.elapsedMilliseconds;
    if (remaining <= 0) {
      throw const LuaHostError('Timeout', '发送前期限已到', {
        'write_state': 'none',
      });
    }
    if (data.length > LuaRuntime.limits['max_write_bytes']!) {
      throw const LuaHostError('ResourceLimit', '发送块超过上限');
    }
    final Future<void> sending;
    if (context.source.datagram && !context.peerIsManaged) {
      if (_pin == null || context.sendTo == null) {
        throw const LuaHostError(
          'DestinationUnavailable',
          'UDP 无固定对端，请先配置远端地址或等待设备上报',
        );
      }
      sending = Future.sync(
        () => context.sendTo!(
          data,
          _pin!['host'] as String,
          _pin!['port'] as int,
        ),
      );
    } else if (context.sendWithTimeout != null) {
      sending = Future.sync(() => context.sendWithTimeout!(data, remaining));
    } else {
      sending = Future.sync(() => context.send(data));
    }
    _writes.add(sending);
    unawaited(
      sending.then(
        (_) => _writes.remove(sending),
        onError: (Object _) => _writes.remove(sending),
      ),
    );
    await _wait(sending, deadline, write: true);
    return {
      'write_id': _operationCount,
      'accepted_bytes': data.length,
      'completion_layer': 'transport_write',
      'completed_at': _clock.elapsedMilliseconds,
    };
  }

  Future<_QueuedPacket> _handleReceive(int deadline) async {
    _ensureActive();
    while (_incoming.isEmpty) {
      _available ??= Completer<void>();
      await _wait(_available!.future, deadline);
    }
    final packet = _incoming.removeFirst();
    _queuedBytes -= packet.bytes.length;
    return packet;
  }

  /// 流式合并拉取：在单次 IPC 往返中尽可能合并已积压字节，跳过 JSON 元数据编解码。
  Future<Uint8List> _handleReceiveStream(int deadline, int maxBytes) async {
    _ensureActive();
    while (_incoming.isEmpty) {
      _available ??= Completer<void>();
      await _wait(_available!.future, deadline);
    }
    final limit = maxBytes <= 0
        ? LuaRuntime.limits['max_frame_bytes']!
        : maxBytes.clamp(1, LuaBinaryCodec.maxFramePayload - 5);
    final first = _incoming.removeFirst();
    _queuedBytes -= first.bytes.length;
    if (_incoming.isEmpty ||
        first.bytes.length >= limit ||
        first.bytes.length + _incoming.first.bytes.length > limit) {
      return first.bytes;
    }
    final builder = BytesBuilder(copy: false)..add(first.bytes);
    var total = first.bytes.length;
    while (_incoming.isNotEmpty) {
      final nextLen = _incoming.first.bytes.length;
      if (total + nextLen > limit) break;
      final next = _incoming.removeFirst();
      _queuedBytes -= nextLen;
      builder.add(next.bytes);
      total += nextLen;
    }
    return builder.takeBytes();
  }

  Uint8List _handleFileRead(int offset, int count) {
    _ensureActive();
    final data = context.inputFile;
    if (data == null) {
      throw const LuaHostError('CapabilityDenied', '本流程没有文件输入');
    }
    if (offset < 0 || offset > data.length) {
      throw const LuaHostError('RangeError', '文件偏移 超出范围');
    }
    if (count < 0 || count > LuaRuntime.limits['max_artifact_read_bytes']!) {
      throw const LuaHostError('RangeError', '文件块长度 超出范围');
    }
    if (count > data.length - offset) {
      throw const LuaHostError('RangeError', '文件读取越界');
    }
    return Uint8List.sublistView(data, offset, offset + count);
  }

  Future<Map<String, dynamic>> _handleOutputWrite(
    Uint8List chunk,
    int deadline,
  ) async {
    _ensureActive();
    final sink = _outputSink;
    if (sink == null) {
      throw const LuaHostError('ProtocolViolation', '请先调用 output.file:create');
    }
    if (_outputWrittenBytes + chunk.length >
        LuaRuntime.limits['max_file_bytes']!) {
      throw const LuaHostError('ResourceLimit', '接收文件超过 16 MiB 上限');
    }
    sink.add(chunk);
    _outputWrittenBytes += chunk.length;
    _unflushedOutputBytes += chunk.length;
    if (_unflushedOutputBytes >= _outputFlushThresholdBytes) {
      _unflushedOutputBytes = 0;
      await _wait(sink.flush(), deadline);
    }
    return {'written_bytes': _outputWrittenBytes};
  }

  Future<Object?> _dispatchJson(String op, Map<String, dynamic> args) async {
    _ensureActive();
    final deadline = _deadlineFromArgs(args);
    switch (op) {
      case 'now':
        return _clock.elapsedMilliseconds;
      case 'check':
        return true;
      case 'mark':
        return _sequence;
      case 'sleep':
        final ms = _int(args['ms'], '延时', 0, 86400000);
        final done = Completer<void>();
        final timer = Timer(Duration(milliseconds: ms), done.complete);
        try {
          await _wait(done.future, deadline);
        } finally {
          timer.cancel();
        }
        return null;
      case 'discard':
        final count = _incoming.length, bytes = _queuedBytes;
        _incoming.clear();
        _queuedBytes = 0;
        _log('脚本主动丢弃 $count 个接收块：${args['reason']}');
        return {'bytes': bytes, 'packets': count};
      case 'drain':
        await _wait(Future.wait(_writes.toList()), deadline);
        return {'completion_layer': 'host_queue'};
      case 'output_create':
        final dir = context.outputDirectory;
        if (dir == null) {
          throw const LuaHostError('CapabilityDenied', '本流程没有文件输出目录');
        }
        if (_outputSink != null || _outputFinished) {
          throw const LuaHostError('ProtocolViolation', '单次流程仅允许创建一个输出文件');
        }
        final rawName = (args['name'] as String? ?? '').trim();
        final baseName = p.basename(rawName.replaceAll('\\', '/'));
        final sanitized = baseName.replaceAll(
          RegExp(r'[<>:"/\\|?*\x00-\x1F]'),
          '_',
        );
        final fileName =
            (sanitized.isEmpty || sanitized == '.' || sanitized == '..')
            ? 'received.bin'
            : sanitized;
        await dir.create(recursive: true);
        var candidate = File(p.join(dir.path, fileName));
        if (await candidate.exists()) {
          final ext = p.extension(fileName);
          final stem = p.basenameWithoutExtension(fileName);
          var index = 1;
          while (await candidate.exists()) {
            candidate = File(p.join(dir.path, '${stem}_$index$ext'));
            index++;
          }
        }
        final temp = File('${candidate.path}.part');
        _outputTargetFile = candidate;
        _outputTempFile = temp;
        _outputWrittenBytes = 0;
        _unflushedOutputBytes = 0;
        _outputSink = temp.openWrite();
        return {
          'file_name': p.basename(candidate.path),
          'path': candidate.path,
        };
      case 'output_finish':
        final sink = _outputSink;
        final temp = _outputTempFile;
        final target = _outputTargetFile;
        if (sink == null || temp == null || target == null) {
          throw const LuaHostError('ProtocolViolation', '没有正在写入的输出文件');
        }
        _outputSink = null;
        _unflushedOutputBytes = 0;
        await sink.flush();
        await sink.close();
        await temp.rename(target.path);
        _outputTempFile = null;
        _outputFinished = true;
        return {
          'file_name': p.basename(target.path),
          'path': target.path,
          'bytes_written': _outputWrittenBytes,
        };
      case 'progress':
        final done = args['completed'], total = args['total'];
        if (done == null && total != null) {
          throw const LuaHostError('InvalidArgument', '进度缺少完成量');
        }
        if (done != null) {
          if (total != null) {
            final n = _int(total, '总量', 0, 9007199254740991);
            if (n > 0) {
              final d = _int(done, '完成量', 0, n);
              _events.add(
                ProtocolRunEvent.progress(
                  (d * 100 / n).round().clamp(0, 100),
                  transferredBytes: d,
                ),
              );
            } else {
              final d = _int(done, '完成量', 0, 9007199254740991);
              _events.add(ProtocolRunEvent.transferred(d));
            }
          } else {
            final d = _int(done, '完成量', 0, 9007199254740991);
            _events.add(ProtocolRunEvent.transferred(d));
          }
        }
        progress = _frozenMap(args);
        if (args['message'] != null) {
          _log('${args['stage'] ?? ''}：${args['message']}');
        }
        return null;
      case 'log':
        final nowMs = _clock.elapsedMilliseconds;
        if (nowMs - _logWindowStartMs >= 1000) {
          _logWindowStartMs = nowMs;
          _logWindowCount = 0;
        }
        _logWindowCount++;
        if (_logWindowCount > _maxLogsPerSecond) {
          throw const LuaHostError('ResourceLimit', '日志速率过高，请减少逐字节日志并合并输出');
        }
        final text =
            '${args['level'] ?? 'info'} ${args['message'] ?? ''}'
            '${args['fields'] == null ? '' : ' ${jsonEncode(args['fields'])}'}';
        _log(text);
        return null;
      case 'source_describe':
        return {
          'source_id': context.source.id,
          'kind': context.source.transport,
          'runtime_schema': context.runtimeSchema,
          'config_access': 'read',
          'persistent_writes': false,
        };
      case 'source_get':
        final values = await _wait(
          context.readRuntime?.call().then(_frozenMap) ??
              Future.value(<String, dynamic>{}),
          deadline,
        );
        return {
          'session_id': sessionId,
          'observed_at': _clock.elapsedMilliseconds,
          'values': values,
          'provenance': {
            'serial.rts': 'configured',
            'serial.dtr': 'configured',
          },
          'unavailable': [
            for (final key in ['cts', 'dsr', 'ri', 'cd', 'rts', 'dtr'])
              if (!((values['serial'] as Map?)?.containsKey(key) ?? false))
                'serial.$key',
          ],
        };
      case 'source_set':
        return _setRuntime(
          Map<String, dynamic>.from(args['patch'] as Map),
          deadline,
        );
      case 'fail':
        // 失败不可被脚本 pcall 吞掉；先锁存宿主终态并撤销发送权。
        _finish(
          ProtocolRunTerminal.failed,
          error: '${args['code']}：${args['message']}',
        );
        return null;
      default:
        throw LuaHostError('CapabilityDenied', '不支持的宿主操作：$op');
    }
  }

  Future<Map<String, dynamic>> _setRuntime(
    Map<String, dynamic> patch,
    int deadline,
  ) async {
    if (context.writeRuntime == null || context.readRuntime == null) {
      throw const LuaHostError('UnsupportedSetting', '当前数据源不支持运行时设置');
    }
    if (patch.keys.any((key) => key != 'serial') || patch['serial'] is! Map) {
      throw const LuaHostError('ConfigReadOnly', '只能修改运行时控制，接口参数只读');
    }
    final fields = Map<String, dynamic>.from(patch['serial'] as Map);
    for (final entry in fields.entries) {
      if (!['rts', 'dtr'].contains(entry.key)) {
        throw const LuaHostError('SettingReadOnly', '输入信号不可写');
      }
      if (entry.value is! bool) {
        throw const LuaHostError('InvalidArgument', '控制线必须为布尔值');
      }
      final schema = context.runtimeSchema['serial.${entry.key}'] as Map?;
      if (schema == null || schema['supported'] != true) {
        throw const LuaHostError('UnsupportedSetting', '当前设备不支持该控制线');
      }
      if (schema['access'] != 'read_write') {
        throw const LuaHostError('SettingManagedByDriver', '控制线由流控管理');
      }
    }
    if (_baseline == null) {
      final values = await _wait(
        context.readRuntime!.call().then(_frozenMap),
        deadline,
      );
      _ensureActive();
      final serial = values['serial'] as Map? ?? const {};
      _baseline = {
        'serial': {
          for (final key in ['rts', 'dtr'])
            if (serial[key] is bool &&
                (context.runtimeSchema['serial.$key'] as Map?)?['access'] ==
                    'read_write')
              key: serial[key],
        },
      };
    }
    if (fields.keys.any(
      (key) => !(_baseline!['serial'] as Map).containsKey(key),
    )) {
      throw const LuaHostError('UnsupportedSetting', '无法读取控制线基线，不能保证运行后恢复');
    }
    _ensureActive();
    final operation = context.writeRuntime!(_frozenMap(patch)).then(_frozenMap);
    final tracked = operation.then<void>((_) {});
    _writes.add(tracked);
    unawaited(
      tracked.then(
        (_) => _writes.remove(tracked),
        onError: (Object _) => _writes.remove(tracked),
      ),
    );
    final receipt = await _wait(operation, deadline, write: true);
    return {
      ...receipt,
      'session_id': sessionId,
      'observed_at': _clock.elapsedMilliseconds,
    };
  }

  @override
  Future<void> cancel() async {
    _cancelled = true;
    _finish(ProtocolRunTerminal.cancelled);
    await released;
  }

  void _finish(ProtocolRunTerminal terminal, {String? error}) {
    if (_revoked) return;
    _revoked = true;
    _watchdog?.cancel();
    _interruptions.add(null);
    _events.add(ProtocolRunEvent.finished(terminal, error: error));
    unawaited(_release());
  }

  Future<void> _release() async {
    Object? failure;
    StackTrace? failureStack;
    Future<void> clean(FutureOr<void> Function() action) async {
      try {
        await action();
      } catch (error, stack) {
        failure ??= error;
        failureStack ??= stack;
      }
    }

    await clean(() async {
      LuaWorkerProcess? worker = _worker;
      if (worker == null && _spawning != null) {
        try {
          worker = await _spawning;
        } catch (_) {
          // Process.start失败没有创建进程；继续清理订阅与host操作。
        }
      }
      if (worker != null) {
        await worker.terminate();
      }
      if (_hasProcessPermit) LuaRuntime._processes--;
    });
    await clean(_subscription.cancel);
    _incoming.clear();
    _queuedBytes = 0;
    // 写结果期限不是资源结束证明，真实清理完成前不释放owner。
    await clean(
      () =>
          Future.wait(_writes.toList().map((f) => f.catchError((Object _) {}))),
    );
    if (_baseline != null &&
        context.isClosed?.call() != true &&
        (_baseline!['serial'] as Map).isNotEmpty) {
      await clean(() => context.writeRuntime!(_frozenMap(_baseline!)));
    }
    await clean(() async {
      await _outputSink?.close();
      _outputSink = null;
      final temp = _outputTempFile;
      _outputTempFile = null;
      if (temp != null && await temp.exists()) {
        await temp.delete();
      }
    });
    await clean(_interruptions.close);
    await clean(_events.close);
    if (failure == null) {
      _released.complete();
    } else {
      // 每项清理至多尝试一次；异常必须通知owner，保留任务独占；未退出的进程继续占预算。
      _released.completeError(failure!, failureStack);
    }
  }
}

int _int(Object? value, String name, int minimum, int maximum) {
  if (value is! int || value < minimum || value > maximum) {
    throw LuaHostError('RangeError', '$name 超出范围');
  }
  return value;
}

/// 先跨JSON边界复制，再递归冻结；嵌套对象不借用调用方或其他目标状态。
Map<String, dynamic> _frozenMap(Map<String, dynamic> value) =>
    _freezeJson(jsonDecode(jsonEncode(value))) as Map<String, dynamic>;
Object? _freezeJson(Object? value) {
  if (value is Map) {
    return Map<String, dynamic>.unmodifiable(
      value.map((key, item) => MapEntry(key as String, _freezeJson(item))),
    );
  }
  if (value is List) return List<Object?>.unmodifiable(value.map(_freezeJson));
  return value;
}

Uint8List? _inputFileSnapshot(Uint8List? bytes, {bool owned = false}) {
  if (bytes == null) return null;
  if (bytes.length > LuaRuntime.limits['max_file_bytes']!) {
    throw const LuaHostError('ResourceLimit', '单次文件超过 16 MiB 上限');
  }
  return (owned ? bytes : Uint8List.fromList(bytes)).asUnmodifiableView();
}
