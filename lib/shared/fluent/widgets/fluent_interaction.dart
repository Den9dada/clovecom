/// Fluent 2 交互原语（纯 `flutter/widgets.dart`，零 `Material`/`InkWell` 依赖）。
///
/// 使用 `FocusableActionDetector` + `GestureDetector` + 固定 `Semantics(container: true)`，
/// 彻底规避 Windows `ui::AXTree` 在悬停/焦点动态合并语义节点时的异常。
library;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/fluent_theme.dart';
import '../theme/fluent_tokens.dart';

const Color _kTransparent = Color(0x00000000);

/// Fluent 2 控件通用绘制装饰（单次 `Canvas` 绘制背景、描边与底部斜角/焦点强调条，零 `ClipRRect` 开销）。
class FluentControlDecoration extends Decoration {
  const FluentControlDecoration({
    required this.color,
    this.borderRadius = FluentRadius.controlBorder,
    this.borderColor,
    this.borderWidth = 1.0,
    this.bottomAccentColor,
    this.bottomAccentThickness = 1.0,
  });

  final Color color;
  final BorderRadius borderRadius;
  final Color? borderColor;
  final double borderWidth;
  final Color? bottomAccentColor;
  final double bottomAccentThickness;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _FluentControlDecorationPainter(this);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FluentControlDecoration &&
          other.color == color &&
          other.borderRadius == borderRadius &&
          other.borderColor == borderColor &&
          other.borderWidth == borderWidth &&
          other.bottomAccentColor == bottomAccentColor &&
          other.bottomAccentThickness == bottomAccentThickness;

  @override
  int get hashCode => Object.hash(
    color,
    borderRadius,
    borderColor,
    borderWidth,
    bottomAccentColor,
    bottomAccentThickness,
  );
}

class _FluentControlDecorationPainter extends BoxPainter {
  _FluentControlDecorationPainter(this.decoration);

  final FluentControlDecoration decoration;

  final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  final Paint _strokePaint = Paint()..style = PaintingStyle.stroke;
  final Paint _accentPaint = Paint()..style = PaintingStyle.fill;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.isEmpty) return;
    final rect = offset & size;
    final rrect = decoration.borderRadius.toRRect(rect);

    if (decoration.color.a > 0) {
      _fillPaint.color = decoration.color;
      canvas.drawRRect(rrect, _fillPaint);
    }

    final borderColor = decoration.borderColor;
    if (borderColor != null && borderColor.a > 0 && decoration.borderWidth > 0) {
      _strokePaint
        ..color = borderColor
        ..strokeWidth = decoration.borderWidth;
      final inset = decoration.borderWidth / 2;
      canvas.drawRRect(rrect.deflate(inset), _strokePaint);
    }

    final accentColor = decoration.bottomAccentColor;
    final accentH = decoration.bottomAccentThickness;
    if (accentColor != null && accentColor.a > 0 && accentH > 0) {
      // 在圆角底边内缩绘制斜角/焦点强调条，完全避免为 1~2px 底线引入 ClipRRect 裁剪通道。
      final leftInset = decoration.borderRadius.bottomLeft.x.clamp(
        0.0,
        size.width / 2,
      );
      final rightInset = decoration.borderRadius.bottomRight.x.clamp(
        0.0,
        size.width / 2,
      );
      final barLeft = rect.left + (leftInset > 1 ? leftInset * 0.5 : 0);
      final barRight = rect.right - (rightInset > 1 ? rightInset * 0.5 : 0);
      if (barRight > barLeft) {
        _accentPaint.color = accentColor;
        final barRect = Rect.fromLTRB(
          barLeft,
          rect.bottom - accentH,
          barRight,
          rect.bottom,
        );
        final r = Radius.circular(accentH / 2);
        canvas.drawRRect(
          RRect.fromRectAndCorners(barRect, bottomLeft: r, bottomRight: r),
          _accentPaint,
        );
      }
    }
  }
}

/// Fluent 2 交互外观变体。
enum FluentInteractionVariant { subtle, standard, accent, hyperlink, danger }

/// 统一绘制 Fluent 2 悬停、按下、禁用、选中、焦点环与斜角描边。
class FluentInteraction extends StatefulWidget {
  const FluentInteraction({
    super.key,
    required this.child,
    this.onTap,
    this.onTapDown,
    this.onTapCancel,
    this.onSecondaryTapUp,
    this.selected = false,
    this.selectionBorderOnly = false,
    this.variant = FluentInteractionVariant.subtle,
    this.borderRadius = FluentRadius.controlBorder,
    this.padding = EdgeInsets.zero,
    this.focusNode,
    this.autofocus = false,
    this.canRequestFocus = true,
    this.mouseCursor,
    this.semanticsButton,
    this.semanticsLabel,
    this.semanticsToggled,
    this.semanticsChecked,
    this.semanticsInMutuallyExclusiveGroup,
    this.explicitChildNodes = false,
    this.showBorder = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final GestureTapDownCallback? onTapDown;
  final VoidCallback? onTapCancel;
  final GestureTapUpCallback? onSecondaryTapUp;
  final bool selected;
  final bool selectionBorderOnly;
  final FluentInteractionVariant variant;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool canRequestFocus;
  final MouseCursor? mouseCursor;
  final bool? semanticsButton;
  final String? semanticsLabel;
  final bool? semanticsToggled;
  final bool? semanticsChecked;
  final bool? semanticsInMutuallyExclusiveGroup;
  final bool explicitChildNodes;
  final bool showBorder;

  @override
  State<FluentInteraction> createState() => _FluentInteractionState();
}

class _FluentInteractionState extends State<FluentInteraction> {
  static const Map<ShortcutActivator, Intent> _kShortcuts =
      <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      };

  late final Map<Type, Action<Intent>> _actions = <Type, Action<Intent>>{
    ActivateIntent: CallbackAction<ActivateIntent>(
      onInvoke: (_) {
        _handleActivate();
        return null;
      },
    ),
  };

  bool _hover = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  void didUpdateWidget(covariant FluentInteraction oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onTap == null && (_hover || _pressed || _focused)) {
      _hover = false;
      _pressed = false;
      _focused = false;
    }
  }

  void _handleActivate() {
    if (widget.onTap != null) widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final enabled = widget.onTap != null;
    final accent = widget.variant == FluentInteractionVariant.accent;
    final danger = widget.variant == FluentInteractionVariant.danger;
    final standard = widget.variant == FluentInteractionVariant.standard;
    final hyperlink = widget.variant == FluentInteractionVariant.hyperlink;

    final foreground = !enabled
        ? tokens.textDisabled
        : accent
        ? tokens.accentFillFg
        : danger
        ? tokens.statusError
        : (widget.selected && !widget.selectionBorderOnly)
        ? tokens.accentPrimary
        : hyperlink
        ? tokens.accentPrimary
        : tokens.textPrimary;

    final baseBg = accent
        ? (widget.selected ? tokens.accentFillPressed : tokens.accentFill)
        : widget.selected
        ? tokens.accentSubtle
        : danger
        ? tokens.statusErrorBg
        : standard
        ? tokens.controlFillDefault
        : _kTransparent;

    final background = !enabled
        ? (accent || standard || danger
              ? tokens.controlFillDisabled
              : _kTransparent)
        : accent
        ? (_pressed
              ? tokens.accentFillPressed
              : _hover
              ? tokens.accentFillHover
              : baseBg)
        : danger
        ? (_pressed
              ? tokens.statusError.withValues(alpha: 0.20)
              : _hover
              ? tokens.statusError.withValues(alpha: 0.14)
              : baseBg)
        : widget.selected
        ? (_pressed
              ? tokens.accentPrimary.withValues(alpha: tokens.isDark ? 0.26 : 0.22)
              : _hover
              ? tokens.accentPrimary.withValues(alpha: tokens.isDark ? 0.20 : 0.16)
              : baseBg)
        : standard
        ? (_pressed
              ? tokens.controlFillTertiary
              : _hover
              ? tokens.controlFillSecondary
              : baseBg)
        : (_pressed
              ? tokens.bgActive
              : _hover
              ? tokens.bgHover
              : baseBg);

    Color? borderColor;
    double borderWidth = 1.0;
    Color? bevelBottomColor;
    if (widget.showBorder) {
      if (enabled && _focused) {
        borderColor = tokens.accentPrimary;
        borderWidth = 1.5;
      } else if (enabled && widget.selected) {
        borderColor = tokens.accentBorder;
      } else if (danger && enabled) {
        borderColor = tokens.statusError.withValues(alpha: 0.45);
      } else if ((standard || danger) && !enabled) {
        borderColor = tokens.borderSubtle;
      } else if (accent && enabled) {
        // Fluent 2 主按钮底缘深色斜角描边，由 FluentControlDecoration 单次 Canvas 绘制。
        bevelBottomColor = tokens.controlStrokeAccentBottom;
      } else if (standard) {
        borderColor = _hover || _pressed
            ? tokens.borderStrong
            : tokens.controlStrokeDefault;
        if (!_pressed) {
          bevelBottomColor = tokens.controlStrokeSecondary;
        }
      }
    }

    final cursor =
        widget.mouseCursor ??
        (enabled ? SystemMouseCursors.click : SystemMouseCursors.basic);

    final innerContent = Padding(
      padding: widget.padding,
      child: IconTheme.merge(
        data: IconThemeData(color: foreground, size: 14),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground),
          child: widget.child,
        ),
      ),
    );

    final decorated = DecoratedBox(
      decoration: FluentControlDecoration(
        color: widget.selected && widget.selectionBorderOnly
            ? _kTransparent
            : background,
        borderRadius: widget.borderRadius,
        borderColor: borderColor,
        borderWidth: borderWidth,
        bottomAccentColor: bevelBottomColor,
        bottomAccentThickness: 1.0,
      ),
      child: innerContent,
    );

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
      child: MouseRegion(
        cursor: cursor,
        onEnter: enabled ? (_) => setState(() => _hover = true) : null,
        onExit: enabled ? (_) => setState(() => _hover = false) : null,
        child: FocusableActionDetector(
          enabled: enabled && widget.canRequestFocus,
          focusNode: widget.focusNode,
          autofocus: widget.autofocus,
          mouseCursor: MouseCursor.defer,
          shortcuts: _kShortcuts,
          actions: _actions,
          onShowFocusHighlight: (value) {
            if (_focused != value) setState(() => _focused = value);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: enabled
                ? (details) {
                    setState(() => _pressed = true);
                    widget.onTapDown?.call(details);
                  }
                : null,
            onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
            onTapCancel: enabled
                ? () {
                    setState(() => _pressed = false);
                    widget.onTapCancel?.call();
                  }
                : null,
            onTap: enabled ? widget.onTap : null,
            onSecondaryTapUp: widget.onSecondaryTapUp,
            child: decorated,
          ),
        ),
      ),
    );
  }
}

/// 色点选择块。
class FluentColorSwatch extends StatelessWidget {
  const FluentColorSwatch({
    super.key,
    required this.argb,
    required this.selected,
    this.onTap,
  });

  final int argb;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return FluentInteraction(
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
            borderRadius: FluentRadius.smBorder,
            border: Border.all(color: tokens.borderDefault),
          ),
          child: selected
              ? Center(
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: tokens.accentFg, width: 2),
                    ),
                  ),
                )
              : null,
        ),
      ),
    );
  }
}
