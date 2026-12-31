/// Windows 11 原生 DWM 背景材质（Mica）与沉浸式暗色/边框色桥接。
///
/// 仅依赖 `flutter/foundation.dart` 与 `flutter/services.dart`：
/// - Win11 22H2+（Build ≥ 22621）：启用真系统 Mica，并与当前主题同步明暗与边框色；
/// - Win10 / Win11 21H2 / 非 Windows / Widget 测试环境：安全降级为不透明分层表面。
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 与原生 Runner `clovecom/window_backdrop` 通道通信的窗口材质控制器。
class WindowsBackdropController extends ChangeNotifier {
  WindowsBackdropController({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('clovecom/window_backdrop');

  final MethodChannel _channel;
  bool _isWindows11 = false;
  bool _micaSupported = false;
  bool _softwareRendering = false;
  bool _initialized = false;

  /// 引擎实际选中的 DXGI 适配器是否使用 CPU 绘制。
  bool get softwareRendering => _softwareRendering;

  /// 当前运行环境是否为 Windows 11（Build ≥ 22000）。
  bool get isWindows11 => _isWindows11;

  /// 当前运行环境是否支持原生 Mica（Windows 11 22H2+，Build ≥ 22621）。
  bool get micaSupported => _micaSupported;

  /// 是否已完成能力探测。
  bool get initialized => _initialized;

  /// 查询原生窗口材质能力。测试或非桌面环境缺少通道时安全回退为 false。
  Future<bool> initialize() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) {
      _initialized = true;
      return false;
    }
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>(
        'queryCapabilities',
      );
      final isWin11 = result?['isWindows11'] == true;
      final mica = result?['micaSupported'] == true;
      final software = result?['softwareRendering'] == true;
      final changed =
          isWin11 != _isWindows11 ||
          mica != _micaSupported ||
          software != _softwareRendering ||
          !_initialized;
      _softwareRendering = software;
      _isWindows11 = isWin11;
      _micaSupported = mica;
      _initialized = true;
      if (changed) notifyListeners();
      return _micaSupported;
    } on MissingPluginException {
      _initialized = true;
      return false;
    } on PlatformException {
      _initialized = true;
      return false;
    }
  }

  /// 将当前主题的明暗模式与窗口边框色同步到 Windows DWM（Win10 同步暗色，Win11 同步暗色/边框/Mica）。
  Future<void> syncTheme({required bool isDark, Color? borderColor}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.windows) return;
    try {
      await _channel.invokeMethod<bool>('syncTheme', <String, Object?>{
        'isDark': isDark,
        if (borderColor != null)
          'borderColorRgb': borderColor.toARGB32() & 0x00FFFFFF,
      });
    } on MissingPluginException {
      // 测试环境无原生通道时忽略。
    } on PlatformException {
      // 忽略 DWM 瞬态失败，保留应用内不透明回退表现。
    }
  }
}
