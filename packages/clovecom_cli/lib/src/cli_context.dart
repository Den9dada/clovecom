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

  /// 连接通信宿主：开启 `--attach` 时附着运行中 GUI（未运行则报错）；否则探测无头守护进程。
  Future<DaemonClient?> tryConnectCommHost() async {
    final dataDir = await resolveDataDir();
    if (attachGui) {
      return DaemonClient.connectAttachedGui(dataDir);
    }
    return DaemonClient.tryConnectExisting(dataDir);
  }

  /// 连接或按需启动通信宿主：开启 `--attach` 时附着运行中 GUI，否则确保无头守护进程运行。
  Future<DaemonClient> connectOrStartCommHost() async {
    final dataDir = await resolveDataDir();
    return DaemonClient.connectOrStart(dataDir, attach: attachGui);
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
