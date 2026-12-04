import 'package:material_ui/material_ui.dart';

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
    final colors = Theme.of(context).colorScheme;
    final active = checked || indeterminate;
    return InkWell(
      onTap: onChanged,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        width: 14,
        height: 14,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? colors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(
            color: onChanged == null
                ? colors.outlineVariant.withValues(alpha: 0.5)
                : (active ? colors.primary : colors.outline),
            width: 1.2,
          ),
        ),
        child: checked
            ? Icon(Icons.check, size: 10.5, color: colors.onPrimary)
            : indeterminate
            ? Icon(Icons.remove, size: 10.5, color: colors.onPrimary)
            : null,
      ),
    );
  }
}

/// 指令类型微标：T（ASCII）/ H（十六进制）/ F（文件）。
