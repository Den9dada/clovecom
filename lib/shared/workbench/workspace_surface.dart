import 'package:flutter/widgets.dart';

/// 只在直接共享同一块底色的工作区和面板使用。不同色或半透明区域仍单独绘制。
class WorkspaceSurface extends InheritedWidget {
  WorkspaceSurface({
    super.key,
    required this.color,
    bool paintedByWindow = false,
    required Widget child,
  }) : super(
         child: ColoredBox(
           color: paintedByWindow ? const Color(0x00000000) : color,
           isAntiAlias: false,
           child: child,
         ),
       );

  final Color color;

  /// 保留原有的组件层级和命中区域，切换配色时滚动、焦点和选择状态不会丢失。
  static Color fill(BuildContext context, Color color) {
    final surface = context
        .dependOnInheritedWidgetOfExactType<WorkspaceSurface>();
    return color.a == 1 && surface?.color == color
        ? const Color(0x00000000)
        : color;
  }

  @override
  bool updateShouldNotify(WorkspaceSurface oldWidget) =>
      color != oldWidget.color;
}
