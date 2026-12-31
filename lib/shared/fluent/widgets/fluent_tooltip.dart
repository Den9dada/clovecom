/// Fluent 2 悬浮提示（基于 Flutter 3.50.1 纯 `widgets.dart` 的 [RawTooltip]）。
library;

import 'package:flutter/widgets.dart';

import '../theme/fluent_theme.dart';
import '../theme/fluent_tokens.dart';

/// 轻量 Fluent 2 工具提示。
///
/// 默认 `excludeFromSemantics: true`，避免在 Windows 桌面无障碍树中与按钮标签重复或触发合并报错。
class FluentTooltip extends StatelessWidget {
  const FluentTooltip({
    super.key,
    required this.message,
    required this.child,
    this.waitDuration = const Duration(milliseconds: 500),
    this.excludeFromSemantics = true,
    this.preferBelow = true,
    this.verticalOffset = 18,
  });

  final String message;
  final Widget child;
  final Duration waitDuration;
  final bool excludeFromSemantics;
  final bool preferBelow;
  final double verticalOffset;

  @override
  Widget build(BuildContext context) {
    if (message.isEmpty) return child;
    final tokens = context.fluentTokens;
    final tooltip = RawTooltip(
      semanticsTooltip: excludeFromSemantics ? null : message,
      hoverDelay: waitDuration,
      animationStyle: const AnimationStyle(
        curve: Curves.easeOutCubic,
        duration: Duration(milliseconds: 110),
        reverseDuration: Duration(milliseconds: 70),
      ),
      positionDelegate: (pos) => _positionBelowOrAbove(
        pos,
        preferBelow: preferBelow,
        verticalOffset: verticalOffset,
      ),
      tooltipBuilder: (context, animation) => FadeTransition(
        opacity: animation,
        child: IgnorePointer(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: tokens.bgElevated,
              borderRadius: FluentRadius.controlBorder,
              border: Border.all(color: tokens.surfaceStrokeFlyout),
              boxShadow: tokens.shadowsOrNull([
                BoxShadow(
                  color: tokens.shadowColor,
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ]),
            ),
            child: Text(
              message,
              style: fluentText(
                size: FluentFontSizes.bodySm,
                color: tokens.textPrimary,
              ),
            ),
          ),
        ),
      ),
      child: child,
    );
    // RawTooltip 的浮层通过 OverlayPortal 标识查找语义父节点。
    // 一行内多个提示合并时只会保留首个标识，Windows AXTree 会拒绝其余浮层。
    return Semantics(container: true, child: tooltip);
  }

  static Offset _positionBelowOrAbove(
    TooltipPositionContext ctx, {
    required bool preferBelow,
    required double verticalOffset,
  }) {
    final halfW = ctx.tooltipSize.width / 2;
    final maxX = (ctx.overlaySize.width - ctx.tooltipSize.width - 6).clamp(
      6.0,
      double.infinity,
    );
    final x = (ctx.target.dx - halfW).clamp(6.0, maxX);
    final belowY = ctx.target.dy + ctx.targetSize.height / 2 + 6;
    final aboveY =
        ctx.target.dy - ctx.targetSize.height / 2 - ctx.tooltipSize.height - 6;
    final fitsBelow =
        belowY + ctx.tooltipSize.height <= ctx.overlaySize.height - 6;
    final fitsAbove = aboveY >= 6;
    if (preferBelow) {
      return Offset(x, fitsBelow || !fitsAbove ? belowY : aboveY);
    }
    return Offset(x, fitsAbove || !fitsBelow ? aboveY : belowY);
  }
}
