import 'dart:async';

import 'package:flutter/widgets.dart';

/// 页模块或其子工具的挂载与保活策略。
enum PageRetentionPolicy {
  /// 宿主初始化时立即挂载并持续保活（用于核心常驻页，如首屏默认页）。
  alwaysMounted,

  /// 首次切入前不构建任何 Widget/RenderObject，首次访问后保持挂载不丢状态。
  keepAliveAfterFirstVisit,

  /// 首次切入时构建；切出超过宽限期后卸载释放渲染树，再次切回时重建。
  evictWhenIdle,
}

/// 统一页模块惰性挂载宿主深模块。
///
/// 收敛「首次构建时机」「非活跃页 Ticker/Focus 屏蔽」与「闲置卸载策略」，
/// 替代散落在 `HomeView`、`ToolboxView`、`I2cToolView` 的三层裸 `IndexedStack`，
/// 消除冷启动急切挂载未访问重型页模块（如 `re_editor`、工具箱子页、CH34x 子页）的常驻内存开销。
class PageModuleHost extends StatefulWidget {
  const PageModuleHost({
    super.key,
    required this.activeIndex,
    required this.itemCount,
    required this.itemBuilder,
    this.itemKeyBuilder,
    this.retentionPolicyBuilder,
    this.idleEvictDelay = const Duration(minutes: 2),
    this.wrapWithTickerAndFocus = true,
  }) : assert(itemCount >= 0);

  final int activeIndex;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Key Function(int index)? itemKeyBuilder;
  final PageRetentionPolicy Function(int index)? retentionPolicyBuilder;
  final Duration idleEvictDelay;
  final bool wrapWithTickerAndFocus;

  @override
  State<PageModuleHost> createState() => _PageModuleHostState();
}

class _PageModuleHostState extends State<PageModuleHost> {
  final Set<int> _mountedIndices = <int>{};
  final Map<int, Timer> _evictTimers = <int, Timer>{};

  PageRetentionPolicy _policyFor(int index) =>
      widget.retentionPolicyBuilder?.call(index) ??
      PageRetentionPolicy.keepAliveAfterFirstVisit;

  @override
  void initState() {
    super.initState();
    _syncMountedState(previousActive: null);
  }

  @override
  void didUpdateWidget(covariant PageModuleHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemCount != widget.itemCount) {
      _mountedIndices.removeWhere((i) => i >= widget.itemCount);
      for (final index in _evictTimers.keys.toList()) {
        if (index >= widget.itemCount) {
          _evictTimers.remove(index)?.cancel();
        }
      }
    }
    _syncMountedState(
      previousActive: oldWidget.activeIndex != widget.activeIndex
          ? oldWidget.activeIndex
          : null,
    );
  }

  @override
  void dispose() {
    for (final timer in _evictTimers.values) {
      timer.cancel();
    }
    _evictTimers.clear();
    super.dispose();
  }

  void _syncMountedState({required int? previousActive}) {
    for (var i = 0; i < widget.itemCount; i++) {
      if (_policyFor(i) == PageRetentionPolicy.alwaysMounted) {
        _mountedIndices.add(i);
      }
    }

    final active = widget.activeIndex;
    if (active >= 0 && active < widget.itemCount) {
      _evictTimers.remove(active)?.cancel();
      _mountedIndices.add(active);
    }

    if (previousActive != null &&
        previousActive >= 0 &&
        previousActive < widget.itemCount &&
        previousActive != active &&
        _policyFor(previousActive) == PageRetentionPolicy.evictWhenIdle) {
      _evictTimers.remove(previousActive)?.cancel();
      _evictTimers[previousActive] = Timer(widget.idleEvictDelay, () {
        _evictTimers.remove(previousActive);
        if (!mounted || widget.activeIndex == previousActive) return;
        setState(() {
          _mountedIndices.remove(previousActive);
        });
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.itemCount == 0) {
      return const SizedBox.shrink();
    }
    final safeIndex = widget.activeIndex.clamp(0, widget.itemCount - 1);
    return IndexedStack(
      index: safeIndex,
      children: [
        for (var i = 0; i < widget.itemCount; i++) _buildSlot(context, i, i == safeIndex),
      ],
    );
  }

  Widget _buildSlot(BuildContext context, int index, bool isActive) {
    final key = widget.itemKeyBuilder?.call(index);
    if (!_mountedIndices.contains(index)) {
      return SizedBox.shrink(key: key);
    }
    final child = Builder(
      builder: (ctx) => widget.itemBuilder(ctx, index),
    );
    if (!widget.wrapWithTickerAndFocus) {
      return KeyedSubtree(key: key, child: child);
    }
    return TickerMode(
      key: key,
      enabled: isActive,
      child: ExcludeFocus(excluding: !isActive, child: child),
    );
  }
}
