import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';

const Color _kTransparent = Color(0x00000000);

/// 快捷指令紧凑复选框（纯 Fluent 2 风格）。
class QuickCommandCheckbox extends StatelessWidget {
  const QuickCommandCheckbox({
    super.key,
    required this.checked,
    this.indeterminate = false,
    required this.onChanged,
  });

  final bool checked;
  final bool indeterminate;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final active = checked || indeterminate;
    final enabled = onChanged != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          width: 14,
          height: 14,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? (enabled ? tokens.accentFill : tokens.textDisabled)
                : _kTransparent,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: !enabled
                  ? tokens.borderSubtle.withValues(alpha: 0.7)
                  : (active ? tokens.accentFill : tokens.borderStrong),
              width: 1.2,
            ),
          ),
          child: checked
              ? Icon(
                  FluentAppIcons.check,
                  size: 10.5,
                  color: enabled ? tokens.accentFillFg : tokens.bgPanel,
                )
              : indeterminate
              ? Icon(
                  FluentAppIcons.remove,
                  size: 10.5,
                  color: enabled ? tokens.accentFillFg : tokens.bgPanel,
                )
              : null,
        ),
      ),
    );
  }
}
