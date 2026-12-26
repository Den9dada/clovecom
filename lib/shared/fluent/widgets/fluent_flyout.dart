/// Fluent 2 浮层菜单与下拉框系统（独立 `OverlayEntry`，规避 Windows `ui::AXTree` 问题）。
///
/// 包含：
/// - [FluentMenuEntry]（`FluentMenuItem` / `FluentMenuSubmenu` / `FluentMenuDivider` / `FluentMenuHeader`）
/// - [FluentMenuButton]（按钮触发锚定浮层菜单，支持多级子菜单）
/// - [FluentComboBox]（完全替代 `DsSelect` / `AppDropdownFormField` / `DropdownMenu`）
/// - [showFluentContextMenu]（任意全局坐标弹出右键上下文菜单）
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/fluent_icons.dart';
import '../theme/fluent_theme.dart';
import '../theme/fluent_tokens.dart';
import 'fluent_tooltip.dart';

const Color _kTransparent = Color(0x00000000);

/// 菜单项抽象基类。
sealed class FluentMenuEntry<T> {
  const FluentMenuEntry();
}

/// 可点击菜单项。
class FluentMenuItem<T> extends FluentMenuEntry<T> {
  const FluentMenuItem({
    this.key,
    required this.label,
    this.value,
    this.icon,
    this.leading,
    this.trailing,
    this.selected = false,
    this.enabled = true,
    this.danger = false,
    this.closeOnActivate = true,
    this.onTap,
  });

  final Key? key;
  final String label;
  final T? value;
  final IconData? icon;
  final Widget? leading;
  final Widget? trailing;
  final bool selected;
  final bool enabled;
  final bool danger;
  final bool closeOnActivate;
  final VoidCallback? onTap;
}

/// 嵌套子菜单项。
class FluentMenuSubmenu<T> extends FluentMenuEntry<T> {
  const FluentMenuSubmenu({
    this.key,
    required this.label,
    required this.children,
    this.icon,
    this.leading,
    this.enabled = true,
    this.minWidth = 200,
  });

  final Key? key;
  final String label;
  final List<FluentMenuEntry<T>> children;
  final IconData? icon;
  final Widget? leading;
  final bool enabled;
  final double minWidth;
}

/// 菜单分隔线。
class FluentMenuDivider<T> extends FluentMenuEntry<T> {
  const FluentMenuDivider();
}

/// 菜单分组标题。
class FluentMenuHeader<T> extends FluentMenuEntry<T> {
  const FluentMenuHeader(this.label);
  final String label;
}

/// 菜单内就地可编辑项（编辑提交后保持菜单打开，不直接退出列表）。
class FluentMenuEditableItem<T> extends FluentMenuEntry<T> {
  const FluentMenuEditableItem({
    this.key,
    this.inputKey,
    this.submitKey,
    required this.label,
    required this.value,
    this.suffix,
    this.enabled = true,
    this.keyboardType = TextInputType.text,
    this.inputFormatters,
    this.inputWidth = 60,
    required this.onSubmit,
  });

  final Key? key;
  final Key? inputKey;
  final Key? submitKey;
  final String label;
  final String value;
  final String? suffix;
  final bool enabled;
  final TextInputType keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final double inputWidth;

  /// 提交校验与生效回调：返回 `null` 表示成功，返回非空字符串时就地展示错误提示。
  final String? Function(String raw) onSubmit;
}

/// 已打开上下文菜单的可控句柄（用于编程式关闭与状态查询）。
class FluentContextMenuHandle {
  FluentContextMenuHandle._(this._close);

  final VoidCallback _close;
  bool _open = true;

  bool get isOpen => _open;

  void close() {
    if (!_open) return;
    _open = false;
    _close();
  }
}

/// 在指定全局坐标打开支持动态重绘与非抢焦点的 Fluent 2 上下文菜单。
///
/// 适用场景：会话右键菜单等需要勾选切换不关闭、且不得抢占终端 IME 焦点的浮层菜单。
FluentContextMenuHandle openFluentContextMenu<T>({
  required BuildContext context,
  required Offset globalPosition,
  required List<FluentMenuEntry<T>> Function() entriesBuilder,
  bool requestFocus = true,
  VoidCallback? onClosed,
  double minWidth = 172,
  double maxWidth = 300,
  double maxHeight = 460,
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  final theme = FluentTheme.of(context);
  late OverlayEntry entry;
  late FluentContextMenuHandle handle;
  var closed = false;

  void close([T? _]) {
    if (closed) return;
    closed = true;
    handle._open = false;
    entry.remove();
    onClosed?.call();
  }

  handle = FluentContextMenuHandle._(close);
  entry = OverlayEntry(
    builder: (overlayContext) => _FluentMenuOverlay<T>(
      theme: theme,
      anchorRect: Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 0, 0),
      entries: const [],
      entriesBuilder: entriesBuilder,
      requestFocus: requestFocus,
      minWidth: minWidth,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      matchAnchorWidth: false,
      onClose: close,
    ),
  );
  overlay.insert(entry);
  return handle;
}

/// 在指定全局坐标弹出 Fluent 2 右键/上下文菜单。
Future<T?> showFluentContextMenu<T>({
  required BuildContext context,
  required Offset globalPosition,
  required List<FluentMenuEntry<T>> entries,
  double minWidth = 172,
  double maxWidth = 300,
  double maxHeight = 420,
}) {
  final completer = Completer<T?>();
  final overlay = Overlay.of(context, rootOverlay: true);
  final theme = FluentTheme.of(context);
  late OverlayEntry entry;
  var closed = false;

  void close([T? value]) {
    if (closed) return;
    closed = true;
    entry.remove();
    if (!completer.isCompleted) completer.complete(value);
  }

  entry = OverlayEntry(
    builder: (overlayContext) => _FluentMenuOverlay<T>(
      theme: theme,
      anchorRect: Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 0, 0),
      entries: entries,
      minWidth: minWidth,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      matchAnchorWidth: false,
      onClose: close,
    ),
  );
  overlay.insert(entry);
  return completer.future;
}

/// 按钮/任意子件触发的 Fluent 2 浮层菜单。
class FluentMenuButton<T> extends StatefulWidget {
  const FluentMenuButton({
    super.key,
    this.entries = const [],
    this.entriesBuilder,
    this.onSelected,
    this.child,
    this.icon,
    this.tooltip,
    this.enabled = true,
    this.minWidth = 180,
    this.maxWidth = 320,
    this.maxHeight = 440,
    this.anchorKey,
    this.alignEnd = false,
  });

  final List<FluentMenuEntry<T>> entries;
  final List<FluentMenuEntry<T>> Function()? entriesBuilder;
  final ValueChanged<T>? onSelected;
  final Widget? child;
  final IconData? icon;
  final String? tooltip;
  final bool enabled;
  final double minWidth;
  final double maxWidth;
  final double maxHeight;
  final GlobalKey? anchorKey;
  final bool alignEnd;

  @override
  State<FluentMenuButton<T>> createState() => FluentMenuButtonState<T>();
}

class FluentMenuButtonState<T> extends State<FluentMenuButton<T>> {
  OverlayEntry? _entry;
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get isOpen => _entry != null;

  @override
  void didUpdateWidget(covariant FluentMenuButton<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && (_hovered || _pressed || _focused)) {
      _hovered = false;
      _pressed = false;
      _focused = false;
    }
  }

  void openMenu() {
    if (!widget.enabled || _entry != null) return;
    final targetContext = widget.anchorKey?.currentContext ?? context;
    final box = targetContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final topLeft = box.localToGlobal(Offset.zero);
    final anchorRect = topLeft & box.size;
    final overlay = Overlay.of(context, rootOverlay: true);
    final theme = FluentTheme.of(context);

    _entry = OverlayEntry(
      builder: (_) => _FluentMenuOverlay<T>(
        theme: theme,
        anchorRect: anchorRect,
        entries: widget.entries,
        entriesBuilder: widget.entriesBuilder,
        minWidth: widget.minWidth,
        maxWidth: widget.maxWidth,
        maxHeight: widget.maxHeight,
        matchAnchorWidth: false,
        alignEnd: widget.alignEnd,
        onClose: (selected) {
          closeMenu();
          if (selected != null) widget.onSelected?.call(selected);
        },
      ),
    );
    overlay.insert(_entry!);
    setState(() {});
  }

  void closeMenu() {
    if (_entry == null) return;
    _entry!.remove();
    _entry = null;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final enabled = widget.enabled;
    final activeBg = isOpen || (_pressed && enabled)
        ? tokens.bgActive
        : (_hovered && enabled ? tokens.bgHover : _kTransparent);
    final focusBorder = enabled && _focused
        ? Border.all(color: tokens.accentPrimary, width: 1.5)
        : null;

    final trigger = widget.child != null
        ? DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              color: activeBg,
              borderRadius: FluentRadius.controlBorder,
              border: focusBorder,
            ),
            child: widget.child!,
          )
        : Container(
            width: FluentControlHeight.md,
            height: FluentControlHeight.md,
            decoration: BoxDecoration(
              color: activeBg,
              borderRadius: FluentRadius.controlBorder,
              border: focusBorder,
            ),
            child: Icon(
              widget.icon ?? FluentAppIcons.more,
              size: 15,
              color: enabled ? tokens.textSecondary : tokens.textDisabled,
            ),
          );

    Widget result = Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: widget.tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: enabled ? (_) => setState(() => _hovered = false) : null,
        child: FocusableActionDetector(
          enabled: enabled,
          mouseCursor: MouseCursor.defer,
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                isOpen ? closeMenu() : openMenu();
                return null;
              },
            ),
          },
          onShowFocusHighlight: (v) {
            if (_focused != v) setState(() => _focused = v);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
            onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
            onTapCancel: enabled
                ? () => setState(() => _pressed = false)
                : null,
            onTap: enabled ? () => isOpen ? closeMenu() : openMenu() : null,
            child: trigger,
          ),
        ),
      ),
    );

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      result = FluentTooltip(message: widget.tooltip!, child: result);
    }
    return result;
  }
}

class _FluentMenuOverlay<T> extends StatefulWidget {
  const _FluentMenuOverlay({
    required this.theme,
    required this.anchorRect,
    required this.entries,
    this.entriesBuilder,
    this.requestFocus = true,
    required this.minWidth,
    required this.maxWidth,
    required this.maxHeight,
    required this.matchAnchorWidth,
    this.alignEnd = false,
    required this.onClose,
  });

  final FluentThemeData theme;
  final Rect anchorRect;
  final List<FluentMenuEntry<T>> entries;
  final List<FluentMenuEntry<T>> Function()? entriesBuilder;
  final bool requestFocus;
  final double minWidth;
  final double maxWidth;
  final double maxHeight;
  final bool matchAnchorWidth;
  final bool alignEnd;
  final ValueChanged<T?> onClose;

  @override
  State<_FluentMenuOverlay<T>> createState() => _FluentMenuOverlayState<T>();
}

class _FluentMenuOverlayState<T> extends State<_FluentMenuOverlay<T>> {
  final FocusNode _focusNode = FocusNode();
  String? _activeSubmenuLabel;
  Rect? _submenuAnchorRect;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
    if (widget.requestFocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      final primary = FocusManager.instance.primaryFocus;
      if (primary != null &&
          primary.debugLabel == _kMenuEditableFocusLabel) {
        return false;
      }
      widget.onClose(null);
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    _focusNode.dispose();
    super.dispose();
  }

  void _openSubmenu(FluentMenuSubmenu<T> submenu, Rect rowRect) {
    setState(() {
      _activeSubmenuLabel = submenu.label;
      _submenuAnchorRect = rowRect;
    });
  }

  void _clearSubmenu() {
    if (_activeSubmenuLabel != null) {
      setState(() {
        _activeSubmenuLabel = null;
        _submenuAnchorRect = null;
      });
    }
  }

  FluentMenuSubmenu<T>? _findActiveSubmenu(List<FluentMenuEntry<T>> entries) {
    final label = _activeSubmenuLabel;
    if (label == null) return null;
    for (final entry in entries) {
      if (entry is FluentMenuSubmenu<T> && entry.label == label) {
        return entry;
      }
    }
    return null;
  }

  void _handleSelectItem(FluentMenuItem<T> item) {
    item.onTap?.call();
    if (item.closeOnActivate) {
      widget.onClose(item.value);
    } else if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.entriesBuilder?.call() ?? widget.entries;
    final activeSubmenu = _findActiveSubmenu(entries);
    final menuContent = ExcludeSemantics(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => widget.onClose(null),
              onSecondaryTapDown: (_) => widget.onClose(null),
            ),
          ),
          CustomSingleChildLayout(
            delegate: _AnchoredPopupDelegate(
              anchorRect: widget.anchorRect,
              minWidth: widget.matchAnchorWidth
                  ? widget.anchorRect.width
                  : widget.minWidth,
              // 内容宽度不超过选择框时严格对齐选择框宽度；内容超出时允许适度拓宽以完整显示。
              maxWidth: widget.matchAnchorWidth
                  ? (widget.anchorRect.width > widget.maxWidth
                        ? widget.anchorRect.width
                        : widget.maxWidth)
                  : widget.maxWidth,
              maxHeight: widget.maxHeight,
              alignEnd: widget.alignEnd,
            ),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              child: _FluentMenuSurface<T>(
                entries: entries,
                activeSubmenuLabel: _activeSubmenuLabel,
                onHoverPlainItem: _clearSubmenu,
                onOpenSubmenu: _openSubmenu,
                onSelectItem: _handleSelectItem,
                onRefresh: () {
                  if (mounted) setState(() {});
                },
              ),
            ),
          ),
          if (activeSubmenu != null && _submenuAnchorRect != null)
            CustomSingleChildLayout(
              delegate: _SubmenuPopupDelegate(
                anchorRect: _submenuAnchorRect!,
                minWidth: activeSubmenu.minWidth,
                maxWidth: widget.maxWidth,
                maxHeight: widget.maxHeight,
              ),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                child: _FluentMenuSurface<T>(
                  entries: activeSubmenu.children,
                  onSelectItem: _handleSelectItem,
                  onRefresh: () {
                    if (mounted) setState(() {});
                  },
                ),
              ),
            ),
        ],
      ),
    );

    return FluentTheme(
      data: widget.theme,
      child: widget.requestFocus
          ? Focus(focusNode: _focusNode, child: menuContent)
          : menuContent,
    );
  }
}

class _FluentMenuSurface<T> extends StatelessWidget {
  const _FluentMenuSurface({
    required this.entries,
    this.activeSubmenuLabel,
    this.onHoverPlainItem,
    this.onOpenSubmenu,
    required this.onSelectItem,
    this.onRefresh,
  });

  final List<FluentMenuEntry<T>> entries;
  final String? activeSubmenuLabel;
  final VoidCallback? onHoverPlainItem;
  final void Function(FluentMenuSubmenu<T>, Rect)? onOpenSubmenu;
  final ValueChanged<FluentMenuItem<T>> onSelectItem;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgElevated,
        borderRadius: FluentRadius.overlayBorder,
        border: Border.all(color: tokens.surfaceStrokeFlyout),
        boxShadow: [
          BoxShadow(
            color: tokens.shadowColor,
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: SingleChildScrollView(
          primary: false,
          child: IntrinsicWidth(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final entry in entries)
                  switch (entry) {
                    FluentMenuDivider<T>() => Container(
                      height: 1,
                      margin: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      color: tokens.borderSubtle,
                    ),
                    FluentMenuHeader<T>(label: final label) => Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 3),
                      child: Text(
                        label,
                        style: fluentText(
                          size: FluentFontSizes.bodyXs,
                          weight: FontWeight.w600,
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                    FluentMenuSubmenu<T>() => _SubmenuRow<T>(
                      submenu: entry,
                      active: entry.label == activeSubmenuLabel,
                      onOpen: (rect) => onOpenSubmenu?.call(entry, rect),
                    ),
                    FluentMenuItem<T>() => _MenuItemRow<T>(
                      item: entry,
                      onHover: onHoverPlainItem,
                      onSelect: () => onSelectItem(entry),
                    ),
                    FluentMenuEditableItem<T>() => _MenuEditableItemRow<T>(
                      item: entry,
                      onHover: onHoverPlainItem,
                      onSubmitted: onRefresh,
                    ),
                  },
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const String _kMenuEditableFocusLabel = 'fluent-menu-editable-item';

class _MenuEditableItemRow<T> extends StatefulWidget {
  const _MenuEditableItemRow({
    required this.item,
    this.onHover,
    this.onSubmitted,
  });

  final FluentMenuEditableItem<T> item;
  final VoidCallback? onHover;
  final VoidCallback? onSubmitted;

  @override
  State<_MenuEditableItemRow<T>> createState() =>
      _MenuEditableItemRowState<T>();
}

class _MenuEditableItemRowState<T> extends State<_MenuEditableItemRow<T>> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.item.value,
  );
  late final FocusNode _focusNode = FocusNode(
    debugLabel: _kMenuEditableFocusLabel,
    onKeyEvent: _handleKeyEvent,
  );
  bool _hovered = false;
  bool _focused = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant _MenuEditableItemRow<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focused && widget.item.value != _controller.text) {
      _controller.text = widget.item.value;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!mounted) return;
    final focused = _focusNode.hasFocus;
    if (focused == _focused) return;
    setState(() => _focused = focused);
    if (focused) {
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      setState(() {
        _error = null;
        _controller.text = widget.item.value;
      });
      _focusNode.unfocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _submit() {
    if (!widget.item.enabled) return;
    final failure = widget.item.onSubmit(_controller.text.trim());
    if (!mounted) return;
    if (failure != null) {
      setState(() => _error = failure);
      _focusNode.requestFocus();
      return;
    }
    setState(() => _error = null);
    _focusNode.unfocus();
    widget.onSubmitted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final item = widget.item;
    final enabled = item.enabled;

    return MouseRegion(
      onEnter: (_) {
        widget.onHover?.call();
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: GestureDetector(
        key: item.key,
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => _focusNode.requestFocus() : null,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _hovered && enabled ? tokens.bgHover : _kTransparent,
            borderRadius: FluentRadius.controlBorder,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: fluentText(
                          size: FluentFontSizes.bodyMd,
                          color: enabled
                              ? tokens.textPrimary
                              : tokens.textDisabled,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: tokens.bgInput,
                        borderRadius: FluentRadius.controlBorder,
                        border: Border.all(
                          color: _error != null
                              ? tokens.statusError
                              : _focused
                              ? tokens.accentPrimary
                              : tokens.controlStrokeDefault,
                        ),
                      ),
                      child: SizedBox(
                        width: item.inputWidth,
                        height: 24,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Center(
                            child: EditableText(
                              key: item.inputKey,
                              controller: _controller,
                              focusNode: _focusNode,
                              readOnly: !enabled,
                              keyboardType: item.keyboardType,
                              inputFormatters: item.inputFormatters,
                              textAlign: TextAlign.right,
                              style: fluentMono(
                                size: FluentFontSizes.bodySm,
                                color: enabled
                                    ? tokens.textPrimary
                                    : tokens.textDisabled,
                              ),
                              cursorColor: tokens.accentPrimary,
                              backgroundCursorColor: tokens.bgActive,
                              selectionColor: tokens.accentSubtle,
                              onSubmitted: (_) => _submit(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (item.suffix != null && item.suffix!.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      Text(
                        item.suffix!,
                        style: fluentText(
                          size: FluentFontSizes.bodySm,
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                    const SizedBox(width: 4),
                    GestureDetector(
                      key: item.submitKey,
                      behavior: HitTestBehavior.opaque,
                      onTap: enabled ? _submit : null,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: _focused
                              ? tokens.accentSubtle
                              : _kTransparent,
                          borderRadius: FluentRadius.controlBorder,
                        ),
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: Icon(
                            FluentAppIcons.check,
                            size: 13,
                            color: enabled
                                ? (_focused
                                      ? tokens.accentPrimary
                                      : tokens.textSecondary)
                                : tokens.textDisabled,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      _error!,
                      style: fluentText(
                        size: FluentFontSizes.bodyXs,
                        color: tokens.statusError,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuItemRow<T> extends StatefulWidget {
  const _MenuItemRow({
    required this.item,
    this.onHover,
    required this.onSelect,
  });

  final FluentMenuItem<T> item;
  final VoidCallback? onHover;
  final VoidCallback onSelect;

  @override
  State<_MenuItemRow<T>> createState() => _MenuItemRowState<T>();
}

class _MenuItemRowState<T> extends State<_MenuItemRow<T>> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final item = widget.item;
    final enabled = item.enabled;
    final bg = !enabled
        ? _kTransparent
        : item.danger
        ? (_pressed
              ? tokens.statusError.withValues(alpha: 0.22)
              : _hovered
              ? tokens.statusErrorBg
              : _kTransparent)
        : item.selected
        ? (_pressed
              ? tokens.accentPrimary.withValues(
                  alpha: tokens.isDark ? 0.26 : 0.22,
                )
              : _hovered
              ? tokens.accentPrimary.withValues(
                  alpha: tokens.isDark ? 0.20 : 0.16,
                )
              : tokens.accentSubtle)
        : (_pressed
              ? tokens.bgActive
              : _hovered
              ? tokens.bgHover
              : _kTransparent);
    final fg = !enabled
        ? tokens.textDisabled
        : item.danger
        ? tokens.statusError
        : item.selected
        ? tokens.accentPrimary
        : tokens.textPrimary;

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) {
        widget.onHover?.call();
        if (enabled) setState(() => _hovered = true);
      },
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        key: item.key,
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTap: enabled ? widget.onSelect : null,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: FluentRadius.controlBorder,
          ),
          child: Row(
            children: [
              if (item.leading != null) ...[
                item.leading!,
                const SizedBox(width: 8),
              ] else if (item.icon != null) ...[
                Icon(item.icon, size: 14, color: fg),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: fluentText(
                    size: FluentFontSizes.bodyMd,
                    weight: item.selected ? FontWeight.w600 : FontWeight.w400,
                    color: fg,
                  ),
                ),
              ),
              if (item.trailing != null) ...[
                const SizedBox(width: 8),
                DefaultTextStyle.merge(
                  style: TextStyle(
                    color: enabled ? tokens.textMuted : tokens.textDisabled,
                  ),
                  child: item.trailing!,
                ),
              ],
              if (item.selected) ...[
                const SizedBox(width: 8),
                Icon(
                  FluentAppIcons.check,
                  size: 13,
                  color: enabled ? tokens.accentPrimary : tokens.textDisabled,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SubmenuRow<T> extends StatefulWidget {
  const _SubmenuRow({
    required this.submenu,
    required this.active,
    required this.onOpen,
  });

  final FluentMenuSubmenu<T> submenu;
  final bool active;
  final ValueChanged<Rect> onOpen;

  @override
  State<_SubmenuRow<T>> createState() => _SubmenuRowState<T>();
}

class _SubmenuRowState<T> extends State<_SubmenuRow<T>> {
  bool _hovered = false;
  bool _pressed = false;

  void _triggerOpen() {
    if (!widget.submenu.enabled) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    widget.onOpen(box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final sub = widget.submenu;
    final bg = !sub.enabled
        ? _kTransparent
        : _pressed
        ? tokens.bgActive
        : (widget.active || _hovered)
        ? tokens.bgHover
        : _kTransparent;
    final fg = sub.enabled ? tokens.textPrimary : tokens.textDisabled;
    final iconColor = sub.enabled ? tokens.textSecondary : tokens.textDisabled;

    return MouseRegion(
      cursor: sub.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) {
        setState(() => _hovered = true);
        _triggerOpen();
      },
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        key: sub.key,
        behavior: HitTestBehavior.opaque,
        onTapDown: sub.enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: sub.enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: sub.enabled
            ? () => setState(() => _pressed = false)
            : null,
        onTap: _triggerOpen,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: FluentRadius.controlBorder,
          ),
          child: Row(
            children: [
              if (sub.leading != null) ...[
                sub.leading!,
                const SizedBox(width: 8),
              ] else if (sub.icon != null) ...[
                Icon(sub.icon, size: 14, color: iconColor),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  sub.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: fluentText(size: FluentFontSizes.bodyMd, color: fg),
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                FluentAppIcons.chevronRight,
                size: 13,
                color: iconColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnchoredPopupDelegate extends SingleChildLayoutDelegate {
  _AnchoredPopupDelegate({
    required this.anchorRect,
    required this.minWidth,
    required this.maxWidth,
    required this.maxHeight,
    this.alignEnd = false,
  });

  final Rect anchorRect;
  final double minWidth;
  final double maxWidth;
  final double maxHeight;
  final bool alignEnd;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final safeMaxW = (constraints.maxWidth - 12).clamp(
      0.0,
      constraints.maxWidth,
    );
    final effectiveMinW = minWidth.clamp(0.0, safeMaxW);
    final effectiveMaxW = maxWidth.clamp(effectiveMinW, safeMaxW);
    return BoxConstraints(
      minWidth: effectiveMinW,
      maxWidth: effectiveMaxW,
      maxHeight: maxHeight.clamp(48.0, (constraints.maxHeight - 12).clamp(48.0, constraints.maxHeight)),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const pad = 6.0;
    final desiredX = alignEnd
        ? anchorRect.right - childSize.width
        : anchorRect.left;
    final maxX = (size.width - childSize.width - pad).clamp(
      pad,
      double.infinity,
    );
    final x = desiredX.clamp(pad, maxX);

    final belowY = anchorRect.bottom + 4;
    final aboveY = anchorRect.top - childSize.height - 4;
    final fitsBelow = belowY + childSize.height <= size.height - pad;
    final fitsAbove = aboveY >= pad;
    final y = (fitsBelow || !fitsAbove)
        ? belowY.clamp(pad, (size.height - childSize.height - pad).clamp(pad, double.infinity))
        : aboveY;
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_AnchoredPopupDelegate old) =>
      old.anchorRect != anchorRect ||
      old.minWidth != minWidth ||
      old.maxWidth != maxWidth ||
      old.maxHeight != maxHeight ||
      old.alignEnd != alignEnd;
}

class _SubmenuPopupDelegate extends SingleChildLayoutDelegate {
  _SubmenuPopupDelegate({
    required this.anchorRect,
    required this.minWidth,
    required this.maxWidth,
    required this.maxHeight,
  });

  final Rect anchorRect;
  final double minWidth;
  final double maxWidth;
  final double maxHeight;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final safeMaxW = (constraints.maxWidth - 12).clamp(
      0.0,
      constraints.maxWidth,
    );
    final effectiveMinW = minWidth.clamp(0.0, safeMaxW);
    final effectiveMaxW = maxWidth.clamp(effectiveMinW, safeMaxW);
    return BoxConstraints(
      minWidth: effectiveMinW,
      maxWidth: effectiveMaxW,
      maxHeight: maxHeight.clamp(48.0, (constraints.maxHeight - 12).clamp(48.0, constraints.maxHeight)),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const pad = 6.0;
    final rightX = anchorRect.right + 4;
    final leftX = anchorRect.left - childSize.width - 4;
    final fitsRight = rightX + childSize.width <= size.width - pad;
    final x = fitsRight ? rightX : leftX.clamp(pad, size.width - childSize.width - pad);
    final maxY = (size.height - childSize.height - pad).clamp(
      pad,
      double.infinity,
    );
    final y = (anchorRect.top - 4).clamp(pad, maxY);
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_SubmenuPopupDelegate old) =>
      old.anchorRect != anchorRect ||
      old.minWidth != minWidth ||
      old.maxWidth != maxWidth ||
      old.maxHeight != maxHeight;
}

/// Fluent 2 下拉选项定义（零 `DropdownMenuItem` 耦合）。
class FluentComboItem<T> {
  const FluentComboItem({
    required this.value,
    required this.label,
    this.icon,
    this.enabled = true,
  });

  final T value;
  final String label;
  final IconData? icon;
  final bool enabled;
}

/// Fluent 2 下拉选择框（取代 `DsSelect` / `AppDropdownFormField` / `DropdownMenu`）。
class FluentComboBox<T> extends StatefulWidget {
  const FluentComboBox({
    super.key,
    required this.items,
    required this.value,
    this.onChanged,
    this.placeholder = '请选择',
    this.label,
    this.errorText,
    this.enabled = true,
    this.expand = false,
    this.height = FluentControlHeight.md,
    this.maxMenuHeight = 320,
  });

  final List<FluentComboItem<T>> items;
  final T? value;
  final ValueChanged<T>? onChanged;
  final String placeholder;
  final String? label;
  final String? errorText;
  final bool enabled;
  final bool expand;
  final double height;
  final double maxMenuHeight;

  @override
  State<FluentComboBox<T>> createState() => _FluentComboBoxState<T>();
}

class _FluentComboBoxState<T> extends State<FluentComboBox<T>> {
  final GlobalKey _anchorKey = GlobalKey();
  OverlayEntry? _entry;
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _isOpen => _entry != null;

  FluentComboItem<T>? get _selectedItem {
    for (final item in widget.items) {
      if (item.value == widget.value) return item;
    }
    return null;
  }

  void _open() {
    if (!widget.enabled || widget.onChanged == null || _entry != null) return;
    final box = _anchorKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final overlay = Overlay.of(context, rootOverlay: true);
    final theme = FluentTheme.of(context);

    final entries = [
      for (final item in widget.items)
        FluentMenuItem<T>(
          value: item.value,
          label: item.label,
          icon: item.icon,
          selected: item.value == widget.value,
          enabled: item.enabled,
        ),
    ];

    _entry = OverlayEntry(
      builder: (_) => _FluentMenuOverlay<T>(
        theme: theme,
        anchorRect: rect,
        entries: entries,
        minWidth: rect.width,
        maxWidth: rect.width > 460.0 ? rect.width : 460.0,
        maxHeight: widget.maxMenuHeight,
        matchAnchorWidth: true,
        onClose: (selected) {
          _close();
          if (selected != null) widget.onChanged?.call(selected);
        },
      ),
    );
    overlay.insert(_entry!);
    setState(() {});
  }

  void _close() {
    if (_entry == null) return;
    _entry!.remove();
    _entry = null;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final enabled = widget.enabled && widget.onChanged != null;
    final hasError = widget.errorText != null && widget.errorText!.isNotEmpty;
    final selected = _selectedItem;

    final bg = !enabled
        ? tokens.controlFillDisabled
        : (_isOpen || _pressed)
        ? tokens.controlFillTertiary
        : _hovered
        ? tokens.controlFillSecondary
        : tokens.controlFillDefault;

    final border = hasError
        ? tokens.statusError
        : !enabled
        ? tokens.borderSubtle
        : (_focused || _isOpen)
        ? tokens.accentPrimary
        : ((_hovered || _pressed)
              ? tokens.borderStrong
              : tokens.controlStrokeDefault);

    Widget control = Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: widget.label ?? widget.placeholder,
      value: selected?.label,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled ? (_) => setState(() => _hovered = true) : null,
        onExit: enabled ? (_) => setState(() => _hovered = false) : null,
        child: FocusableActionDetector(
          enabled: enabled,
          mouseCursor: MouseCursor.defer,
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.arrowDown): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _isOpen ? _close() : _open();
                return null;
              },
            ),
          },
          onShowFocusHighlight: (v) {
            if (_focused != v) setState(() => _focused = v);
          },
          child: GestureDetector(
          key: _anchorKey,
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          onTap: enabled ? () => _isOpen ? _close() : _open() : null,
          child: Container(
            height: widget.height,
            padding: const EdgeInsets.symmetric(horizontal: FluentSpacing.s8),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: FluentRadius.controlBorder,
              border: Border.all(
                color: border,
                width: (_focused || _isOpen) && enabled ? 1.5 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
              children: [
                if (selected?.icon != null) ...[
                  Icon(
                    selected!.icon,
                    size: 14,
                    color: enabled ? tokens.textSecondary : tokens.textDisabled,
                  ),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  fit: widget.expand ? FlexFit.tight : FlexFit.loose,
                  child: Text(
                    selected?.label ?? widget.placeholder,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: fluentText(
                      size: FluentFontSizes.bodyMd,
                      color: !enabled
                          ? tokens.textDisabled
                          : selected == null
                          ? tokens.textMuted
                          : tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  FluentAppIcons.chevronDown,
                  size: 13,
                  color: enabled ? tokens.textSecondary : tokens.textDisabled,
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );

    if (widget.label == null && !hasError) return control;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: widget.expand
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        if (widget.label != null) ...[
          Text(
            widget.label!,
            style: fluentText(
              size: FluentFontSizes.bodySm,
              weight: FontWeight.w500,
              color: enabled ? tokens.textSecondary : tokens.textDisabled,
            ),
          ),
          const SizedBox(height: FluentSpacing.s4),
        ],
        control,
        if (hasError) ...[
          const SizedBox(height: FluentSpacing.s4),
          Text(
            widget.errorText!,
            style: fluentText(
              size: FluentFontSizes.bodySm,
              color: tokens.statusError,
            ),
          ),
        ],
      ],
    );
  }
}

/// 列表条目的右键删除菜单（纯 Fluent 2，不改变当前选中项）。
class FluentListDeleteMenu extends StatelessWidget {
  const FluentListDeleteMenu({
    super.key,
    required this.child,
    required this.onDelete,
  });

  final Widget child;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onSecondaryTapUp: (details) async {
      final selected = await showFluentContextMenu<bool>(
        context: context,
        globalPosition: details.globalPosition,
        minWidth: 120,
        entries: const [
          FluentMenuItem<bool>(
            value: true,
            label: '删除',
            icon: FluentAppIcons.delete,
            danger: true,
          ),
        ],
      );
      if (selected == true && context.mounted) onDelete();
    },
    child: child,
  );
}
