import 'dart:async';
import 'dart:io';

import 'app/application/app_update.dart';
import 'features/communication/communication.dart';
import 'features/lua/lua.dart';
import 'app/platform/app_update_preferences.dart';
import 'app/platform/windows_app_update.dart';
import 'features/protocol_editor/protocol_editor.dart';
import 'features/ch34x/ch34x.dart';
import 'shared/platform/core_listenable_bridge.dart';
import 'shared/platform/windows_frame_binding.dart';
import 'shared/workbench/status_bar_service.dart';

import 'package:clovecom_core/shared/platform/app_data_directory.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import 'shared/fluent/fluent.dart';
import 'shared/l10n/l10n.dart';
import 'app/presentation/home_view.dart';

Future<void> main() async {
  if (!kIsWeb && Platform.isWindows) {
    WindowsFrameBinding();
  } else {
    WidgetsFlutterBinding.ensureInitialized();
  }
  final desktop =
      !kIsWeb &&
      {
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      }.contains(defaultTargetPlatform);
  if (desktop) {
    await windowManager.ensureInitialized();
    await windowManager.setPreventClose(true);
    await windowManager.waitUntilReadyToShow(
      WindowOptions(
        size: AppWindowMetrics.preferredSize,
        minimumSize: AppWindowMetrics.minimumSize,
        center: true,
        title: 'CloveCOM',
        backgroundColor: null,
        titleBarStyle: TitleBarStyle.hidden,
        windowButtonVisibility: false,
      ),
      () async {
        await windowManager.show();
        await windowManager.focus();
      },
    );
  }
  final runtime = CommunicationRuntime(
    configurationStore: FileCommunicationConfigurationStore(),
    interfaceScanner: () => scanInterfaceEndpoints(SerialPortCatalog()),
  );
  final luaRuntime = LuaRuntime();
  final luaScriptStore = LuaScriptStore();
  final protocolLibrary = ProtocolLibrary(
    runtime: luaRuntime,
    scriptStore: luaScriptStore,
  );
  final luaWorkspace = protocolLibrary.createLuaWorkspace();
  // 并行初始化通信配置与协议/脚本库，缩短冷启动首帧等待时间。
  await Future.wait([
    runtime.initialize(),
    () async {
      try {
        final supportDir = await getApplicationSupportDirectory();
        final dataLayout = ClovecomDataLayout(supportDir);
        await luaScriptStore.initialize(directory: dataLayout.scriptsDirectory);
        await protocolLibrary.initialize(
          file: dataLayout.protocolsLibraryFile,
          scriptsDirectory: dataLayout.scriptsDirectory,
        );
      } catch (error) {
        debugPrint('初始化协议与脚本库失败：$error');
      }
    }(),
  ]);
  runApp(
    MyApp(
      runtime: runtime,
      ownsRuntime: true,
      protocolLibrary: protocolLibrary,
      ownsProtocolLibrary: true,
      luaWorkspace: luaWorkspace,
      ownsLuaWorkspace: true,
      manageWindow: desktop,
      startGuiRpcAfterFirstFrame: desktop,
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({
    super.key,
    this.runtime,
    this.ownsRuntime = false,
    this.protocolLibrary,
    this.ownsProtocolLibrary = false,
    this.luaWorkspace,
    this.ownsLuaWorkspace = false,
    this.manageWindow = false,
    this.guiRpcServer,
    this.startGuiRpcAfterFirstFrame = false,
    this.updateController,
    this.statusBar,
    this.createCh341Service,
    this.localeController,
  });
  final CommunicationRuntime? runtime;
  final bool ownsRuntime,
      ownsProtocolLibrary,
      ownsLuaWorkspace,
      manageWindow,
      startGuiRpcAfterFirstFrame;
  final CommRpcServer? guiRpcServer;
  final ProtocolLibrary? protocolLibrary;
  final LuaWorkspaceService? luaWorkspace;
  final AppUpdateController? updateController;
  final StatusBarService? statusBar;
  final Ch341ServiceFactory? createCh341Service;
  final AppLocaleController? localeController;
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp>
    with WindowListener, WidgetsBindingObserver {
  late final CommunicationRuntime _runtime =
      widget.runtime ?? CommunicationRuntime();
  late final ProtocolLibrary _protocolLibrary =
      widget.protocolLibrary ?? ProtocolLibrary();
  late final LuaWorkspaceService _luaWorkspace =
      widget.luaWorkspace ?? _protocolLibrary.createLuaWorkspace();
  late final QuickCommandCatalog _quickCommands = QuickCommandCatalog(
    store: _runtime.configurationStore == null
        ? null
        : FileCommunicationConfigurationStore(filename: 'quick_commands.json'),
    protocolLibrary: _protocolLibrary,
  );
  final _themeController = FluentThemeController();
  final _backdropController = WindowsBackdropController();
  late final AppLocaleController _localeController =
      widget.localeController ?? AppLocaleController();
  late final bool _ownsLocaleController = widget.localeController == null;
  late final Listenable _appRootListenable = Listenable.merge([
    _themeController,
    _backdropController,
    _localeController,
  ]);
  late final StatusBarService _statusBar;
  late final bool _ownsStatusBar;
  CommRpcServer? _guiRpcServer;
  AppUpdateController? _updateController;
  bool _ownsUpdateController = false;
  bool _closingWindow = false;
  bool _allowNativeClose = false;
  String? _reportedConfigurationError;
  bool get _ownsRuntime => widget.runtime == null || widget.ownsRuntime;
  bool get _ownsProtocolLibrary =>
      widget.protocolLibrary == null || widget.ownsProtocolLibrary;
  bool get _ownsLuaWorkspace =>
      widget.luaWorkspace == null || widget.ownsLuaWorkspace;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _themeController.updatePlatformBrightness(
      WidgetsBinding.instance.platformDispatcher.platformBrightness,
    );
    _ownsStatusBar = widget.statusBar == null;
    _statusBar = widget.statusBar ?? StatusBarService();
    _guiRpcServer = widget.guiRpcServer;
    if (widget.manageWindow) windowManager.addListener(this);
    _runtime.workspaceChanges.addListener(_configurationChanged);
    _themeController.addListener(_syncWindowBackdropTheme);
    unawaited(_initBackdrop());
    unawaited(_loadThemes());
    if (_ownsLocaleController && !_localeController.loaded) {
      unawaited(_localeController.load());
    }
    if (!_runtime.configurationReady) unawaited(_runtime.initialize());
    if (!_protocolLibrary.initialized) {
      unawaited(_initProtocolLibrary());
    }
    if (widget.updateController != null) {
      _updateController = widget.updateController;
    } else if (widget.manageWindow &&
        defaultTargetPlatform == TargetPlatform.windows) {
      _ownsUpdateController = true;
      unawaited(_initAppUpdate());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _configurationChanged();
      if (widget.startGuiRpcAfterFirstFrame && _guiRpcServer == null) {
        unawaited(_startGuiRpcServer());
      }
    });
  }

  Future<void> _startGuiRpcServer() async {
    try {
      final dataDir = await resolveClovecomDataDirectory();
      if (!mounted || _closingWindow) return;
      final rpc = CommRpcServer.forGui(
        dataDir: dataDir,
        runtime: _runtime,
        protocolLibrary: _protocolLibrary,
      );
      await rpc.start();
      if (!mounted || _closingWindow) {
        await rpc.shutdown();
        return;
      }
      _guiRpcServer = rpc;
    } catch (error) {
      debugPrint('启动 GUI 本地 CLI 附着 RPC 服务失败：$error');
    }
  }

  Future<void> _initBackdrop() async {
    await _backdropController.initialize();
    if (!mounted) return;
    final softwareRendering = _backdropController.softwareRendering;
    if (WidgetsBinding.instance case final WindowsFrameBinding binding) {
      binding.softwareRendering = softwareRendering;
    }
    if (softwareRendering) {
      // 纯 CPU 软渲染下收紧图片解码缓存，降低系统内存压力。
      final imageCache = PaintingBinding.instance.imageCache;
      if (imageCache.maximumSize > 50) imageCache.maximumSize = 50;
      const maxBytes = 32 << 20;
      if (imageCache.maximumSizeBytes > maxBytes) {
        imageCache.maximumSizeBytes = maxBytes;
      }
    }
    _syncWindowBackdropTheme();
  }

  void _syncWindowBackdropTheme() {
    final softwareRendering = _backdropController.softwareRendering;
    final tokens = _themeController
        .buildThemeData(
          micaActive: _backdropController.micaSupported && !softwareRendering,
          softwareRendering: softwareRendering,
        )
        .tokens;
    unawaited(
      _backdropController.syncTheme(
        isDark: tokens.isDark,
        borderColor: tokens.borderSubtle,
      ),
    );
  }

  Future<void> _loadThemes() async {
    final warnings = await _themeController.load();
    if (!mounted || warnings.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showFluentToast(
        '部分自定义主题存在告警（${warnings.length} 项）：${warnings.first}',
        kind: FluentToastKind.warning,
      );
    });
  }

  Future<void> _initProtocolLibrary() async {
    try {
      await _protocolLibrary.initialize();
    } catch (error) {
      debugPrint('初始化内存协议库失败：$error');
    }
  }

  Future<void> _initAppUpdate() async {
    try {
      final dir = await getApplicationSupportDirectory();
      if (!mounted) return;
      final preferences = AppUpdatePreferences(
        File('${dir.path}/update_preferences.json'),
      );
      final interval = await preferences.load();
      if (!mounted) return;
      final controller = AppUpdateController(
        service: AppUpdateService(host: WindowsAppUpdateHost()),
        checkInterval: interval,
        saveInterval: preferences.save,
      )..start();
      setState(() => _updateController = controller);
    } catch (error) {
      debugPrint('初始化自动更新失败：$error');
    }
  }

  void _configurationChanged() {
    final error = _runtime.configurationError;
    if (error == null) {
      _reportedConfigurationError = null;
      return;
    }
    if (error == _reportedConfigurationError) return;
    _reportedConfigurationError = error;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showFluentToast(error, kind: FluentToastKind.error);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void onWindowClose() {
    unawaited(_closeWindow());
  }

  Future<void> _closeWindow() async {
    if (_closingWindow || _allowNativeClose) return;
    _closingWindow = true;
    try {
      await _guiRpcServer?.shutdown();
      await _runtime.flushConfiguration();
      await _quickCommands.flush();
      await _themeController.flush();
      await _localeController.flush();
      if (_ownsRuntime) await _runtime.dispose();
      if (defaultTargetPlatform == TargetPlatform.windows) {
        // Windows 插件的 destroy 直接投递 WM_QUIT。放行 WM_CLOSE，
        // 让原生窗口在消息循环内销毁，插件也会再次通知 onWindowClose。
        _allowNativeClose = true;
        await windowManager.setPreventClose(false);
        await windowManager.close();
      } else {
        await windowManager.destroy();
      }
    } catch (error) {
      if (_allowNativeClose) {
        _allowNativeClose = false;
        try {
          await windowManager.setPreventClose(true);
        } catch (restoreError) {
          debugPrint('恢复窗口关闭拦截失败：$restoreError');
        }
      }
      showFluentToast('退出未完成，可重试：$error', kind: FluentToastKind.error);
    } finally {
      _closingWindow = false;
    }
  }

  @override
  void didChangePlatformBrightness() {
    _themeController.updatePlatformBrightness(
      WidgetsBinding.instance.platformDispatcher.platformBrightness,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.manageWindow) windowManager.removeListener(this);
    _runtime.workspaceChanges.removeListener(_configurationChanged);
    if (_ownsUpdateController) _updateController?.dispose();
    _themeController.removeListener(_syncWindowBackdropTheme);
    _themeController.dispose();
    if (_ownsLocaleController) _localeController.dispose();
    _backdropController.dispose();
    _quickCommands.dispose();
    if (_ownsStatusBar) _statusBar.dispose();
    if (_ownsLuaWorkspace) _luaWorkspace.dispose();
    if (_ownsProtocolLibrary) _protocolLibrary.dispose();
    if (_ownsRuntime) {
      unawaited(
        (_guiRpcServer?.shutdown() ?? Future<void>.value())
            .then((_) => _runtime.dispose())
            .catchError((Object error) {
              debugPrint('通信内核释放失败：$error');
            }),
      );
    } else if (_guiRpcServer != null) {
      unawaited(_guiRpcServer!.shutdown());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      CoreChangeNotifierProvider<CommunicationRuntime>.value(value: _runtime),
      CoreChangeNotifierProvider<ProtocolLibrary>.value(value: _protocolLibrary),
      CoreChangeNotifierProvider<LuaWorkspaceService>.value(value: _luaWorkspace),
      ChangeNotifierProvider<QuickCommandCatalog>.value(value: _quickCommands),
      Provider<StatusBarService>.value(value: _statusBar),
      Provider<Ch341ServiceFactory>.value(
        value: widget.createCh341Service ?? Ch341ServiceWin32.new,
      ),
    ],
    child: AppLocaleScope(
      controller: _localeController,
      child: FluentThemeScope(
        controller: _themeController,
        child: ListenableBuilder(
          listenable: _appRootListenable,
          builder: (context, _) {
            final softwareRendering = _backdropController.softwareRendering;
            final micaActive =
                _backdropController.micaSupported && !softwareRendering;
            final fluentData = _themeController.buildThemeData(
              micaActive: micaActive,
              softwareRendering: softwareRendering,
            );
            return FluentApp(
              title: 'CloveCOM',
              theme: fluentData,
              locale: _localeController.effectiveLocale,
              localeResolutionCallback: AppLocaleController.resolveLocale,
              home: HomeView(
                updateController: _updateController,
                onExitForUpdate: _closeWindow,
              ),
            );
          },
        ),
      ),
    ),
  );
}
