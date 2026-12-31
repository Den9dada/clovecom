/// Fluent 2 按钮组件族（取代 `DsButton` 与 `DesktopAction`）。
library;

import 'package:flutter/widgets.dart';

import '../../l10n/l10n.dart';
import '../theme/fluent_tokens.dart';
import 'fluent_controls.dart';
import 'fluent_interaction.dart';
import 'fluent_tooltip.dart';

/// 按钮语义层级。
enum FluentButtonVariant { accent, standard, subtle, hyperlink, danger }

/// 按钮尺寸档位。
enum FluentButtonSize { sm, md, lg }

/// 统一 Fluent 2 按钮（含纯图标构造 [FluentButton.icon]）。
class FluentButton extends StatelessWidget {
  const FluentButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.variant = FluentButtonVariant.standard,
    this.size = FluentButtonSize.md,
    this.active = false,
    this.expand = false,
    this.tooltip,
    this.busy = false,
    this.focusNode,
  }) : _iconOnly = false;

  const FluentButton.icon({
    super.key,
    required this.icon,
    this.label = '',
    this.onPressed,
    this.variant = FluentButtonVariant.subtle,
    this.size = FluentButtonSize.md,
    this.active = false,
    this.expand = false,
    this.tooltip,
    this.busy = false,
    this.focusNode,
  }) : _iconOnly = true;

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final FluentButtonVariant variant;
  final FluentButtonSize size;
  final bool active;
  final bool expand;
  final String? tooltip;
  final bool busy;
  final FocusNode? focusNode;
  final bool _iconOnly;

  @override
  Widget build(BuildContext context) {
    final height = switch (size) {
      FluentButtonSize.sm => FluentControlHeight.sm,
      FluentButtonSize.md => FluentControlHeight.md,
      FluentButtonSize.lg => FluentControlHeight.lg,
    };
    final horizontalPadding = _iconOnly
        ? 0.0
        : switch (size) {
            FluentButtonSize.sm => FluentSpacing.s8,
            FluentButtonSize.md => FluentSpacing.s12,
            FluentButtonSize.lg => FluentSpacing.s16,
          };
    final fontSize = size == FluentButtonSize.sm
        ? FluentFontSizes.bodySm
        : FluentFontSizes.bodyMd;
    final iconSize = size == FluentButtonSize.sm ? 13.0 : 14.0;

    Widget button = SizedBox(
      height: height,
      width: expand
          ? double.infinity
          : _iconOnly
          ? height
          : null,
      child: FluentInteraction(
        focusNode: focusNode,
        semanticsButton: true,
        semanticsLabel: _iconOnly ? (tooltip ?? label) : null,
        onTap: busy ? null : onPressed,
        selected: active,
        variant: FluentInteractionVariant.values.byName(variant.name),
        borderRadius: FluentRadius.controlBorder,
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: Center(
          widthFactor: expand ? null : 1,
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                const FluentProgressRing(size: 12, strokeWidth: 1.5)
              else if (icon != null)
                Icon(icon, size: iconSize),
              if (!_iconOnly && label.isNotEmpty) ...[
                if (busy || icon != null) const SizedBox(width: 6),
                Text(
                  label,
                  style: fluentText(size: fontSize, weight: FontWeight.w500),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final hint =
        tooltip ??
        (busy && label.isNotEmpty
            ? (AppL10n.isZh ? '$label：正在处理' : '$label: Processing')
            : (_iconOnly && label.isNotEmpty ? label : null));
    if (hint != null && hint.isNotEmpty) {
      button = FluentTooltip(message: hint, child: button);
    }
    return button;
  }
}

/// 语义化动作按钮别名（替换 `DesktopAction`）。
class FluentAction extends StatelessWidget {
  const FluentAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = FluentButtonVariant.standard,
    this.inline = false,
    this.busy = false,
    this.selected = false,
  }) : _iconOnly = false;

  const FluentAction.icon({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.variant = FluentButtonVariant.subtle,
    this.inline = false,
    this.busy = false,
    this.selected = false,
  }) : _iconOnly = true;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final FluentButtonVariant variant;
  final bool inline;
  final bool busy;
  final bool selected;
  final bool _iconOnly;

  @override
  Widget build(BuildContext context) => _iconOnly
      ? FluentButton.icon(
          icon: icon,
          label: label,
          tooltip: busy
              ? (AppL10n.isZh ? '$label：正在处理' : '$label: Processing')
              : label,
          onPressed: onPressed,
          variant: variant,
          size: inline ? FluentButtonSize.sm : FluentButtonSize.md,
          active: selected,
          busy: busy,
        )
      : FluentButton(
          label: label,
          icon: icon,
          tooltip: busy
              ? (AppL10n.isZh ? '$label：正在处理' : '$label: Processing')
              : label,
          onPressed: onPressed,
          variant: variant,
          size: inline ? FluentButtonSize.sm : FluentButtonSize.md,
          active: selected,
          busy: busy,
        );
}
