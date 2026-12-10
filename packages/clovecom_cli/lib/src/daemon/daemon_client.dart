import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clovecom_core/clovecom_core.dart';
import 'package:path/path.dart' as p;

import '../exit_codes.dart';

class DaemonStatusResponse {
  const DaemonStatusResponse({
    required this.pid,
    required this.mode,
    required this.session,
    required this.activeAlias,
    required this.connections,
  });

  final int pid;
  final String mode;
  final String session;
  final String? activeAlias;
  final List<DaemonConnectionSummary> connections;
}

/// 本地 Loopback HTTP RPC 客户端：支持探测独立无头守护进程或附着运行中的 CloveCOM GUI。
class DaemonClient {
  DaemonClient._(this._port, this._token, {required this.mode});

  final int _port;
  final String _token;
  final CommRpcHostMode mode;
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 2);

  void close() => _http.close(force: true);

  /// 探测当前数据目录是否已有存活的本地 RPC 宿主（不会拉起新进程）。
  /// [attach] 为 `true` 时仅探测运行中的 CloveCOM GUI；为 `false` 时探测独立无头守护进程。
  static Future<DaemonClient?> tryConnectExisting(
    Directory dataDir, {
    bool attach = false,
  }) async {
    final fileName = attach ? guiRpcStateFileName : daemonStateFileName;
    final stateFile = File(p.join(dataDir.path, fileName));
    if (!await stateFile.exists()) return null;
    try {
      final raw = jsonDecode(await stateFile.readAsString());
      if (raw is! Map) return null;
      final port = (raw['port'] as num?)?.toInt();
      final token = raw['token'] as String?;
      if (port == null || port <= 0 || token == null || token.isEmpty) {
        return null;
      }
      final client = DaemonClient._(
        port,
        token,
        mode: attach ? CommRpcHostMode.gui : CommRpcHostMode.daemon,
      );
      final ok = await client._probeHealth();
      if (ok) return client;
      client.close();
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 附着到运行中的 CloveCOM GUI RPC 宿主；未检测到 GUI 时抛出明确错误，不拉起无头守护进程。
  static Future<DaemonClient> connectAttachedGui(Directory dataDir) async {
    final existing = await tryConnectExisting(dataDir, attach: true);
    if (existing != null) return existing;
    throw CliException(
      '未检测到运行中的 CloveCOM GUI 实例，请先启动 CloveCOM 桌面应用，或去掉 --attach 使用独立无头模式',
      exitCode: CliExitCodes.ioErr,
      code: 'gui_not_running',
    );
  }

  /// 根据 [attach] 模式连接运行中 GUI，或按需静默拉起独立无头守护进程。
  static Future<DaemonClient> connectOrStart(
    Directory dataDir, {
    bool attach = false,
  }) => attach ? connectAttachedGui(dataDir) : ensureRunning(dataDir);

  /// 获取或按需静默拉起无头守护进程。
  static Future<DaemonClient> ensureRunning(Directory dataDir) async {
    final existing = await tryConnectExisting(dataDir);
    if (existing != null) return existing;

    final exe = Platform.resolvedExecutable;
    final exeLower = p.basename(exe).toLowerCase();
    final isDartVm = exeLower == 'dart.exe' || exeLower == 'dart';
    final args = isDartVm
        ? <String>[
            'run',
            Platform.script.toFilePath(),
            '--data-dir',
            dataDir.path,
            '_daemon',
          ]
        : <String>['--data-dir', dataDir.path, '_daemon'];

    await Process.start(
      exe,
      args,
      mode: ProcessStartMode.detached,
      runInShell: false,
    );

    final deadline = DateTime.now().add(const Duration(seconds: 6));
    while (DateTime.now().isBefore(deadline)) {
      final client = await tryConnectExisting(dataDir);
      if (client != null) return client;
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    throw CliException(
      '启动 CloveCOM 无头守护进程超时',
      exitCode: CliExitCodes.software,
      code: 'daemon_start_timeout',
    );
  }

  Future<bool> _probeHealth() async {
    try {
      final req = await _http
          .getUrl(Uri.http('127.0.0.1:$_port', '/health'))
          .timeout(const Duration(milliseconds: 400));
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_token');
      final res = await req.close().timeout(const Duration(milliseconds: 400));
      await res.drain<void>();
      return res.statusCode == HttpStatus.ok;
    } catch (_) {
      return false;
    }
  }

  Future<DaemonStatusResponse> status(String session) async {
    final json = await _getJson('/status', {'session': session});
    final list = (json['connections'] as List? ?? const [])
        .map(
          (e) => DaemonConnectionSummary.fromJson(
            Map<String, dynamic>.from(e as Map),
          ),
        )
        .toList();
    return DaemonStatusResponse(
      pid: (json['pid'] as num?)?.toInt() ?? 0,
      mode: json['mode'] as String? ?? mode.name,
      session: json['session'] as String? ?? session,
      activeAlias: json['activeAlias'] as String?,
      connections: list,
    );
  }

  Future<Map<String, dynamic>> connect({
    required String session,
    required String target,
    required ConnectionDefinition definition,
    String? alias,
  }) => _postJson('/connect', {
    'session': session,
    'target': target,
    if (alias != null && alias.isNotEmpty) 'alias': alias,
    'definition': encodeDefinitionForDaemon(definition),
  });

  Future<Map<String, dynamic>> disconnect({
    required String session,
    String? target,
    List<String>? targets,
    bool all = false,
  }) => _postJson('/disconnect', {
    'session': session,
    if (target != null && target.isNotEmpty) 'target': target,
    if (targets != null && targets.isNotEmpty) 'targets': targets,
    'all': all,
  });

  Future<Map<String, dynamic>> use({
    required String session,
    required String target,
  }) => _postJson('/use', {'session': session, 'target': target});

  Future<Map<String, dynamic>> send({
    required String session,
    String? target,
    required Uint8List bytes,
    int? periodMs,
    int? count,
    int? durationMs,
    int waitMs = 0,
    Uint8List? expectBytes,
  }) => _postJson('/send', {
    'session': session,
    if (target != null && target.isNotEmpty) 'target': target,
    'bytesBase64': base64Encode(bytes),
    if (periodMs != null) 'periodMs': periodMs,
    if (count != null) 'count': count,
    if (durationMs != null) 'durationMs': durationMs,
    'waitMs': waitMs,
    if (expectBytes != null) 'expectBase64': base64Encode(expectBytes),
  });

  Future<Stream<Map<String, dynamic>>> watch({
    required String session,
    String? target,
    List<String>? targets,
    bool all = false,
  }) async {
    final targetList = <String>[
      if (targets != null) ...targets.where((t) => t.trim().isNotEmpty),
      if (target != null && target.trim().isNotEmpty) target.trim(),
    ];
    final uri = Uri.http('127.0.0.1:$_port', '/watch', {
      'session': session,
      if (targetList.isNotEmpty) 'target': targetList,
      if (all) 'all': '1',
    });
    final req = await _http.getUrl(uri);
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_token');
    final res = await req.close();
    if (res.statusCode != HttpStatus.ok) {
      final text = await utf8.decoder.bind(res).join();
      final decoded = _tryDecodeMap(text);
      throw CliException(
        decoded?['error'] as String? ?? '启动监听失败（HTTP ${res.statusCode}）',
        exitCode: res.statusCode == HttpStatus.notFound
            ? CliExitCodes.usage
            : CliExitCodes.ioErr,
        code: decoded?['code'] as String? ?? 'watch_failed',
      );
    }
    return res
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .where((line) => line.trim().isNotEmpty)
        .map((line) => Map<String, dynamic>.from(jsonDecode(line) as Map));
  }

  Future<Stream<Map<String, dynamic>>> transfer({
    required String session,
    String? target,
    required String direction,
    required String protocol,
    String? inputFile,
    String? outputDir,
    int? timeoutMs,
  }) async {
    final req = await _http.postUrl(Uri.http('127.0.0.1:$_port', '/transfer'));
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_token');
    req.headers.contentType = ContentType.json;
    req.write(
      jsonEncode({
        'session': session,
        if (target != null && target.isNotEmpty) 'target': target,
        'direction': direction,
        'protocol': protocol,
        if (inputFile != null && inputFile.isNotEmpty) 'inputFile': inputFile,
        if (outputDir != null && outputDir.isNotEmpty) 'outputDir': outputDir,
        'timeoutMs': ?timeoutMs,
      }),
    );
    final res = await req.close();
    if (res.statusCode != HttpStatus.ok) {
      final text = await utf8.decoder.bind(res).join();
      final decoded = _tryDecodeMap(text);
      throw CliException(
        decoded?['error'] as String? ?? '启动文件传输失败（HTTP ${res.statusCode}）',
        exitCode: _mapHttpStatusToExitCode(res.statusCode),
        code: decoded?['code'] as String? ?? 'transfer_failed',
      );
    }
    return res
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .where((line) => line.trim().isNotEmpty)
        .map((line) => Map<String, dynamic>.from(jsonDecode(line) as Map));
  }

  Future<Map<String, dynamic>> _getJson(
    String path, [
    Map<String, String>? query,
  ]) async {
    final req = await _http.getUrl(Uri.http('127.0.0.1:$_port', path, query));
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_token');
    final res = await req.close();
    final text = await utf8.decoder.bind(res).join();
    final map = _tryDecodeMap(text) ?? <String, dynamic>{};
    if (res.statusCode != HttpStatus.ok) {
      throw CliException(
        map['error'] as String? ?? '守护进程请求失败（HTTP ${res.statusCode}）',
        exitCode: _mapHttpStatusToExitCode(res.statusCode),
        code: map['code'] as String? ?? 'daemon_error',
      );
    }
    return map;
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, Object?> body,
  ) async {
    final req = await _http.postUrl(Uri.http('127.0.0.1:$_port', path));
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_token');
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(body));
    final res = await req.close();
    final text = await utf8.decoder.bind(res).join();
    final map = _tryDecodeMap(text) ?? <String, dynamic>{};
    if (res.statusCode != HttpStatus.ok) {
      throw CliException(
        map['error'] as String? ?? '守护进程请求失败（HTTP ${res.statusCode}）',
        exitCode: _mapHttpStatusToExitCode(res.statusCode),
        code: map['code'] as String? ?? 'daemon_error',
      );
    }
    return map;
  }

  int _mapHttpStatusToExitCode(int status) => switch (status) {
    HttpStatus.badRequest || HttpStatus.notFound => CliExitCodes.usage,
    HttpStatus.conflict || HttpStatus.badGateway => CliExitCodes.ioErr,
    _ => CliExitCodes.software,
  };

  Map<String, dynamic>? _tryDecodeMap(String text) {
    try {
      final decoded = jsonDecode(text);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }
}
