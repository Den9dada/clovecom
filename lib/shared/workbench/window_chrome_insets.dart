import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

/// 窗口壳层向右侧主工作区广播的顶部安全区尺寸。
///
/// 方案 A 下右侧内容区向上扩展至原标题栏高度：
/// - 左侧边栏折叠时，`leadingInset` 为左上角单个「展开导航」按键预留水平空间；
/// - 桌面端 `trailingInset` 为右上角内嵌窗口控制三键（最小化/最大化/关闭）预留水平空间。
@immutable
class WindowChromeInsetsData {
  const WindowChromeInsetsData({
    this.topBarHeight = 0,
    this.leadingInset = 0,
    this.trailingInset = 0,
  });

  static const WindowChromeInsetsData zero = WindowChromeInsetsData();

  final double topBarHeight;
  final double leadingInset;
  final double trailingInset;

  bool get hasInsets => leadingInset > 0 || trailingInset > 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WindowChromeInsetsData &&
          other.topBarHeight == topBarHeight &&
          other.leadingInset == leadingInset &&
          other.trailingInset == trailingInset;

  @override
  int get hashCode => Object.hash(topBarHeight, leadingInset, trailingInset);
}

class WindowChromeInsets extends InheritedWidget {
  const WindowChromeInsets({
    super.key,
    required this.data,
    required super.child,
  });

  final WindowChromeInsetsData data;

  static WindowChromeInsetsData of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<WindowChromeInsets>()
          ?.data ??
      WindowChromeInsetsData.zero;

  @override
  bool updateShouldNotify(WindowChromeInsets oldWidget) =>
      data != oldWidget.data;
}

/// 桌面端窗口拖拽与双击最大化热区。
class WindowDragArea extends StatelessWidget {
  const WindowDragArea({super.key, this.child});

  final Widget? child;

  static bool get isDesktop =>
      !kIsWeb &&
      const {
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      }.contains(defaultTargetPlatform);

  Future<void> _toggleMaximize() async {
    try {
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
    } catch (_) {
      // Widget 测试环境无原生 window_manager 通道时忽略。
    }
  }

  void _startDragging() {
    try {
      windowManager.startDragging();
    } catch (_) {
      // Widget 测试环境无原生 window_manager 通道时忽略。
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktop) return child ?? const SizedBox.expand();
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => _startDragging(),
      onDoubleTap: _toggleMaximize,
      child: child ?? const SizedBox.expand(),
    );
  }
}
