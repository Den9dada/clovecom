import 'package:flutter/widgets.dart';

import '../theme/fluent_theme.dart';

/// 横向或纵向调整相邻区域，双击恢复该分隔处的默认尺寸。
class ResizableDivider extends StatelessWidget {
  const ResizableDivider({
    super.key,
    required this.axis,
    required this.label,
    required this.onResize,
    required this.onReset,
    this.onResizeEnd,
    this.onResizeCancel,
    this.thickness = 6,
  });

  final Axis axis;
  final String label;
  final ValueChanged<double> onResize;
  final VoidCallback onReset;
  final VoidCallback? onResizeEnd;
  final VoidCallback? onResizeCancel;
  final double thickness;

  @override
  Widget build(BuildContext context) {
    final horizontal = axis == Axis.horizontal;
    final color = context.fluentTokens.borderSubtle;
    return MouseRegion(
      cursor: horizontal
          ? SystemMouseCursors.resizeLeftRight
          : SystemMouseCursors.resizeUpDown,
      child: Semantics(
        container: true,
        label: label,
        onTap: onReset,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onDoubleTap: onReset,
          onHorizontalDragUpdate: horizontal
              ? (event) => onResize(event.delta.dx)
              : null,
          onVerticalDragUpdate: horizontal
              ? null
              : (event) => onResize(event.delta.dy),
          onHorizontalDragEnd: horizontal ? (_) => onResizeEnd?.call() : null,
          onVerticalDragEnd: horizontal ? null : (_) => onResizeEnd?.call(),
          onHorizontalDragCancel: horizontal
              ? (onResizeCancel ?? onResizeEnd)
              : null,
          onVerticalDragCancel: horizontal
              ? null
              : (onResizeCancel ?? onResizeEnd),
          child: SizedBox(
            width: horizontal ? thickness : double.infinity,
            height: horizontal ? double.infinity : thickness,
            child: Center(
              child: ColoredBox(
                color: color,
                child: SizedBox(
                  width: horizontal ? 1 : double.infinity,
                  height: horizontal ? double.infinity : 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
