import 'package:flutter/widgets.dart';

/// Impeller 的抗锯齿矩形描边会处理整个包围盒。大视窗只绘制四个互不重叠的窄条，
/// 保留非整数缩放下的边缘平滑和半透明颜色。
class RectangularBorderPainter extends CustomPainter {
  const RectangularBorderPainter({required this.color, this.width = 1})
    : assert(width > 0);

  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()..color = color;
    if (size.shortestSide <= width * 2) {
      canvas.drawRect(Offset.zero & size, paint);
      return;
    }
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Rect.fromLTRB(0, 0, w, width), paint);
    canvas.drawRect(Rect.fromLTRB(0, h - width, w, h), paint);
    canvas.drawRect(Rect.fromLTRB(0, width, width, h - width), paint);
    canvas.drawRect(Rect.fromLTRB(w - width, width, w, h - width), paint);
  }

  @override
  bool shouldRepaint(RectangularBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.width != width;
}
