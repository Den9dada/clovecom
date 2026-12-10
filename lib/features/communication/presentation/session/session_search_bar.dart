import '../../../../shared/design_system/theme/app_design_tokens.dart';

import 'package:material_ui/material_ui.dart';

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
    this.previousTooltip = '上一处',
    this.nextTooltip = '下一处',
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
  final String previousTooltip;
  final String nextTooltip;
  final double inputWidth;
  final List<Widget> filters;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(8),
      color: colors.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: inputWidth,
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                style: const TextStyle(fontSize: TraeWorkFontSizes.bodyMd),
                decoration: InputDecoration(
                  hintText: hintText,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                ),
                onChanged: onChanged,
                onSubmitted: onSubmitted,
              ),
            ),
            if (filters.isNotEmpty) ...[const SizedBox(width: 4), ...filters],
            const SizedBox(width: 6),
            Text(
              counterText,
              style: TextStyle(
                fontSize: TraeWorkFontSizes.bodySm,
                color: colors.onSurfaceVariant,
              ),
            ),
            IconButton(
              tooltip: previousTooltip,
              onPressed: canStep ? onPrevious : null,
              icon: const Icon(Icons.keyboard_arrow_up, size: 16),
            ),
            IconButton(
              tooltip: nextTooltip,
              onPressed: canStep ? onNext : null,
              icon: const Icon(Icons.keyboard_arrow_down, size: 16),
            ),
            IconButton(
              tooltip: '关闭查找',
              onPressed: onClose,
              icon: const Icon(Icons.close, size: 15),
            ),
          ],
        ),
      ),
    );
  }
}
