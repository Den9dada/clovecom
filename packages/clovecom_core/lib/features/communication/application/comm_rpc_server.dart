import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../shared/binary/hex_text_parser.dart';
import '../../../shared/platform/app_data_directory.dart';
import '../../../shared/platform/configuration_file.dart';
import '../../../shared/transport/recording.dart';
import '../../lua/lua.dart'
    show rawBinaryProtocolName, rawBinaryReceiveProtocolName;
import '../../protocol_editor/protocol_editor.dart';
import '../domain/interface_params.dart';
import 'comm_rpc_protocol.dart';
import 'communication_runtime.dart';
import 'serial/native_serial_loop.dart';

class _ManagedConnection {
  _ManagedConnection({
    required this.alias,
    required this.connectionId,
    required this.target,
    required this.definition,
    required this.connectedAt,
    required this.createdByCli,
  });

  final String alias;
  final String connectionId;
  final String target;
  final ConnectionDefinition definition;
  final DateTime connectedAt;
  final bool createdByCli;
  int txBytes = 0;
  int rxBytes = 0;
  bool _closed = false;
  final Set<void Function()> _onCloseCallbacks = {};

  bool get isClosed => _closed;

  void addCloseListener(void Function() listener) {
    if (_closed) {
      listener();
    } else {
      _onCloseCallbacks.add(listener);
    }
  }

  void removeCloseListener(void Function() listener) {
    _onCloseCallbacks.remove(listener);
  }

  void markClosed() {
    if (_closed) return;
    _closed = true;
    for (final cb in _onCloseCallbacks.toList()) {
      cb();
    }
    _onCloseCallbacks.clear();
  }
}

/// 本地 Loopback 通信 RPC 服务端（Bearer Token 鉴权），统一服务两种宿主模式：
/// - [CommRpcHostMode.daemon]：独立无头后台守护进程，独占创建并释放 [CommunicationRuntime]，
///   所有活跃连接全部断开后按 [idleGrace] 自动优雅退出；
/// - [CommRpcHostMode.gui]：挂载在运行中 CloveCOM GUI 的 [CommunicationRuntime] 上，
///   自动投影 GUI 中已打开的通信连接，允许 CLI 通过 `--attach` 复用独占串口并实时同步
///   收发数据、周期发送与协议文件传输状态。
class CommRpcServer {
  CommRpcServer({
    required this.dataDir,
    this.mode = CommRpcHostMode.daemon,
    CommunicationRuntime? runtime,
    ProtocolLibrary? protocolLibrary,
    this.idleGrace = const Duration(seconds: 2),
  }) : _externalRuntime = runtime,
       _externalProtocolLibrary = protocolLibrary;

  /// 构造挂载到运行中 GUI 的 RPC 宿主实例（不拥有传入的 [runtime] 与 [protocolLibrary]）。
  factory CommRpcServer.forGui({
    required Directory dataDir,
    required CommunicationRuntime runtime,
    required ProtocolLibrary protocolLibrary,
  }) => CommRpcServer(
    dataDir: dataDir,
    mode: CommRpcHostMode.gui,
    runtime: runtime,
    protocolLibrary: protocolLibrary,
    idleGrace: null,
  );

  final Directory dataDir;
  final CommRpcHostMode mode;
  final CommunicationRuntime? _externalRuntime;
  final ProtocolLibrary? _externalProtocolLibrary;
  final Duration? idleGrace;

  late final CommunicationRuntime _runtime;
  bool get _ownsRuntime => _externalRuntime == null;
  bool get _isGuiMode => mode == CommRpcHostMode.gui;

  HttpServer? _server;
  late final String _token;
  final Map<String, _ManagedConnection> _byAlias = {};
  final Map<String, _ManagedConnection> _byConnId = {};
  final Map<String, String> _activeBySession = {};
  final Map<String, String> _preferredAliasByConnId = {};
  final Map<String, String> _preferredTargetByConnId = {};
  final Set<String> _cliCreatedConnIds = {};
  final Set<void Function()> _watchClosers = {};
  final Completer<void> _done = Completer<void>();
  ProtocolLibrary? _ownedProtocolLibrary;
  StreamSubscription<RawPacket>? _packetSub;
  Timer? _idleTimer;
  int _activeWatchers = 0;
  bool _started = false;
  bool _closing = false;

  int get port => _server!.port;
  String get token => _token;
  Future<void> get done => _done.future;

  String get stateFileName =>
      _isGuiMode ? guiRpcStateFileName : daemonStateFileName;

  File get _stateFile => File(p.join(dataDir.path, stateFileName));

  Future<void> start() async {
    if (_started) return;
    _started = true;
    _token = _generateToken();
    _runtime = _externalRuntime ?? CommunicationRuntime();
    if (_isGuiMode) {
      _runtime.workspaceChanges.addListener(_syncGuiConnections);
      _syncGuiConnections();
    }
    _packetSub = _runtime.packets.listen((packet) {
      var managed = _byConnId[packet.connectionId];
      if (managed == null && _isGuiMode) {
        _syncGuiConnections();
        managed = _byConnId[packet.connectionId];
      }
      if (managed == null) return;
      managed.rxBytes += packet.bytes.length;
    });

    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    await replaceConfigurationFile(
      _stateFile,
      jsonEncode({
        'pid': pid,
        'port': _server!.port,
        'token': _token,
        'mode': mode.name,
        'startedAt': DateTime.now().toIso8601String(),
      }),
    );

    _server!.listen(
      _handleRequest,
      onDone: () {
        if (!_done.isCompleted) _done.complete();
      },
    );
    _scheduleIdleCheck();
  }

  Future<void> shutdown() async {
    if (_closing) return;
    _closing = true;
    _idleTimer?.cancel();
    for (final closeWatch in _watchClosers.toList()) {
      closeWatch();
    }
    if (_isGuiMode) {
      if (_started) {
        _runtime.workspaceChanges.removeListener(_syncGuiConnections);
      }
      for (final conn in _byAlias.values.toList()) {
        conn.markClosed();
      }
      _byAlias.clear();
      _byConnId.clear();
    } else {
      for (final conn in _byAlias.values.toList()) {
        await _closeManaged(conn);
      }
    }
    await _packetSub?.cancel();
    _ownedProtocolLibrary?.dispose();
    _ownedProtocolLibrary = null;
    if (_started && _ownsRuntime) {
      await _runtime.dispose();
    }
    await _server?.close(force: true);
    try {
      if (await _stateFile.exists()) {
        final raw = jsonDecode(await _stateFile.readAsString());
        if (raw is Map && raw['pid'] == pid && raw['token'] == _token) {
          await _stateFile.delete();
        }
      }
    } catch (_) {
      // 忽略清理竞争
    }
    if (!_done.isCompleted) _done.complete();
  }

  void _scheduleIdleCheck() {
    _idleTimer?.cancel();
    final grace = idleGrace;
    if (_closing || _isGuiMode || grace == null) return;
    if (_byAlias.isEmpty && _activeWatchers == 0) {
      _idleTimer = Timer(grace, () {
        if (_byAlias.isEmpty && _activeWatchers == 0 && !_closing) {
          unawaited(shutdown());
        }
      });
    }
  }

  /// 在 GUI 模式下同步 [CommunicationRuntime] 中的活跃连接（含 GUI 直接打开/关闭的连接）。
  void _syncGuiConnections() {
    if (!_isGuiMode || _closing) return;
    final activeIds = <String>{};
    for (final snap in _runtime.snapshot.connections) {
      final isActive =
          snap.connected || snap.phase == ConnectionPhase.listening;
      if (!isActive) continue;
      activeIds.add(snap.id);
      if (_byConnId.containsKey(snap.id)) continue;
      final preferredAlias = _preferredAliasByConnId[snap.id] ?? snap.name;
      final alias = _allocateAlias(preferredAlias);
      final target =
          _preferredTargetByConnId[snap.id] ??
          _defaultTargetFor(snap.definition);
      final managed = _ManagedConnection(
        alias: alias,
        connectionId: snap.id,
        target: target,
        definition: snap.definition,
        connectedAt: DateTime.now(),
        createdByCli: _cliCreatedConnIds.contains(snap.id),
      );
      _byAlias[alias] = managed;
      _byConnId[snap.id] = managed;
    }

    for (final managed in _byConnId.values.toList()) {
      if (activeIds.contains(managed.connectionId)) continue;
      _byAlias.remove(managed.alias);
      _byConnId.remove(managed.connectionId);
      managed.markClosed();
      _reassignSessionsAfterClose(managed.alias);
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    if (_byAlias.isEmpty && _activeWatchers == 0) {
      // 收到任意客户端请求（含 /ping 探活）时刷新空闲计时，避免高负载下探活成功但下一条 /connect 抵达前提前退出。
      _scheduleIdleCheck();
    }
    try {
      final auth = request.headers.value(HttpHeaders.authorizationHeader);
      if (auth != 'Bearer $_token') {
        await _sendJson(request.response, HttpStatus.unauthorized, {
          'ok': false,
          'error': 'unauthorized',
        });
        return;
      }

      if (_isGuiMode) {
        _syncGuiConnections();
      }

      final path = request.uri.path;
      if (request.method == 'GET' && path == '/health') {
        await _sendJson(request.response, HttpStatus.ok, {
          'ok': true,
          'pid': pid,
          'mode': mode.name,
          'connections': _byAlias.length,
        });
        return;
      }
      if (request.method == 'GET' && path == '/status') {
        final session = request.uri.queryParameters['session'] ?? 'default';
        await _sendJson(
          request.response,
          HttpStatus.ok,
          _buildStatusPayload(session),
        );
        return;
      }
      if (request.method == 'GET' && path == '/watch') {
        await _handleWatch(request);
        return;
      }
      if (request.method == 'POST') {
        final bodyText = await utf8.decoder.bind(request).join();
        final body = bodyText.trim().isEmpty
            ? <String, dynamic>{}
            : Map<String, dynamic>.from(jsonDecode(bodyText) as Map);
        switch (path) {
          case '/connect':
            await _handleConnect(request.response, body);
            return;
          case '/disconnect':
            await _handleDisconnect(request.response, body);
            return;
          case '/use':
            await _handleUse(request.response, body);
            return;
          case '/send':
            await _handleSend(request.response, body);
            return;
          case '/transfer':
            await _handleTransfer(request.response, body);
            return;
          case '/shutdown':
            if (_isGuiMode) {
              await _sendJson(request.response, HttpStatus.forbidden, {
                'ok': false,
                'code': 'not_allowed',
                'error': 'GUI 附着模式下不支持通过 CLI 远程关闭桌面应用',
              });
              return;
            }
            await _sendJson(request.response, HttpStatus.ok, {'ok': true});
            unawaited(shutdown());
            return;
        }
      }

      await _sendJson(request.response, HttpStatus.notFound, {
        'ok': false,
        'error': 'not_found',
      });
    } catch (error) {
      try {
        await _sendJson(request.response, HttpStatus.internalServerError, {
          'ok': false,
          'error': '$error',
        });
      } catch (_) {}
    }
  }

  Future<void> _handleConnect(
    HttpResponse response,
    Map<String, dynamic> body,
  ) async {
    _idleTimer?.cancel();
    final session = (body['session'] as String?) ?? 'default';
    final target = (body['target'] as String?) ?? '';
    final requestedAlias = (body['alias'] as String?)?.trim();
    final defMap = Map<String, dynamic>.from(body['definition'] as Map);
    final definition = decodeDefinitionFromDaemon(defMap);

    // 若同一串口已在当前宿主中打开，直接提示已连接别名避免冲突。
    if (definition.serial case final serial?) {
      final portUpper = serial.serialPort.toUpperCase();
      for (final existing in _byAlias.values) {
        if (existing.definition.serial?.serialPort.toUpperCase() == portUpper) {
          await _sendJson(response, HttpStatus.conflict, {
            'ok': false,
            'code': 'already_connected',
            'error': _isGuiMode
                ? '串口 $portUpper 已在 CloveCOM GUI 中打开（名称：${existing.alias}），可直接对其执行 --attach comm send / watch / send-file'
                : '串口 $portUpper 已在当前 CLI 守护进程中连接（别名：${existing.alias}）',
          });
          return;
        }
      }
    }

    final existingSnap = _runtime.connectionFor(definition.id);
    if (existingSnap != null &&
        (existingSnap.connected ||
            existingSnap.phase == ConnectionPhase.listening)) {
      final existing = _byConnId[definition.id];
      await _sendJson(response, HttpStatus.conflict, {
        'ok': false,
        'code': 'already_connected',
        'error': '连接 "${existing?.alias ?? existingSnap.name}" 已经处于打开状态',
      });
      return;
    }

    final alias = _allocateAlias(
      (requestedAlias != null && requestedAlias.isNotEmpty)
          ? requestedAlias
          : (existingSnap?.name ?? target),
    );
    if (_byAlias.containsKey(alias)) {
      await _sendJson(response, HttpStatus.conflict, {
        'ok': false,
        'code': 'alias_exists',
        'error': '连接别名 "$alias" 已存在，请使用 --as 指定其他别名',
      });
      return;
    }

    final createdByCli = existingSnap == null;
    if (createdByCli) {
      _runtime.addConnection(definition, persist: false);
      _cliCreatedConnIds.add(definition.id);
    }
    _preferredAliasByConnId[definition.id] = alias;
    _preferredTargetByConnId[definition.id] = target.isNotEmpty
        ? target
        : _defaultTargetFor(definition);

    // GUI 模式下先打开并激活通信会话标签，确保连接成功瞬间到达的首批 RX 字节也能被视图记录。
    if (_isGuiMode) {
      _runtime.ensureSessionOpen(definition.id);
    }

    try {
      await _runtime.openConnection(definition.id);
      final snap = _runtime.connection(definition.id);
      if (!snap.connected && snap.phase != ConnectionPhase.listening) {
        final detail = snap.detail ?? '连接建立失败';
        await _runtime.closeConnection(definition.id);
        if (createdByCli) {
          _runtime.removeConnection(definition.id, persist: false);
          _cliCreatedConnIds.remove(definition.id);
        }
        _preferredAliasByConnId.remove(definition.id);
        _preferredTargetByConnId.remove(definition.id);
        await _sendJson(response, HttpStatus.badGateway, {
          'ok': false,
          'code': 'comm_open_failed',
          'error': detail,
        });
        _scheduleIdleCheck();
        return;
      }

      if (_isGuiMode) {
        _syncGuiConnections();
      }
      final managed =
          _byConnId[definition.id] ??
          _ManagedConnection(
            alias: alias,
            connectionId: definition.id,
            target: _preferredTargetByConnId[definition.id]!,
            definition: snap.definition,
            connectedAt: DateTime.now(),
            createdByCli: createdByCli,
          );
      _byAlias[managed.alias] = managed;
      _byConnId[definition.id] = managed;
      _activeBySession[session] = managed.alias;

      await _sendJson(response, HttpStatus.ok, {
        'ok': true,
        'mode': mode.name,
        'session': session,
        'activeAlias': managed.alias,
        'connection': _summarize(managed).toJson(),
      });
    } catch (error) {
      try {
        await _runtime.closeConnection(definition.id);
        if (createdByCli) {
          _runtime.removeConnection(definition.id, persist: false);
          _cliCreatedConnIds.remove(definition.id);
        }
      } catch (_) {}
      _preferredAliasByConnId.remove(definition.id);
      _preferredTargetByConnId.remove(definition.id);
      await _sendJson(response, HttpStatus.badGateway, {
        'ok': false,
        'code': 'comm_open_failed',
        'error': '$error',
      });
      _scheduleIdleCheck();
    }
  }

  Future<void> _handleDisconnect(
    HttpResponse response,
    Map<String, dynamic> body,
  ) async {
    final session = (body['session'] as String?) ?? 'default';
    final all = body['all'] == true;
    final rawTargets = <String>[
      if (body['targets'] is List)
        for (final item in body['targets'] as List)
          if ('$item'.trim().isNotEmpty) '$item'.trim(),
      if (body['target'] is String && (body['target'] as String).trim().isNotEmpty)
        (body['target'] as String).trim(),
    ];

    final closed = <String>[];
    final notFound = <String>[];
    if (all) {
      for (final conn in _byAlias.values.toList()) {
        await _closeManaged(conn);
        closed.add(conn.alias);
      }
      _activeBySession.clear();
    } else if (rawTargets.isEmpty) {
      final managed = _resolveManaged(session, null);
      if (managed == null) {
        await _sendJson(response, HttpStatus.notFound, {
          'ok': false,
          'code': 'no_active_connection',
          'error': '当前终端会话没有活跃连接',
        });
        return;
      }
      await _closeManaged(managed);
      closed.add(managed.alias);
      _reassignSessionsAfterClose(managed.alias);
    } else {
      final seenAliases = <String>{};
      for (final target in rawTargets) {
        final managed = _findByAliasOrTarget(target);
        if (managed == null) {
          notFound.add(target);
          continue;
        }
        if (!seenAliases.add(managed.alias)) continue;
        await _closeManaged(managed);
        closed.add(managed.alias);
        _reassignSessionsAfterClose(managed.alias);
      }
      if (closed.isEmpty && notFound.isNotEmpty) {
        await _sendJson(response, HttpStatus.notFound, {
          'ok': false,
          'code': 'no_active_connection',
          'error': '未找到活跃连接：${notFound.join(', ')}',
          'notFound': notFound,
        });
        return;
      }
    }

    final nextActive = _activeAliasFor(session);
    await _sendJson(response, HttpStatus.ok, {
      'ok': notFound.isEmpty,
      'mode': mode.name,
      'disconnected': closed,
      if (notFound.isNotEmpty) 'notFound': notFound,
      'activeAlias': nextActive,
      'remainingCount': _byAlias.length,
    });
    _scheduleIdleCheck();
  }

  Future<void> _handleUse(
    HttpResponse response,
    Map<String, dynamic> body,
  ) async {
    final session = (body['session'] as String?) ?? 'default';
    final target = (body['target'] as String?)?.trim() ?? '';
    final managed = _findByAliasOrTarget(target);
    if (managed == null) {
      await _sendJson(response, HttpStatus.notFound, {
        'ok': false,
        'code': 'connection_not_found',
        'error': '未找到活跃连接：$target',
      });
      return;
    }
    _activeBySession[session] = managed.alias;
    await _sendJson(response, HttpStatus.ok, {
      'ok': true,
      'mode': mode.name,
      'session': session,
      'activeAlias': managed.alias,
      'connection': _summarize(managed).toJson(),
    });
  }

  Future<void> _handleSend(
    HttpResponse response,
    Map<String, dynamic> body,
  ) async {
    final session = (body['session'] as String?) ?? 'default';
    final target = (body['target'] as String?)?.trim();
    final managed = _resolveManaged(session, target);
    if (managed == null) {
      await _sendJson(response, HttpStatus.notFound, {
        'ok': false,
        'code': 'no_active_connection',
        'error': target == null || target.isEmpty
            ? (_isGuiMode
                  ? 'GUI 中当前没有已打开的通信连接，请先在 GUI 打开连接或执行 clovecom --attach comm connect <target>'
                  : '当前终端会话没有已连接的通信接口，请先执行 clovecom comm connect <target>')
            : '未找到活跃连接：$target',
      });
      return;
    }

    final payload = base64Decode(body['bytesBase64'] as String);
    final periodMs = (body['periodMs'] as num?)?.toInt();
    final count = (body['count'] as num?)?.toInt();
    final durationMs = (body['durationMs'] as num?)?.toInt();
    final waitMs = (body['waitMs'] as num?)?.toInt() ?? 0;
    final expectBase64 = body['expectBase64'] as String?;
    final expectBytes = expectBase64 == null ? null : base64Decode(expectBase64);

    if (periodMs != null && periodMs > 0) {
      var sentRounds = 0;
      final done = Completer<void>();
      final unsub = _runtime.observeTimedSessionWrites(managed.connectionId, (
        bytes,
        epoch,
        timestamp,
      ) {
        sentRounds++;
        managed.txBytes += bytes.length;
        if (count != null && sentRounds >= count && !done.isCompleted) {
          done.complete();
        }
      });

      _runtime.startLoop(
        managed.connectionId,
        payload,
        interval: Duration(milliseconds: periodMs),
        immediate: true,
      );
      Timer? timer;
      final effectiveDuration = durationMs ?? (count == null ? 1000 : null);
      if (effectiveDuration != null) {
        timer = Timer(Duration(milliseconds: effectiveDuration), () {
          if (!done.isCompleted) done.complete();
        });
      }
      try {
        await done.future;
      } finally {
        timer?.cancel();
        unsub();
        _runtime.stopLoop(managed.connectionId, reason: '周期发送完成');
      }

      final nativeAccel =
          managed.definition.serial != null &&
          NativeSerialLoop.available &&
          NativeSerialLoop.supportsPeriod(periodMs * 1000);
      await _sendJson(response, HttpStatus.ok, {
        'ok': true,
        'mode': mode.name,
        'alias': managed.alias,
        'target': managed.target,
        'periodMs': periodMs,
        'sentRounds': sentRounds,
        'payloadBytes': payload.length,
        'nativeSerialLoop': nativeAccel,
      });
      return;
    }

    final received = BytesBuilder(copy: false);
    StreamSubscription<RawPacket>? sub;
    try {
      if (waitMs > 0 || expectBytes != null) {
        sub = _runtime.packetsFor(managed.connectionId).listen((packet) {
          received.add(packet.bytes);
        });
      }
      final result = await _runtime.writeTo(managed.connectionId, payload);
      if (!result.succeeded && payload.isNotEmpty) {
        await _sendJson(response, HttpStatus.badGateway, {
          'ok': false,
          'code': 'send_failed',
          'error': result.reason ?? '发送失败',
        });
        return;
      }
      managed.txBytes += payload.length;
      if (waitMs > 0) {
        await Future<void>.delayed(Duration(milliseconds: waitMs));
      }
    } finally {
      await sub?.cancel();
    }

    final rxBytes = received.toBytes();
    final matched =
        expectBytes == null || _containsBytes(rxBytes, expectBytes);
    await _sendJson(response, HttpStatus.ok, {
      'ok': matched,
      'mode': mode.name,
      'alias': managed.alias,
      'target': managed.target,
      'sentBytes': payload.length,
      'sentHex': formatHexBytes(payload),
      if (waitMs > 0 || expectBytes != null) 'receivedBytes': rxBytes.length,
      if (waitMs > 0 || expectBytes != null)
        'receivedHex': formatHexBytes(rxBytes),
      if (expectBytes != null) 'expectMatched': matched,
    });
  }

  Future<ProtocolLibrary> _ensureProtocolLibrary() async {
    final layout = ClovecomDataLayout(dataDir);
    if (_externalProtocolLibrary case final external?) {
      if (!external.initialized) {
        await external.initialize(
          file: layout.protocolsLibraryFile,
          scriptsDirectory: layout.scriptsDirectory,
        );
      }
      return external;
    }
    if (_ownedProtocolLibrary != null) return _ownedProtocolLibrary!;
    final lib = ProtocolLibrary();
    await lib.initialize(
      file: layout.protocolsLibraryFile,
      scriptsDirectory: layout.scriptsDirectory,
    );
    _ownedProtocolLibrary = lib;
    return lib;
  }

  Future<void> _handleTransfer(
    HttpResponse response,
    Map<String, dynamic> body,
  ) async {
    final session = (body['session'] as String?) ?? 'default';
    final target = (body['target'] as String?)?.trim();
    final direction = (body['direction'] as String?) ?? 'send';
    final isSend = direction == 'send';
    final protocolSpec =
        (body['protocol'] as String?) ??
        (isSend ? rawBinaryProtocolName : rawBinaryReceiveProtocolName);
    final inputPath = (body['inputFile'] as String?)?.trim();
    final outputDirPath = (body['outputDir'] as String?)?.trim();
    final timeoutMs = (body['timeoutMs'] as num?)?.toInt();

    final managed = _resolveManaged(session, target);
    if (managed == null) {
      await _sendJson(response, HttpStatus.notFound, {
        'ok': false,
        'code': 'not_connected',
        'error': target == null || target.isEmpty
            ? (_isGuiMode
                  ? 'GUI 中当前没有已打开的通信连接，请先在 GUI 打开连接或执行 clovecom --attach comm connect <target>'
                  : '当前终端会话没有已连接的通信接口，请先执行 clovecom comm connect <target>')
            : '未连接目标 "$target"，请先执行 clovecom ${_isGuiMode ? '--attach ' : ''}comm connect $target',
      });
      return;
    }

    if (_runtime.protocolTasks.isBusyOn(managed.connectionId)) {
      await _sendJson(response, HttpStatus.conflict, {
        'ok': false,
        'code': 'transfer_busy',
        'error': '连接 [${managed.alias}] 当前已有正在进行的文件传输任务，请等待完成或取消',
      });
      return;
    }

    Uint8List? inputBytes;
    String inputName = 'data.bin';
    Directory? outputDir;
    late final ProtocolLibrary library;
    late final ({String? savedId, InteractionProtocol protocol}) resolved;
    try {
      if (isSend) {
        if (inputPath == null || inputPath.isEmpty) {
          throw ArgumentError('缺少待发送文件路径');
        }
        final file = File(inputPath);
        if (!await file.exists()) {
          throw FileSystemException('发送文件不存在', inputPath);
        }
        inputBytes = await file.readAsBytes();
        inputName = p.basename(file.path);
      } else {
        outputDir = Directory(
          (outputDirPath == null || outputDirPath.isEmpty)
              ? Directory.current.path
              : outputDirPath,
        );
        await outputDir.create(recursive: true);
      }
      library = await _ensureProtocolLibrary();
      resolved = await library.resolveInteractionSpec(
        protocolSpec,
        scriptsDirectory: ClovecomDataLayout(dataDir).scriptsDirectory,
      );
    } catch (error) {
      await _sendJson(response, HttpStatus.badRequest, {
        'ok': false,
        'code': 'invalid_transfer_request',
        'error': '$error',
      });
      return;
    }

    _activeWatchers++;
    _idleTimer?.cancel();
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType(
      'application',
      'x-ndjson',
      charset: 'utf-8',
    );
    response.bufferOutput = false;

    void cancelOnClose() => unawaited(
      _runtime.protocolTasks.cancel(managed.connectionId, reason: '客户端已断开'),
    );
    _watchClosers.add(cancelOnClose);
    unawaited(
      response.done.then(
        (_) => cancelOnClose(),
        onError: (_) => cancelOnClose(),
      ),
    );

    int? lastTransferred;
    final sw = Stopwatch()..start();
    final kind = isSend
        ? ProtocolTaskKind.fileSend
        : ProtocolTaskKind.fileReceive;
    final timeout = timeoutMs != null && timeoutMs > 0
        ? Duration(milliseconds: timeoutMs)
        : null;
    void onEvent(ProtocolRunEvent event) {
      if (event.log != null) {
        response.writeln(jsonEncode({'event': 'log', 'message': event.log}));
      }
      if (event.progress != null || event.transferredBytes != null) {
        if (event.transferredBytes != null) {
          lastTransferred = event.transferredBytes;
        }
        response.writeln(
          jsonEncode({
            'event': 'progress',
            'progress': ?event.progress,
            'transferredBytes': ?event.transferredBytes,
          }),
        );
      }
    }

    try {
      final snap = resolved.savedId != null
          ? await _runtime.protocolTasks.run(
              connectionId: managed.connectionId,
              kind: kind,
              library: library,
              protocolId: resolved.savedId!,
              loadInput: inputBytes != null ? () async => inputBytes! : null,
              inputName: inputName,
              outputDirectory: outputDir,
              timeout: timeout,
              onEvent: onEvent,
              onBytesSent: (n) => managed.txBytes += n,
            )
          : await _runtime.protocolTasks.runAdhoc(
              connectionId: managed.connectionId,
              kind: kind,
              runtime: library.runtime,
              protocol: resolved.protocol,
              loadInput: inputBytes != null ? () async => inputBytes! : null,
              inputName: inputName,
              outputDirectory: outputDir,
              timeout: timeout,
              onEvent: onEvent,
              onBytesSent: (n) => managed.txBytes += n,
            );

      final ok =
          snap != null &&
          !snap.timedOut &&
          snap.phase == ProtocolTaskPhase.succeeded;
      final terminalName = snap == null
          ? 'failed'
          : snap.timedOut
          ? 'timeout'
          : switch (snap.phase) {
              ProtocolTaskPhase.succeeded => 'done',
              ProtocolTaskPhase.cancelled => 'cancelled',
              _ => 'failed',
            };
      response.writeln(
        jsonEncode({
          'event': 'result',
          'ok': ok,
          'mode': mode.name,
          'alias': managed.alias,
          'target': managed.target,
          'protocol': resolved.protocol.name,
          'direction': direction,
          'terminal': terminalName,
          'elapsedMs': sw.elapsedMilliseconds,
          if (inputBytes != null) 'fileSize': inputBytes.length,
          'transferredBytes': ?(lastTransferred ?? snap?.transferredBytes),
          if (outputDir != null) 'outputDir': outputDir.path,
          if (snap?.timedOut == true)
            'error': '文件传输超时（${timeoutMs}ms）'
          else if (!ok && snap?.reason != null)
            'error': snap!.reason,
        }),
      );
    } catch (error) {
      try {
        response.writeln(
          jsonEncode({
            'event': 'result',
            'ok': false,
            'mode': mode.name,
            'alias': managed.alias,
            'target': managed.target,
            'protocol': resolved.protocol.name,
            'direction': direction,
            'terminal': 'failed',
            'error': '$error',
          }),
        );
      } catch (_) {}
    } finally {
      _watchClosers.remove(cancelOnClose);
      _activeWatchers--;
      try {
        await response.close();
      } catch (_) {}
      _scheduleIdleCheck();
    }
  }

  Future<void> _handleWatch(HttpRequest request) async {
    final session = request.uri.queryParameters['session'] ?? 'default';
    final watchAll = request.uri.queryParameters['all'] == '1';
    final rawTargets = <String>[
      for (final t in request.uri.queryParametersAll['target'] ?? const <String>[])
        if (t.trim().isNotEmpty) t.trim(),
    ];

    final targets = <_ManagedConnection>[];
    final notFound = <String>[];
    if (watchAll) {
      targets.addAll(_byAlias.values);
    } else if (rawTargets.isEmpty) {
      final managed = _resolveManaged(session, null);
      if (managed != null) targets.add(managed);
    } else {
      final seen = <String>{};
      for (final t in rawTargets) {
        final managed = _findByAliasOrTarget(t);
        if (managed == null) {
          notFound.add(t);
          continue;
        }
        if (seen.add(managed.alias)) targets.add(managed);
      }
    }
    if (notFound.isNotEmpty) {
      await _sendJson(request.response, HttpStatus.notFound, {
        'ok': false,
        'code': 'no_active_connection',
        'error': '未找到活跃连接：${notFound.join(', ')}',
      });
      return;
    }
    if (targets.isEmpty) {
      await _sendJson(request.response, HttpStatus.notFound, {
        'ok': false,
        'code': 'no_active_connection',
        'error': '当前没有可监听的活跃连接',
      });
      return;
    }

    _activeWatchers++;
    _idleTimer?.cancel();
    request.response.statusCode = HttpStatus.ok;
    request.response.headers.contentType = ContentType(
      'application',
      'x-ndjson',
      charset: 'utf-8',
    );
    request.response.bufferOutput = false;

    final subs = <StreamSubscription<RawPacket>>[];
    final closeListeners = <(_ManagedConnection, void Function())>[];
    final closed = Completer<void>();
    void closeWatch() {
      if (!closed.isCompleted) closed.complete();
    }
    _watchClosers.add(closeWatch);
    try {
      for (final conn in targets) {
        if (!watchAll) {
          void onConnClosed() {
            if (!closed.isCompleted) closed.complete();
          }
          conn.addCloseListener(onConnClosed);
          closeListeners.add((conn, onConnClosed));
        }
        subs.add(
          _runtime.packetsFor(conn.connectionId).listen(
            (packet) {
              if (closed.isCompleted) return;
              try {
                request.response.writeln(
                  jsonEncode({
                    'event': 'rx',
                    'alias': conn.alias,
                    'target': conn.target,
                    'bytes': packet.bytes.length,
                    'base64': base64Encode(packet.bytes),
                    'hex': formatHexBytes(packet.bytes),
                  }),
                );
              } catch (_) {
                if (!closed.isCompleted) closed.complete();
              }
            },
            onDone: () {
              if (!watchAll && !closed.isCompleted) closed.complete();
            },
          ),
        );
      }

      unawaited(
        request.response.done.then(
          (_) {
            if (!closed.isCompleted) closed.complete();
          },
          onError: (_) {
            if (!closed.isCompleted) closed.complete();
          },
        ),
      );
      await closed.future;
    } finally {
      _watchClosers.remove(closeWatch);
      for (final (conn, listener) in closeListeners) {
        conn.removeCloseListener(listener);
      }
      for (final sub in subs) {
        await sub.cancel();
      }
      _activeWatchers--;
      try {
        await request.response.close();
      } catch (_) {}
      _scheduleIdleCheck();
    }
  }

  Future<void> _closeManaged(_ManagedConnection managed) async {
    _byAlias.remove(managed.alias);
    _byConnId.remove(managed.connectionId);
    try {
      _runtime.stopLoop(managed.connectionId, reason: '连接断开');
    } catch (_) {}
    try {
      await _runtime.closeConnection(managed.connectionId);
    } catch (_) {}
    // 独立守护进程模式直接移除临时连接；GUI 模式保留会话标签与历史记录供查看。
    if (!_isGuiMode) {
      try {
        _runtime.removeConnection(managed.connectionId, persist: false);
      } catch (_) {}
      _cliCreatedConnIds.remove(managed.connectionId);
    }
    managed.markClosed();
    if (_byAlias.isEmpty) {
      for (final closeWatch in _watchClosers.toList()) {
        closeWatch();
      }
    }
  }

  void _reassignSessionsAfterClose(String closedAlias) {
    final fallback = _byAlias.keys.isEmpty ? null : _byAlias.keys.last;
    for (final entry in _activeBySession.entries.toList()) {
      if (entry.value == closedAlias) {
        if (fallback == null) {
          _activeBySession.remove(entry.key);
        } else {
          _activeBySession[entry.key] = fallback;
        }
      }
    }
  }

  String? _activeAliasFor(String session) {
    final explicit = _activeBySession[session];
    if (explicit != null && _byAlias.containsKey(explicit)) return explicit;
    if (_byAlias.length == 1) return _byAlias.keys.first;
    return null;
  }

  _ManagedConnection? _resolveManaged(String session, String? target) {
    if (target != null && target.isNotEmpty) {
      return _findByAliasOrTarget(target);
    }
    final active = _activeAliasFor(session);
    return active == null ? null : _byAlias[active];
  }

  _ManagedConnection? _findByAliasOrTarget(String key) {
    if (_byAlias[key] case final direct?) return direct;
    final upper = key.toUpperCase();
    for (final conn in _byAlias.values) {
      if (conn.alias.toUpperCase() == upper ||
          conn.connectionId.toUpperCase() == upper ||
          conn.definition.name.toUpperCase() == upper ||
          conn.target.toUpperCase() == upper ||
          conn.definition.serial?.serialPort.toUpperCase() == upper) {
        return conn;
      }
    }
    return null;
  }

  String _allocateAlias(String preferred) {
    final trimmed = preferred.trim();
    // GUI 模式尽量保留中文/原始名称，仅清理控制字符与空白；纯英文目标与原规则兼容。
    final clean = _isGuiMode
        ? (trimmed.isEmpty ? 'conn' : trimmed)
        : () {
            final base = trimmed.replaceAll(RegExp(r'[^A-Za-z0-9._\-:]+'), '_');
            return base.isEmpty ? 'conn' : base;
          }();
    if (!_byAlias.containsKey(clean)) return clean;
    for (var i = 2; ; i++) {
      final candidate = '$clean#$i';
      if (!_byAlias.containsKey(candidate)) return candidate;
    }
  }

  String _defaultTargetFor(ConnectionDefinition def) {
    if (def.serial case final s?) return s.serialPort.toUpperCase();
    return switch (def.protocol) {
      InterfaceProtocol.tcpClient =>
        'tcp://${def.tcpClient.remoteHost}:${def.tcpClient.remotePort}',
      InterfaceProtocol.tcpServer =>
        'tcp-server://${def.tcpServer.nicKey.isEmpty ? '*' : def.tcpServer.nicKey}:${def.tcpServer.localPort}',
      InterfaceProtocol.udp =>
        'udp://${def.udp.targetHost}:${def.udp.targetPort}',
      null => def.name,
    };
  }

  Map<String, Object?> _buildStatusPayload(String session) => {
    'ok': true,
    'pid': pid,
    'mode': mode.name,
    'session': session,
    'activeAlias': _activeAliasFor(session),
    'connections': [for (final c in _byAlias.values) _summarize(c).toJson()],
  };

  DaemonConnectionSummary _summarize(_ManagedConnection c) {
    final snap = _runtime.connection(c.connectionId);
    final sessionStats = _runtime.sessionStatsFor(c.connectionId);
    final nicKey = switch (c.definition.protocol) {
      InterfaceProtocol.tcpClient => c.definition.tcpClient.nicKey,
      InterfaceProtocol.tcpServer => c.definition.tcpServer.nicKey,
      InterfaceProtocol.udp => c.definition.udp.nicKey,
      null => null,
    };
    return DaemonConnectionSummary(
      alias: c.alias,
      connectionId: c.connectionId,
      target: c.target,
      driverId: c.definition.driverId,
      paramsSummary: describeConnectionParams(c.definition),
      phase: snap.phase.name,
      connected: snap.connected || snap.phase == ConnectionPhase.listening,
      txBytes: sessionStats?.txBytes ?? c.txBytes,
      rxBytes: sessionStats?.rxBytes ?? c.rxBytes,
      connectedAt: c.connectedAt,
      serialPort: c.definition.serial?.serialPort.toUpperCase(),
      nicKey: nicKey,
      detail: snap.detail,
    );
  }
}

Future<void> _sendJson(
  HttpResponse response,
  int statusCode,
  Map<String, Object?> payload,
) async {
  response.statusCode = statusCode;
  response.headers.contentType = ContentType.json;
  response.write(jsonEncode(payload));
  await response.close();
}

String _generateToken() {
  final rng = Random.secure();
  return List.generate(
    16,
    (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

bool _containsBytes(Uint8List haystack, Uint8List needle) {
  if (needle.isEmpty) return true;
  if (needle.length > haystack.length) return false;
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var ok = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return true;
  }
  return false;
}
