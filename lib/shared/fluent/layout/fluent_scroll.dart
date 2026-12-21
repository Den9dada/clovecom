/// Fluent 2 桌面滚动条与滚动行为（纯 `flutter/widgets.dart` `RawScrollbar` 实现）。
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/fluent_theme.dart';

/// 允许触发拖拽滚动的全部指针设备（含鼠标/触控板/触屏）。
const Set<PointerDeviceKind> kDragDevicesAll = {
  PointerDeviceKind.mouse,
  PointerDeviceKind.trackpad,
  PointerDeviceKind.touch,
  PointerDeviceKind.stylus,
  PointerDeviceKind.invertedStylus,
  PointerDeviceKind.unknown,
};

/// Win11 Fluent 2 风格滚动行为：默认挂载 [FluentScrollbar]，禁用拉伸/发光过冲。
class FluentScrollBehavior extends ScrollBehavior {
  const FluentScrollBehavior({this.showScrollbars = true});

  final bool showScrollbars;

  @override
  Set<PointerDeviceKind> get dragDevices => kDragDevicesAll;

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (!showScrollbars) return child;
    return FluentScrollbar(
      controller: details.controller,
      child: child,
    );
  }
}

/// Win11 风格细条滚动条：平时纤细克制，悬停/拖动时略微加粗清晰可见。
class FluentScrollbar extends StatefulWidget {
  const FluentScrollbar({
    super.key,
    required this.child,
    this.controller,
    this.thumbVisibility,
    this.notificationPredicate = defaultScrollNotificationPredicate,
    this.thickness = 4,
    this.hoverThickness = 7,
  });

  final Widget child;
  final ScrollController? controller;
  final bool? thumbVisibility;
  final ScrollNotificationPredicate notificationPredicate;
  final double thickness;
  final double hoverThickness;

  @override
  State<FluentScrollbar> createState() => _FluentScrollbarState();
}

class _FluentScrollbarState extends State<FluentScrollbar> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final thumbColor = _hovered
        ? tokens.textPrimary.withValues(alpha: tokens.isDark ? 0.50 : 0.40)
        : tokens.textPrimary.withValues(alpha: tokens.isDark ? 0.28 : 0.22);
    return MouseRegion(
      opaque: false,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: RawScrollbar(
        controller: widget.controller,
        thumbVisibility: widget.thumbVisibility,
        notificationPredicate: widget.notificationPredicate,
        thickness: _hovered ? widget.hoverThickness : widget.thickness,
        radius: const Radius.circular(4),
        crossAxisMargin: 2,
        mainAxisMargin: 2,
        thumbColor: thumbColor,
        fadeDuration: const Duration(milliseconds: 180),
        timeToFade: const Duration(milliseconds: 900),
        child: widget.child,
      ),
    );
  }
}

/// 把任意超宽子件包进可横向滚动的桌面视口。
class DesktopHScroll extends StatefulWidget {
  const DesktopHScroll({
    super.key,
    required this.child,
    this.controller,
    this.physics,
    this.wheelRequiresModifier = true,
    this.showScrollbar = true,
  });

  final Widget child;
  final ScrollController? controller;
  final ScrollPhysics? physics;
  final bool wheelRequiresModifier;
  final bool showScrollbar;

  @override
  State<DesktopHScroll> createState() => DesktopHScrollState();
}

class DesktopHScrollState extends State<DesktopHScroll> {
  late final ScrollController _own = ScrollController();

  ScrollController get _controller => widget.controller ?? _own;

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (!_controller.hasClients) return;
    final mods = HardwareKeyboard.instance;
    if (mods.isControlPressed) return;
    final delta = event.scrollDelta.dy;
    if (delta == 0) return;
    final shift = mods.isShiftPressed;
    if (widget.wheelRequiresModifier && !shift) return;
    if (!widget.wheelRequiresModifier && shift) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (resolved) {
      if (!mounted || !_controller.hasClients) return;
      final scroll = resolved as PointerScrollEvent;
      final position = _controller.position;
      if (!position.hasContentDimensions) return;
      final target = (position.pixels + scroll.scrollDelta.dy).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      _controller.jumpTo(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(
      context,
    ).copyWith(dragDevices: kDragDevicesAll, scrollbars: false);
    final viewport = Listener(
      onPointerSignal: _onPointerSignal,
      child: SingleChildScrollView(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        physics: widget.physics,
        child: widget.child,
      ),
    );
    return DesktopHScrollControllerScope(
      controller: _controller,
      child: ScrollConfiguration(
        behavior: behavior,
        child: widget.showScrollbar
            ? FluentScrollbar(
                controller: _controller,
                notificationPredicate: (notification) =>
                    notification.depth == 0,
                child: viewport,
              )
            : viewport,
      ),
    );
  }
}

/// 向子树暴露所属横向滚动视口的控制器。
class DesktopHScrollControllerScope extends InheritedWidget {
  const DesktopHScrollControllerScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final ScrollController controller;

  static ScrollController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<DesktopHScrollControllerScope>()
      ?.controller;

  @override
  bool updateShouldNotify(DesktopHScrollControllerScope oldWidget) =>
      oldWidget.controller != controller;
}
