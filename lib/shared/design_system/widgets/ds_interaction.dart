import 'package:material_ui/material_ui.dart';

import '../theme/app_design_tokens.dart';
import '../theme/traework_theme.dart';

/// 同类动作共用状态优先级：禁用 > 按下 > 悬停；焦点与选中独立保留。
enum DsInteractionVariant { ghost, secondary, brand, text, danger }

/// 集中绘制交互底色和焦点边框，避免 InkWell 的反馈被不透明内容遮住。
class DsInteraction extends StatefulWidget {
  const DsInteraction({
    super.key,
    required this.child,
    this.onTap,
    this.onTapDown,
    this.onTapCancel,
    this.selected = false,
    this.selectionBorderOnly = false,
    this.variant = DsInteractionVariant.ghost,
    this.borderRadius = const BorderRadius.all(Radius.circular(6)),
    this.padding = EdgeInsets.zero,
    this.focusNode,
    this.semanticsButton,
    this.semanticsLabel,
    this.semanticsToggled,
    this.semanticsChecked,
    this.semanticsInMutuallyExclusiveGroup,
    this.explicitChildNodes = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final GestureTapDownCallback? onTapDown;
  final VoidCallback? onTapCancel;
  final bool selected;

  /// 选中时仅绘制边框，不改变底色和文字色。
  final bool selectionBorderOnly;
  final DsInteractionVariant variant;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final FocusNode? focusNode;
  final bool? semanticsButton;
  final String? semanticsLabel;
  final bool? semanticsToggled;
  final bool? semanticsChecked;
  final bool? semanticsInMutuallyExclusiveGroup;
  final bool explicitChildNodes;

  @override
  State<DsInteraction> createState() => _DsInteractionState();
}

class _DsInteractionState extends State<DsInteraction> {
  bool _hover = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final enabled = widget.onTap != null;
    final brand = widget.variant == DsInteractionVariant.brand;
    final danger = widget.variant == DsInteractionVariant.danger;
    final secondary = widget.variant == DsInteractionVariant.secondary;

    final foreground = !enabled
        ? tokens.textDisabled
        : brand
        ? tokens.accentFillFg
        : danger
        ? tokens.statusError
        : (widget.selected && !widget.selectionBorderOnly)
        ? tokens.accentPrimary
        : widget.variant == DsInteractionVariant.text
        ? tokens.accentPrimary
        : tokens.textPrimary;
    final base = brand
        ? (widget.selected ? tokens.accentFillPressed : tokens.accentFill)
        : widget.selected
        ? tokens.accentSubtle
        : danger
        ? tokens.statusErrorBg
        : secondary
        ? tokens.bgControl
        : Colors.transparent;
    final background = !enabled
        ? (brand || secondary || danger ? tokens.bgCanvas : Colors.transparent)
        : brand
        ? (_pressed
              ? tokens.accentFillPressed
              : _hover
              ? tokens.accentFillHover
              : base)
        : danger
        ? (_pressed
              ? tokens.statusError.withValues(alpha: 0.20)
              : _hover
              ? tokens.statusError.withValues(alpha: 0.14)
              : base)
        : widget.selected
        ? (_pressed
              ? tokens.accentPrimary.withValues(alpha: tokens.isDark ? 0.22 : 0.18)
              : base)
        : (_pressed
              ? tokens.bgActive
              : _hover
              ? tokens.bgHover
              : base);
    final border = enabled && _focused
        ? tokens.accentPrimary
        : enabled && widget.selected
        ? tokens.accentBorder
        : danger && enabled
        ? tokens.statusError.withValues(alpha: 0.45)
        : (secondary || danger) && !enabled
        ? tokens.borderSubtle
        : secondary
        ? (_hover || _pressed ? tokens.borderStrong : tokens.borderDefault)
        : Colors.transparent;
    // 固定语义容器边界，避免悬停/点击/焦点切换时与父级或 InkWell 内部节点动态合并触发 Windows AXTree 报错。
    return Semantics(
      container: true,
      explicitChildNodes: widget.explicitChildNodes,
      enabled: enabled,
      selected: widget.selected,
      button: widget.semanticsButton,
      label: widget.semanticsLabel,
      toggled: widget.semanticsToggled,
      checked: widget.semanticsChecked,
      inMutuallyExclusiveGroup: widget.semanticsInMutuallyExclusiveGroup,
      // 装饰不占布局尺寸，表格定宽列和紧凑按钮不会被边框挤窄。
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: widget.selected && widget.selectionBorderOnly
              ? Colors.transparent
              : background,
          borderRadius: widget.borderRadius,
          border: Border.all(color: border),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            focusNode: widget.focusNode,
            onTap: widget.onTap,
            onTapDown: enabled ? widget.onTapDown : null,
            onTapCancel: widget.onTapCancel,
            canRequestFocus: enabled,
            mouseCursor: enabled
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onHover: (value) => setState(() => _hover = value),
            onHighlightChanged: (value) => setState(() => _pressed = value),
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: widget.borderRadius,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            child: Padding(
              padding: widget.padding,
              child: IconTheme.merge(
                data: IconThemeData(color: foreground, size: 14),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: foreground),
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 表单布尔选择：整行与文字均可点击，键盘操作与禁用语义共用一处。
class DsSwitch extends StatelessWidget {
  const DsSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.label,
    this.description,
  });
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;
  final String? description;

  @override
  Widget build(BuildContext context) => DsInteraction(
    semanticsToggled: value,
    onTap: onChanged == null ? null : () => onChanged!(!value),
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 36,
          height: 20,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: onChanged == null
                ? Theme.of(context).colorScheme.surfaceContainerHighest
                : value
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline,
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 120),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.all(2),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: onChanged == null
                    ? Theme.of(context).colorScheme.surfaceContainer
                    : Theme.of(context).colorScheme.onPrimary,
              ),
            ),
          ),
        ),
        if (label != null) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label!),
                if (description != null)
                  Text(
                    description!,
                    style: const TextStyle(
                      fontSize: TraeWorkFontSizes.bodySm,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}

class DsRadioChoice extends StatelessWidget {
  const DsRadioChoice({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => DsInteraction(
    semanticsChecked: selected,
    semanticsInMutuallyExclusiveGroup: true,
    onTap: onTap,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_off,
          color: onTap == null
              ? Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.38)
              : selected
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    ),
  );
}

/// 色点共用选中标记、命中区域和焦点反馈。
class DsColorSwatch extends StatelessWidget {
  const DsColorSwatch({
    super.key,
    required this.argb,
    required this.selected,
    this.onTap,
  });
  final int argb;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => DsInteraction(
    semanticsLabel:
        '颜色 #${(argb & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}',
    semanticsButton: true,
    selected: selected,
    onTap: onTap,
    padding: const EdgeInsets.all(2),
    child: Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: Color(argb),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: context.tokens.borderDefault),
        ),
        child: selected
            ? Center(
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: context.tokens.accentFg, width: 2),
                  ),
                ),
              )
            : null,
      ),
    ),
  );
}
