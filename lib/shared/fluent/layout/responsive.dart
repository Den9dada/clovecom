/// 响应式布局契约：窗口尺寸阈值与布局密度断点的唯一事实来源。
library;

import 'package:flutter/widgets.dart';

/// 应用窗口尺寸与布局阈值常量（逻辑像素）。
abstract final class AppWindowMetrics {
  static const Size minimumSize = Size(1120, 640);
  static const Size preferredSize = Size(1440, 900);
  static const double navMinWidth = 168;
  static const double navWidth = navMinWidth;
  static const double navMaxWidth = 360;
  static const double navCollapseOvershoot = navMinWidth;
}

/// 布局密度档位。
enum AppLayoutDensity { compact, regular, expanded }

AppLayoutDensity appDensityFor(Size size) {
  if (size.width < 1280 || size.height < 720) return AppLayoutDensity.compact;
  if (size.width >= 1600) return AppLayoutDensity.expanded;
  return AppLayoutDensity.regular;
}

enum ResponsiveAspect { density, canvasSize }

/// 窗口尺寸与布局密度分别通知其订阅者。
class Responsive extends InheritedModel<ResponsiveAspect> {
  const Responsive({
    super.key,
    required this.canvasSize,
    required this.density,
    required super.child,
  });

  final Size canvasSize;
  final AppLayoutDensity density;

  static AppLayoutDensity densityOf(BuildContext context) {
    final scoped = InheritedModel.inheritFrom<Responsive>(
      context,
      aspect: ResponsiveAspect.density,
    );
    if (scoped != null) return scoped.density;
    final size = MediaQuery.maybeSizeOf(context);
    return size == null ? AppLayoutDensity.regular : appDensityFor(size);
  }

  static Size sizeOf(BuildContext context) =>
      InheritedModel.inheritFrom<Responsive>(
        context,
        aspect: ResponsiveAspect.canvasSize,
      )?.canvasSize ??
      MediaQuery.sizeOf(context);

  @override
  bool updateShouldNotify(Responsive oldWidget) =>
      oldWidget.density != density || oldWidget.canvasSize != canvasSize;

  @override
  bool updateShouldNotifyDependent(
    Responsive oldWidget,
    Set<ResponsiveAspect> dependencies,
  ) =>
      (dependencies.contains(ResponsiveAspect.density) &&
          oldWidget.density != density) ||
      (dependencies.contains(ResponsiveAspect.canvasSize) &&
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
        final Size size;
        if (constraints.maxWidth.isFinite && constraints.maxHeight.isFinite) {
          size = Size(constraints.maxWidth, constraints.maxHeight);
        } else {
          final fallback = MediaQuery.sizeOf(context);
          size = Size(
            constraints.maxWidth.isFinite
                ? constraints.maxWidth
                : fallback.width,
            constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : fallback.height,
          );
        }
        return Responsive(
          canvasSize: size,
          density: appDensityFor(size),
          child: child,
        );
      },
    );
  }
}
