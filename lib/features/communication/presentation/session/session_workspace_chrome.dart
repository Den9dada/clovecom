import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../application/session_layout.dart';

const Color _kTransparent = Color(0x00000000);

/// 会话标签栏底背景与 1px 底部基准分割线绘制器。
class SessionTabBarBottomLinePainter extends CustomPainter {
  const SessionTabBarBottomLinePainter({
    required this.backgroundColor,
    required this.borderColor,
  });

  final Color backgroundColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = backgroundColor
        ..isAntiAlias = false,
    );
    final linePaint = Paint()
      ..color = borderColor
      ..strokeWidth = 1;
    final y = size.height - 0.5;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
  }

  @override
  bool shouldRepaint(SessionTabBarBottomLinePainter oldDelegate) =>
      backgroundColor != oldDelegate.backgroundColor ||
      borderColor != oldDelegate.borderColor;
}

/// Win11 风格激活标签页带内凹底脚的外轮廓与填充绘制器。
class Win11ActiveTabPainter extends CustomPainter {
  const Win11ActiveTabPainter({
    required this.fillColor,
    required this.borderColor,
    required this.topGap,
    required this.leftTopRadius,
    required this.rightTopRadius,
    required this.leftFootRadius,
    required this.rightFootRadius,
  });

  final Color fillColor;
  final Color borderColor;
  final double topGap;
  final double leftTopRadius;
  final double rightTopRadius;
  final double leftFootRadius;
  final double rightFootRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final lf = leftFootRadius;
    final rf = rightFootRadius;
    final lr = leftTopRadius;
    final rr = rightTopRadius;
    final top = topGap;
    final bottom = h;

    // 完整填充路径（贴紧底边以自然遮盖顶栏底部的 1px 分割线）
    final fillPath = Path()
      ..moveTo(0, bottom)
      ..quadraticBezierTo(lf, bottom, lf, bottom - lf)
      ..lineTo(lf, top + lr)
      ..quadraticBezierTo(lf, top, lf + lr, top)
      ..lineTo(w - rf - rr, top)
      ..quadraticBezierTo(w - rf, top, w - rf, top + rr)
      ..lineTo(w - rf, bottom - rf)
      ..quadraticBezierTo(w - rf, bottom, w, bottom)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );

    // 开放底边的 1px 外轮廓描边（对齐底栏 0.5px 水平分割线）
    final strokeBottom = bottom - 0.5;
    final strokePath = Path()
      ..moveTo(0, strokeBottom)
      ..quadraticBezierTo(lf - 0.5, strokeBottom, lf - 0.5, strokeBottom - lf)
      ..lineTo(lf - 0.5, top + lr)
      ..quadraticBezierTo(lf - 0.5, top + 0.5, lf + lr, top + 0.5)
      ..lineTo(w - rf - rr, top + 0.5)
      ..quadraticBezierTo(w - rf + 0.5, top + 0.5, w - rf + 0.5, top + rr)
      ..lineTo(w - rf + 0.5, strokeBottom - rf)
      ..quadraticBezierTo(w - rf + 0.5, strokeBottom, w, strokeBottom);

    canvas.drawPath(
      strokePath,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(Win11ActiveTabPainter oldDelegate) =>
      fillColor != oldDelegate.fillColor ||
      borderColor != oldDelegate.borderColor ||
      topGap != oldDelegate.topGap ||
      leftTopRadius != oldDelegate.leftTopRadius ||
      rightTopRadius != oldDelegate.rightTopRadius ||
      leftFootRadius != oldDelegate.leftFootRadius ||
      rightFootRadius != oldDelegate.rightFootRadius;
}

/// 单个通信会话标签条项（激活态 Win11 轮廓 + 非激活态悬浮胶囊 + 右侧分隔线）。
class SessionTabStripItem extends StatefulWidget {
  const SessionTabStripItem({
    super.key,
    required this.stripeKey,
    required this.active,
    required this.flushLeft,
    required this.showTrailingDivider,
    required this.onTap,
    this.onSecondaryTapUp,
    required this.child,
  });

  final Key stripeKey;
  final bool active;
  final bool flushLeft;
  final bool showTrailingDivider;
  final VoidCallback onTap;
  final GestureTapUpCallback? onSecondaryTapUp;
  final Widget child;

  @override
  State<SessionTabStripItem> createState() => _SessionTabStripItemState();
}

class _SessionTabStripItemState extends State<SessionTabStripItem> {
  static const double _kTopGap = 4;
  static const double _kTopRadius = 7;
  static const double _kFirstLeftTopRadius = 6;
  static const double _kFootRadius = 6;
  static const double _kFirstLeftFootRadius = 4;

  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final leftFoot = widget.flushLeft ? _kFirstLeftFootRadius : _kFootRadius;
    const rightFoot = _kFootRadius;
    final inactiveBg = _pressed
        ? tokens.bgActive
        : _hovered
        ? tokens.bgHover
        : _kTransparent;

    // 激活态与未激活态使用完全一致的内容内边距，切换时图标与文本零移位。
    final paddedChild = Padding(
      padding: EdgeInsets.fromLTRB(leftFoot + 10, _kTopGap, rightFoot + 4, 0),
      child: Center(widthFactor: 1.0, child: widget.child),
    );

    final content = Stack(
      alignment: Alignment.center,
      children: [
        if (widget.active)
          Positioned.fill(
            child: CustomPaint(
              key: widget.stripeKey,
              painter: Win11ActiveTabPainter(
                fillColor: tokens.tabFill,
                borderColor: tokens.tabEdge,
                topGap: _kTopGap,
                leftTopRadius: widget.flushLeft
                    ? _kFirstLeftTopRadius
                    : _kTopRadius,
                rightTopRadius: _kTopRadius,
                leftFootRadius: leftFoot,
                rightFootRadius: rightFoot,
              ),
            ),
          )
        else ...[
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.fromLTRB(leftFoot, _kTopGap, rightFoot, 4),
              child: DecoratedBox(
                key: widget.stripeKey,
                decoration: BoxDecoration(
                  color: inactiveBg,
                  borderRadius: FluentRadius.mdBorder,
                ),
              ),
            ),
          ),
          if (widget.showTrailingDivider)
            Positioned(
              right: 0,
              top: _kTopGap + 8,
              bottom: 10,
              width: 1,
              child: ColoredBox(color: tokens.borderSubtle),
            ),
        ],
        paddedChild,
      ],
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        onSecondaryTapUp: widget.onSecondaryTapUp,
        child: content,
      ),
    );
  }
}

/// 拖拽会话标签悬停在目标会话组上时的预测落点半区/全区高亮浮层。
class SessionDropPreviewOverlay extends StatelessWidget {
  const SessionDropPreviewOverlay({
    super.key,
    required this.drop,
    required this.previewRect,
  });

  final SessionDrop drop;
  final Rect previewRect;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final (icon, label) = switch (drop) {
      SessionDrop.left => (FluentAppIcons.arrowLeft, l10n.commDropSplitLeft),
      SessionDrop.right => (FluentAppIcons.arrowRight, l10n.commDropSplitRight),
      SessionDrop.top => (FluentAppIcons.arrowUp, l10n.commDropSplitTop),
      SessionDrop.bottom => (
        FluentAppIcons.arrowDown,
        l10n.commDropSplitBottom,
      ),
      SessionDrop.tabs => (FluentAppIcons.layers, l10n.commDropMergeTabs),
    };
    final showBadge = previewRect.width >= 104 && previewRect.height >= 44;

    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedPositioned(
            key: const ValueKey('session-drop-preview-frame'),
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOutCubic,
            left: previewRect.left,
            top: previewRect.top,
            width: previewRect.width,
            height: previewRect.height,
            child: DecoratedBox(
              key: ValueKey('session-drop-preview-${drop.name}'),
              decoration: BoxDecoration(
                color: tokens.accentPrimary.withValues(
                  alpha: tokens.isDark ? 0.18 : 0.12,
                ),
                borderRadius: FluentRadius.mdBorder,
                border: Border.all(color: tokens.accentPrimary, width: 2),
              ),
              child: showBadge
                  ? Center(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: tokens.bgElevated.withValues(alpha: 0.94),
                          borderRadius: FluentRadius.controlBorder,
                          border: Border.all(color: tokens.accentBorder),
                          boxShadow: tokens.shadowsOrNull([
                            BoxShadow(
                              color: tokens.shadowColor,
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icon, size: 14, color: tokens.accentPrimary),
                              const SizedBox(width: 6),
                              Text(
                                label,
                                style: fluentText(
                                  size: FluentFontSizes.bodySm,
                                  weight: FontWeight.w600,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}
