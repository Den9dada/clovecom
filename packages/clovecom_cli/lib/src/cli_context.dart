import 'dart:io';

import 'package:clovecom_core/clovecom_core.dart';

import 'daemon/daemon_client.dart';
import 'output.dart';
import 'signal_guard.dart';

/// 单次 CLI 命令执行上下文：延迟加载共享数据目录、协议库与通信运行时，退出时统一释放。
class CliContext {
  CliContext({
    required this.output,
    required this.signals,
    this.dataDirOverride,
    this.sessionOverride,
    this.attachGui = false,
    this.luaExecutableOverride,
    this.luaSdkOverride,
  });

  final CliOutput output;
  final SignalGuard signals;
  final String? dataDirOverride;
  final String? sessionOverride;
  final bool attachGui;
  final String? luaExecutableOverride;
  final String? luaSdkOverride;

  String? _sessionId;
  Directory? _dataDir;
  ProtocolLibrary? _protocolLibrary;
  CommunicationRuntime? _runtime;

  String get sessionId => _sessionId ??=
      (sessionOverride != null && sessionOverride!.trim().isNotEmpty)
          ? sessionOverride!.trim()
          : resolveTerminalSessionId();

  Future<Directory> resolveDataDir() async {
    return _dataDir ??= await resolveClovecomDataDirectory(
      overridePath: dataDirOverride,
    );
  }

  Future<ClovecomDataLayout> resolveDataLayout() async =>
      ClovecomDataLayout(await resolveDataDir());

  // 命令只借用客户端，正常返回、抛错和中断都由上下文释放。
  // 关闭 RPC 客户端不影响宿主中的持久通信连接。
  final _clients = <DaemonClient>{};

  DaemonClient _own(DaemonClient client) {
    if (signals.isCancelled) {
      client.close();
      throw StateError('命令已中断');
    }
    if (_clients.isEmpty) signals.registerCleanup(_closeClients);
    _clients.add(client);
    return client;
  }

  Future<void> _closeClients() async {
    for (final client in _clients) {
      client.close();
    }
    _clients.clear();
  }

  /// 扫描只标注 CLI 自身占用，始终只读探测无头宿主。
  Future<DaemonClient?> tryConnectExistingDaemon() async {
    final client = await DaemonClient.tryConnectExisting(await resolveDataDir());
    return client == null ? null : _own(client);
  }

  /// 附着模式必须找到 GUI，其余情况只探测现有无头宿主。
  Future<DaemonClient?> tryConnectCommHost() async {
    if (!attachGui) return tryConnectExistingDaemon();
    return _own(await DaemonClient.connectAttachedGui(await resolveDataDir()));
  }

  /// 连接或按需启动通信宿主：开启 `--attach` 时附着运行中 GUI，否则确保无头守护进程运行。
  Future<DaemonClient> connectOrStartCommHost() async {
    final dataDir = await resolveDataDir();
    return _own(await DaemonClient.connectOrStart(dataDir, attach: attachGui));
  }

  Future<ProtocolLibrary> loadProtocolLibrary() async {
    if (_protocolLibrary != null) return _protocolLibrary!;
    final layout = await resolveDataLayout();
    final luaRuntime = LuaRuntime(
      executable: luaExecutableOverride,
      sdk: luaSdkOverride,
    );
    final library = ProtocolLibrary(runtime: luaRuntime);
    await library.initialize(
      file: layout.protocolsLibraryFile,
      scriptsDirectory: layout.scriptsDirectory,
    );
    _protocolLibrary = library;
    return library;
  }

  Future<CommunicationRuntime> loadCommunicationRuntime({
    bool loadSavedConfig = true,
  }) async {
    if (_runtime != null) return _runtime!;
    final dataDir = await resolveDataDir();
    final store = loadSavedConfig
        ? FileCommunicationConfigurationStore(
            directoryProvider: () async => dataDir,
          )
        : null;
    final runtime = CommunicationRuntime(configurationStore: store);
    if (loadSavedConfig) {
      await runtime.initialize();
    }
    _runtime = runtime;
    return runtime;
  }

  Future<void> dispose() async {
    await _closeClients();
    if (_runtime != null) {
      await _runtime!.dispose();
      _runtime = null;
    }
    if (_protocolLibrary != null) {
      _protocolLibrary!.dispose();
      _protocolLibrary = null;
    }
  }
}
