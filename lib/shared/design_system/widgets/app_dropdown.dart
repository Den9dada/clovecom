import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_design_tokens.dart';

/// 全局弹出菜单项（无复选框、圆角无外框、悬浮与选中态直接高亮）。
class AppPopupMenuOption extends StatefulWidget {
  const AppPopupMenuOption({
    super.key,
    required this.child,
    required this.selected,
    required this.enabled,
    required this.minHeight,
    this.minWidth = 0,
    this.onTap,
  });

  final Widget child;
  final bool selected;
  final bool enabled;
  final double minHeight;
  final double minWidth;
  final VoidCallback? onTap;

  @override
  State<AppPopupMenuOption> createState() => _AppPopupMenuOptionState();
}

class _AppPopupMenuOptionState extends State<AppPopupMenuOption> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final Color bg;
    if (!widget.enabled) {
      bg = Colors.transparent;
    } else if (widget.selected) {
      bg = (_hovered || _pressed)
          ? tokens.accentPrimary.withValues(alpha: tokens.isDark ? 0.22 : 0.18)
          : tokens.accentSubtle;
    } else if (_pressed) {
      bg = tokens.bgActive;
    } else if (_hovered) {
      bg = tokens.bgHover;
    } else {
      bg = Colors.transparent;
    }

    final fg = !widget.enabled
        ? tokens.textDisabled
        : widget.selected
        ? tokens.accentPrimary
        : tokens.textPrimary;

    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered || _pressed) {
          setState(() {
            _hovered = false;
            _pressed = false;
          });
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: widget.enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: widget.enabled
            ? () => setState(() => _pressed = false)
            : null,
        onTap: widget.enabled ? widget.onTap : null,
        child: Container(
          constraints: BoxConstraints(
            minWidth: widget.minWidth,
            minHeight: widget.minHeight,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: AppRadius.mdBorder,
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(
              color: fg,
              fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w400,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// 全局菜单锚点：使用独立 `OverlayEntry`（避开 `MenuAnchor`/`OverlayPortal` 在 Windows 上的
/// `ui::AXTree` 悬停更新异常），优先紧贴控件下沿，空间不足时自动翻转到上方。
class AppPopupMenuButton<T> extends StatefulWidget {
  const AppPopupMenuButton({
    super.key,
    required this.itemBuilder,
    this.onSelected,
    this.initialValue,
    this.child,
    this.icon,
    this.tooltip,
    this.enabled = true,
    this.menuMaxHeight = 320,
    this.menuWidth,
    this.color,
    this.borderRadius,
    this.anchorBuilder,
  });

  final PopupMenuItemBuilder<T> itemBuilder;
  final ValueChanged<T>? onSelected;
  final T? initialValue;
  final Widget? child;
  final Widget? icon;
  final String? tooltip;
  final bool enabled;
  final double menuMaxHeight;
  final double? menuWidth;
  final Color? color;
  final BorderRadius? borderRadius;
  final Widget Function(BuildContext, VoidCallback, FocusNode)? anchorBuilder;

  @override
  State<AppPopupMenuButton<T>> createState() => _AppPopupMenuButtonState<T>();
}

class _AppPopupMenuButtonState<T> extends State<AppPopupMenuButton<T>> {
  final _focusNode = FocusNode();
  final _anchorKey = GlobalKey();
  final _menuKey = GlobalKey();
  OverlayEntry? _overlayEntry;

  bool get _isOpen => _overlayEntry != null;

  @override
  void deactivate() {
    _removeOverlay();
    super.deactivate();
  }

  @override
  void dispose() {
    _removeOverlay();
    _focusNode.dispose();
    super.dispose();
  }

  void _removeOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _close() {
    if (_overlayEntry == null) return;
    _removeOverlay();
    if (mounted) setState(() {});
  }

  void _toggle() {
    if (!widget.enabled) return;
    if (_isOpen) {
      _close();
      return;
    }
    _focusNode.requestFocus();
    _open();
  }

  void _open() {
    final entries = widget.itemBuilder(context);
    if (entries.isEmpty) return;

    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    final anchorBox =
        (_anchorKey.currentContext?.findRenderObject() ??
                context.findRenderObject())
            as RenderBox?;
    if (overlayBox == null || anchorBox == null || !anchorBox.hasSize) return;

    final anchorOrigin = anchorBox.localToGlobal(
      Offset.zero,
      ancestor: overlayBox,
    );
    final anchorRect = anchorOrigin & anchorBox.size;
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final effectiveWidth = widget.menuWidth ?? anchorBox.size.width;
    final bgColor = widget.color ?? tokens.bgElevated;
    final radius = widget.borderRadius ?? AppRadius.lgBorder;

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        return ExcludeSemantics(
          child: Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (event) {
                    final menuBox =
                        _menuKey.currentContext?.findRenderObject()
                            as RenderBox?;
                    if (menuBox != null && menuBox.hasSize) {
                      final local = menuBox.globalToLocal(event.position);
                      if (menuBox.size.contains(local)) return;
                    }
                    final anchorRender =
                        _anchorKey.currentContext?.findRenderObject()
                            as RenderBox?;
                    if (anchorRender != null && anchorRender.hasSize) {
                      final local = anchorRender.globalToLocal(event.position);
                      if (anchorRender.size.contains(local)) return;
                    }
                    _close();
                  },
                ),
              ),
              CustomSingleChildLayout(
                delegate: _AppPopupMenuPositionDelegate(
                  anchorRect: anchorRect,
                  maxHeight: widget.menuMaxHeight,
                ),
                child: Theme(
                  data: theme,
                  child: Material(
                    key: _menuKey,
                    color: bgColor,
                    elevation: 6,
                    shadowColor: tokens.shadowColor,
                    surfaceTintColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: radius,
                      side: BorderSide(color: tokens.borderDefault),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: effectiveWidth,
                        maxWidth: widget.menuWidth ?? math.max(effectiveWidth, 320),
                        maxHeight: widget.menuMaxHeight,
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(4),
                        child: IntrinsicWidth(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final entry in entries)
                                if (entry is PopupMenuDivider)
                                  const Divider(height: 8)
                                else if (entry is PopupMenuItem<T>)
                                  AppPopupMenuOption(
                                    selected:
                                        widget.initialValue != null &&
                                        entry.value == widget.initialValue,
                                    enabled: entry.enabled,
                                    minWidth: (effectiveWidth - 8).clamp(
                                      0.0,
                                      double.infinity,
                                    ),
                                    minHeight: entry.height.clamp(30.0, 40.0),
                                    onTap: () {
                                      _close();
                                      entry.onTap?.call();
                                      final value = entry.value;
                                      if (value != null) {
                                        widget.onSelected?.call(value);
                                      }
                                    },
                                    child: entry.child ?? const SizedBox.shrink(),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );

    overlay.insert(_overlayEntry!);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    final icon = widget.icon;
    final tooltip = widget.tooltip;
    final enabled = widget.enabled;

    final Widget button;
    if (widget.anchorBuilder != null) {
      button = widget.anchorBuilder!(context, _toggle, _focusNode);
    } else if (child == null) {
      button = IconButton(
        focusNode: _focusNode,
        tooltip: tooltip,
        onPressed: enabled ? _toggle : null,
        icon: icon ?? const Icon(Icons.more_vert),
      );
    } else {
      button = Tooltip(
        message: tooltip ?? '',
        excludeFromSemantics: true,
        child: TextButton(
          focusNode: _focusNode,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: Size.zero,
            maximumSize: const Size(double.infinity, double.infinity),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          onPressed: enabled ? _toggle : null,
          child: child,
        ),
      );
    }

    // 固定选择框的语义边界，避免弹出层开关时重用父级合并的语义节点。
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: KeyedSubtree(
        key: _anchorKey,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): _close,
          },
          child: button,
        ),
      ),
    );
  }
}

class _AppPopupMenuPositionDelegate extends SingleChildLayoutDelegate {
  const _AppPopupMenuPositionDelegate({
    required this.anchorRect,
    required this.maxHeight,
  });

  final Rect anchorRect;
  final double maxHeight;

  static const double _margin = 8.0;
  static const double _gap = 2.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final spaceBelow = constraints.maxHeight - anchorRect.bottom - _margin;
    final spaceAbove = anchorRect.top - _margin;
    final availableHeight = math
        .max(spaceBelow, spaceAbove)
        .clamp(0.0, maxHeight);
    return BoxConstraints(
      minWidth: 0,
      maxWidth: math.max(0.0, constraints.maxWidth - _margin * 2),
      minHeight: 0,
      maxHeight: availableHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final spaceBelow = size.height - anchorRect.bottom - _margin;
    final spaceAbove = anchorRect.top - _margin;
    final placeAbove =
        childSize.height + _gap > spaceBelow && spaceAbove > spaceBelow;

    final double dy = placeAbove
        ? math.max(_margin, anchorRect.top - childSize.height - _gap)
        : math.min(
            anchorRect.bottom + _gap,
            math.max(_margin, size.height - childSize.height - _margin),
          );

    final double dx = anchorRect.left.clamp(
      0.0,
      math.max(0.0, size.width - childSize.width),
    );
    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(covariant _AppPopupMenuPositionDelegate oldDelegate) =>
      anchorRect != oldDelegate.anchorRect ||
      maxHeight != oldDelegate.maxHeight;
}

/// 保留输入框装饰与受控选择值，弹出层统一使用 `AppPopupMenuButton`。
class AppDropdownFormField<T> extends StatelessWidget {
  const AppDropdownFormField({
    super.key,
    this.value,
    this.initialValue,
    required this.items,
    required this.onChanged,
    this.decoration = const InputDecoration(),
    this.style,
    this.dropdownColor,
    this.borderRadius,
    this.menuMaxHeight = 320,
    this.iconEnabledColor,
    this.isExpanded = true,
  });

  final T? value;
  final T? initialValue;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final TextStyle? style;
  final Color? dropdownColor;
  final BorderRadius? borderRadius;
  final double menuMaxHeight;
  final Color? iconEnabledColor;
  final bool isExpanded;

  @override
  Widget build(BuildContext context) {
    final selected = value ?? initialValue;
    final matches = items.where((item) => item.value == selected);
    final label = matches.isEmpty
        ? const SizedBox.shrink()
        : matches.first.child;
    return LayoutBuilder(
      builder: (context, constraints) {
        return AppPopupMenuButton<T>(
          enabled: onChanged != null && items.isNotEmpty,
          initialValue: selected,
          onSelected: onChanged,
          menuWidth: constraints.hasBoundedWidth ? constraints.maxWidth : null,
          menuMaxHeight: menuMaxHeight,
          color: dropdownColor,
          borderRadius: borderRadius,
          itemBuilder: (_) => items
              .map(
                (item) => PopupMenuItem<T>(
                  value: item.value,
                  enabled: item.enabled,
                  onTap: item.onTap,
                  child: DefaultTextStyle.merge(
                    style: style,
                    child: item.child,
                  ),
                ),
              )
              .toList(),
          // 选择框自行绘制唯一边框，避免操作按钮的焦点边框套在输入框外侧。
          anchorBuilder: (context, toggle, focusNode) {
            final enabled = onChanged != null && items.isNotEmpty;
            final configuredHeight = decoration.constraints?.maxHeight;
            final height = configuredHeight != null && configuredHeight.isFinite
                ? configuredHeight
                : 32.0;
            return SizedBox(
              height: constraints.hasBoundedHeight
                  ? height.clamp(0.0, constraints.maxHeight)
                  : height,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  focusNode: focusNode,
                  canRequestFocus: enabled,
                  onTap: enabled ? toggle : null,
                  borderRadius: BorderRadius.circular(6),
                  focusColor: Colors.transparent,
                  child: ListenableBuilder(
                    listenable: focusNode,
                    builder: (context, _) => InputDecorator(
                      expands: true,
                      isFocused: focusNode.hasFocus,
                      decoration: decoration.copyWith(
                        enabled: enabled,
                        visualDensity:
                            decoration.visualDensity ?? VisualDensity.standard,
                      ),
                      isEmpty: matches.isEmpty,
                      child: DefaultTextStyle.merge(
                        style: style ?? Theme.of(context).textTheme.bodyMedium,
                        child: Row(
                          children: [
                            Expanded(child: label),
                            Icon(
                              Icons.arrow_drop_down,
                              color: enabled
                                  ? iconEnabledColor
                                  : Theme.of(context).disabledColor,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
