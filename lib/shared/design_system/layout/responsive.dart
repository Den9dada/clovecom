/// 响应式布局契约：窗口尺寸阈值与布局密度断点的唯一事实来源。
///
/// - [AppWindowMetrics.minimumSize] 由 window_manager 在桌面窗口显示前应用；
/// - [Responsive]/[ResponsiveScope] 负责把当前窗口尺寸换算成布局密度
///   并广播给整棵 Widget 树（含对话框），页面按需消费。
library;

import 'package:flutter/widgets.dart';

/// 应用窗口尺寸与布局阈值常量（逻辑像素）。
abstract final class AppWindowMetrics {
  /// 桌面窗口的最小尺寸。
  static const Size minimumSize = Size(1120, 640);

  /// 启动时的默认窗口尺寸。
  static const Size preferredSize = Size(1440, 900);

  /// 展开导航最小宽度。
  static const double navMinWidth = 148;

  /// 展开导航默认宽度（默认与最小宽度一致）。
  static const double navWidth = navMinWidth;

  /// 展开导航最大宽度。
  static const double navMaxWidth = 360;

  /// 达到最小宽度后继续向左拖动的折叠阈值（等于最小宽度，拉出窗口左边缘时折叠）。
  static const double navCollapseOvershoot = navMinWidth;
}

/// 布局密度档位。
enum AppLayoutDensity {
  /// 紧凑：窗口接近最小阈值，面板收窄。
  compact,

  /// 常规：设计稿基准宽度附近。
  regular,

  /// 宽松：大窗口，留白与面板可以更舒展。
  expanded,
}

/// 根据窗口尺寸计算布局密度。
///
/// 宽 <1280 或高 <720 视为 compact（最小阈值 1120×640 之上的一档收窄
/// 布局）；宽 ≥1600 视为 expanded；其余为 regular。
AppLayoutDensity appDensityFor(Size size) {
  if (size.width < 1280 || size.height < 720) return AppLayoutDensity.compact;
  if (size.width >= 1600) return AppLayoutDensity.expanded;
  return AppLayoutDensity.regular;
}

enum _ResponsiveAspect { density, canvasSize }

/// 窗口尺寸与布局密度分别通知其订阅者。
class Responsive extends InheritedModel<_ResponsiveAspect> {
  const Responsive({
    super.key,
    required this.canvasSize,
    required this.density,
    required super.child,
  });

  /// 当前可用画布尺寸（逻辑像素）。
  final Size canvasSize;

  /// 当前布局密度。
  final AppLayoutDensity density;

  /// 读取当前密度，无祖先时根据 MediaQuery 尺寸计算。
  static AppLayoutDensity densityOf(BuildContext context) {
    final scoped = InheritedModel.inheritFrom<Responsive>(
      context,
      aspect: _ResponsiveAspect.density,
    );
    if (scoped != null) return scoped.density;
    final size = MediaQuery.maybeSizeOf(context);
    return size == null ? AppLayoutDensity.regular : appDensityFor(size);
  }

  /// 读取当前画布尺寸；无祖先时回退到 MediaQuery 尺寸。
  static Size sizeOf(BuildContext context) =>
      InheritedModel.inheritFrom<Responsive>(
        context,
        aspect: _ResponsiveAspect.canvasSize,
      )?.canvasSize ??
      MediaQuery.sizeOf(context);

  @override
  bool updateShouldNotify(Responsive oldWidget) =>
      oldWidget.density != density || oldWidget.canvasSize != canvasSize;

  @override
  bool updateShouldNotifyDependent(
    Responsive oldWidget,
    Set<_ResponsiveAspect> dependencies,
  ) =>
      (dependencies.contains(_ResponsiveAspect.density) &&
          oldWidget.density != density) ||
      (dependencies.contains(_ResponsiveAspect.canvasSize) &&
          oldWidget.canvasSize != canvasSize);
}

/// 监听视口尺寸变化并刷新 [Responsive]，挂在应用根部。
class ResponsiveScope extends StatelessWidget {
  const ResponsiveScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final fallback = MediaQuery.sizeOf(context);
        final size = Size(
          constraints.maxWidth.isFinite ? constraints.maxWidth : fallback.width,
          constraints.maxHeight.isFinite
              ? constraints.maxHeight
              : fallback.height,
        );
        return Responsive(
          canvasSize: size,
          density: appDensityFor(size),
          child: child,
        );
      },
    );
  }
}
