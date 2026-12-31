import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';

/// 通信会话共享悬浮查找条（调试模式与终端模式共用）。
class SessionSearchBar extends StatelessWidget {
  const SessionSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hintText,
    required this.counterText,
    required this.onChanged,
    required this.onSubmitted,
    required this.onPrevious,
    required this.onNext,
    required this.onClose,
    this.canStep = true,
    this.previousTooltip,
    this.nextTooltip,
    this.inputWidth = 176,
    this.filters = const [],
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hintText;
  final String counterText;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onClose;
  final bool canStep;
  final String? previousTooltip;
  final String? nextTooltip;
  final double inputWidth;
  final List<Widget> filters;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgElevated,
        borderRadius: FluentRadius.overlayBorder,
        border: Border.all(color: tokens.surfaceStrokeFlyout),
        boxShadow: tokens.shadowsOrNull([
          BoxShadow(
            color: tokens.shadowColor,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ]),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: inputWidth,
              child: FluentTextBox(
                controller: controller,
                focusNode: focusNode,
                height: 26,
                placeholder: hintText,
                fontSize: FluentFontSizes.bodyMd,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                onChanged: onChanged,
                onSubmitted: onSubmitted,
              ),
            ),
            if (filters.isNotEmpty) ...[const SizedBox(width: 4), ...filters],
            const SizedBox(width: 6),
            Text(
              counterText,
              style: fluentText(
                size: FluentFontSizes.bodySm,
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(width: 2),
            FluentButton.icon(
              tooltip: previousTooltip ?? context.l10n.editorPrevMatch,
              size: FluentButtonSize.sm,
              onPressed: canStep ? onPrevious : null,
              icon: FluentAppIcons.chevronUp,
            ),
            FluentButton.icon(
              tooltip: nextTooltip ?? context.l10n.editorNextMatch,
              size: FluentButtonSize.sm,
              onPressed: canStep ? onNext : null,
              icon: FluentAppIcons.chevronDown,
            ),
            FluentButton.icon(
              tooltip: context.l10n.commSearchCloseTooltip,
              size: FluentButtonSize.sm,
              onPressed: onClose,
              icon: FluentAppIcons.close,
            ),
          ],
        ),
      ),
    );
  }
}
