import 'dart:async';
import 'dart:io';

import 'app/application/app_update.dart';
import 'features/communication/communication.dart';
import 'features/lua/lua.dart';
import 'app/platform/app_update_preferences.dart';
import 'app/platform/windows_app_update.dart';
import 'features/protocol_editor/protocol_editor.dart';
import 'features/ch34x/ch34x.dart';
import 'shared/workbench/status_bar_service.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import 'shared/design_system/desktop_theme.dart';
import 'shared/design_system/layout/responsive.dart';
import 'shared/design_system/theme/app_theme_controller.dart';
import 'shared/design_system/widgets/ds_toast.dart';
import 'app/presentation/home_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
        title: '通信助手',
        backgroundColor: AppDesignTokens.fallbackLight.bgCanvas,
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
  await runtime.initialize();
  final luaRuntime = LuaRuntime();
  final luaScriptStore = LuaScriptStore();
  final protocolLibrary = ProtocolLibrary(
    runtime: luaRuntime,
    scriptStore: luaScriptStore,
  );
  final luaWorkspace = LuaWorkspaceService(
    scriptStore: luaScriptStore,
    runtime: luaRuntime,
    commGateway: runtime,
    activeInteractionLeaseHolders: protocolLibrary.activeLeaseHolders,
  );
  try {
    final supportDir = await getApplicationSupportDirectory();
    await luaScriptStore.initialize(
      directory: Directory('${supportDir.path}/scripts'),
    );
    await protocolLibrary.initialize(
      file: File('${supportDir.path}/protocols/library-v7.json'),
      scriptsDirectory: Directory('${supportDir.path}/scripts'),
    );
    luaWorkspace.syncFromStore();
  } catch (error) {
    debugPrint('初始化协议与脚本库失败：$error');
  }
  runApp(
    MyApp(
      runtime: runtime,
      ownsRuntime: true,
      protocolLibrary: protocolLibrary,
      ownsProtocolLibrary: true,
      luaWorkspace: luaWorkspace,
      ownsLuaWorkspace: true,
      manageWindow: desktop,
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
    this.updateController,
    this.statusBar,
    this.createCh341Service,
  });
  final CommunicationRuntime? runtime;
  final bool ownsRuntime, ownsProtocolLibrary, ownsLuaWorkspace, manageWindow;
  final ProtocolLibrary? protocolLibrary;
  final LuaWorkspaceService? luaWorkspace;
  final AppUpdateController? updateController;
  final StatusBarService? statusBar;
  final Ch341ServiceFactory? createCh341Service;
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
      widget.luaWorkspace ??
      LuaWorkspaceService(
        scriptStore: _protocolLibrary.scriptStore,
        runtime: _protocolLibrary.runtime,
        commGateway: _runtime,
        activeInteractionLeaseHolders: _protocolLibrary.activeLeaseHolders,
      );
  late final QuickCommandCatalog _quickCommands = QuickCommandCatalog(
    store: _runtime.configurationStore == null ? null : FileQuickCommandsStore(),
    protocolLibrary: _protocolLibrary,
  );
  final _themeController = AppThemeController();
  late final StatusBarService _statusBar;
  late final bool _ownsStatusBar;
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
    if (widget.manageWindow) windowManager.addListener(this);
    _runtime.workspaceChanges.addListener(_configurationChanged);
    unawaited(_loadThemes());
    if (!_runtime.configurationReady) unawaited(_runtime.initialize());
    if (!_protocolLibrary.initialized) {
      unawaited(_initProtocolLibrary());
    } else if (!_luaWorkspace.initialized) {
      _luaWorkspace.syncFromStore();
    }
    if (widget.updateController != null) {
      _updateController = widget.updateController;
    } else if (widget.manageWindow &&
        defaultTargetPlatform == TargetPlatform.windows) {
      _ownsUpdateController = true;
      unawaited(_initAppUpdate());
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _configurationChanged(),
    );
  }

  Future<void> _loadThemes() async {
    final warnings = await _themeController.load();
    if (!mounted || warnings.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDsToast(
        '部分自定义主题存在告警（${warnings.length} 项）：${warnings.first}',
        kind: DsToastKind.warning,
      );
    });
  }

  Future<void> _initProtocolLibrary() async {
    try {
      await _protocolLibrary.initialize();
      _luaWorkspace.syncFromStore();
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
      if (mounted) showDsToast(error, kind: DsToastKind.error);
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
      await _runtime.flushConfiguration();
      await _quickCommands.flush();
      await _themeController.flush();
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
      showDsToast('退出未完成，可重试：$error', kind: DsToastKind.error);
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
    _themeController.dispose();
    _quickCommands.dispose();
    if (_ownsStatusBar) _statusBar.dispose();
    if (_ownsLuaWorkspace) _luaWorkspace.dispose();
    if (_ownsProtocolLibrary) _protocolLibrary.dispose();
    if (_ownsRuntime) {
      unawaited(
        _runtime.dispose().catchError((Object error) {
          debugPrint('通信内核释放失败：$error');
        }),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider<CommunicationRuntime>.value(value: _runtime),
      ChangeNotifierProvider<ProtocolLibrary>.value(value: _protocolLibrary),
      ChangeNotifierProvider<LuaWorkspaceService>.value(value: _luaWorkspace),
      ChangeNotifierProvider<QuickCommandCatalog>.value(value: _quickCommands),
      Provider<StatusBarService>.value(value: _statusBar),
      Provider<Ch341ServiceFactory>.value(
        value: widget.createCh341Service ?? Ch341ServiceWin32.new,
      ),
    ],
    child: AppThemeScope(
      controller: _themeController,
      child: ListenableBuilder(
        listenable: _themeController,
        builder: (context, _) => MaterialApp(
          title: '通信助手',
          debugShowCheckedModeBanner: false,
          theme: buildDesktopTheme(wincTheme: _themeController.activeTheme),
          themeAnimationDuration: Duration.zero,
          builder: (context, child) => DsToastHost(
            key: DsToastHostState.rootKey,
            child: ResponsiveScope(child: child!),
          ),
          home: HomeView(
            updateController: _updateController,
            onExitForUpdate: _closeWindow,
          ),
        ),
      ),
    ),
  );
}
