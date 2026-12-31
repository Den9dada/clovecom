/// Fluent 2 桌面滚动条与滚动行为（纯 `flutter/widgets.dart` `RawScrollbar` 实现）。
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/fluent_theme.dart';
import 'stable_scrollbar_model.dart';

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

/// Win11 风格细条滚动条：平时纤细克制，仅当指针悬停在滚动条命中区时加粗清晰可见。
///
/// 继承 [RawScrollbar] 与 [RawScrollbarState]，复用其内置命中区悬停事件，
/// 避免在外层包裹整个滚动内容区域导致鼠标跨面板移动时触发无意义重建。
class FluentScrollbar extends RawScrollbar {
  const FluentScrollbar({
    super.key,
    required super.child,
    super.controller,
    super.thumbVisibility,
    super.notificationPredicate = defaultScrollNotificationPredicate,
    double thickness = 4,
    this.hoverThickness = 7,
    super.minThumbLength = StableScrollbarThumbModel.defaultMinThumbLength,
  }) : super(
         thickness: thickness,
         radius: const Radius.circular(4),
         crossAxisMargin: 2,
         mainAxisMargin: 2,
         fadeDuration: const Duration(milliseconds: 180),
         timeToFade: const Duration(milliseconds: 900),
       );

  final double hoverThickness;

  @override
  RawScrollbarState<FluentScrollbar> createState() => _FluentScrollbarState();
}

class _FluentScrollbarState extends RawScrollbarState<FluentScrollbar> {
  static const _hoverDuration = Duration(milliseconds: 140);

  bool _hovered = false;
  bool _draggingThumb = false;
  late final AnimationController _hoverController = AnimationController(
    vsync: this,
    duration: _hoverDuration,
  )..addListener(updateScrollbarPainter);
  late final Animation<double> _hoverCurve = CurvedAnimation(
    parent: _hoverController,
    curve: Curves.easeOutCubic,
  );
  late final StableScrollbarThumbModel _thumbModel = StableScrollbarThumbModel(
    minThumbLength: widget.minThumbLength,
  );

  @override
  void dispose() {
    _hoverController.dispose();
    super.dispose();
  }

  Color _resolveThumbColor() {
    final tokens = context.fluentTokens;
    return Color.lerp(tokens.scrollbar, tokens.scrollbarActive, _hoverCurve.value) ??
        tokens.scrollbar;
  }

  @override
  void updateScrollbarPainter() {
    super.updateScrollbarPainter();
    final baseThickness = widget.thickness ?? 4.0;
    final currentThickness =
        baseThickness +
        (widget.hoverThickness - baseThickness) * _hoverCurve.value;
    scrollbarPainter
      ..color = _resolveThumbColor()
      ..thickness = currentThickness;
  }

  @override
  void handleThumbPressStart(Offset localPosition) {
    _draggingThumb = true;
    _thumbModel.beginDrag();
    super.handleThumbPressStart(localPosition);
  }

  @override
  void handleThumbPressEnd(Offset localPosition, Velocity velocity) {
    _draggingThumb = false;
    super.handleThumbPressEnd(localPosition, velocity);
    _thumbModel.endDrag();
  }

  void _applyStabilizedMetrics(ScrollMetrics metrics) {
    if (!mounted || _draggingThumb) return;
    // 拖拽期间完全放行 RawScrollbarState 真实 metrics，保证 getTrackToScroll 1:1 精准跟手；
    // 非拖拽时仅在变高列表估算抖动产生实质差异时才覆盖，避免定高列表每帧重复重绘。
    final stabilized = _thumbModel.stabilizeMetrics(metrics);
    if (identical(stabilized, metrics) ||
        (stabilized.maxScrollExtent - metrics.maxScrollExtent).abs() < 1.0) {
      return;
    }
    scrollbarPainter.update(stabilized, stabilized.axisDirection);
  }

  @override
  Widget build(BuildContext context) {
    // 1. 屏蔽子树 ScrollBehavior 自动再套一层滚动条，消除显式 FluentScrollbar(child: ListView) 时的双层重影；
    // 2. 外层 NotificationListener 在 RawScrollbarState 内层 listener 之后同步执行：
    //    用平滑/拖拽锁定后的稳定度量覆盖 scrollbarPainter，绝不篡改原始通知本身。
    final childBehavior = ScrollConfiguration.of(
      context,
    ).copyWith(scrollbars: false);
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        if (widget.notificationPredicate(
          ScrollUpdateNotification(
            metrics: notification.metrics,
            context: notification.context,
            depth: notification.depth,
          ),
        )) {
          _applyStabilizedMetrics(notification.metrics);
        }
        return false;
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (widget.notificationPredicate(notification)) {
            _applyStabilizedMetrics(notification.metrics);
          }
          return false;
        },
        child: ScrollConfiguration(
          behavior: childBehavior,
          child: super.build(context),
        ),
      ),
    );
  }

  @override
  void handleHover(PointerHoverEvent event) {
    super.handleHover(event);
    final hit = isPointerOverScrollbar(
      event.position,
      event.kind,
      forHover: true,
    );
    if (hit != _hovered) {
      _hovered = hit;
      if (context.softwareRendering) {
        _hoverController.value = _hovered ? 1.0 : 0.0;
      } else if (_hovered) {
        _hoverController.forward();
      } else {
        _hoverController.reverse();
      }
    }
  }

  @override
  void handleHoverExit(PointerExitEvent event) {
    super.handleHoverExit(event);
    if (_hovered) {
      _hovered = false;
      if (context.softwareRendering) {
        _hoverController.value = 0.0;
      } else {
        _hoverController.reverse();
      }
    }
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
