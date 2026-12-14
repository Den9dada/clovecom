import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'package:clovecom_core/shared/platform/observable.dart';

/// 将纯 Dart `CoreListenable` 桥接为 Flutter `Listenable`，供 GUI 展示层使用。
class CoreListenableAdapter extends ChangeNotifier {
  CoreListenableAdapter(this.source) {
    source.addListener(_forward);
  }

  final CoreListenable source;

  void _forward() {
    if (hasListeners) notifyListeners();
  }

  @override
  void dispose() {
    source.removeListener(_forward);
    super.dispose();
  }
}

/// 将纯 Dart `CoreListenable` 直接用于 Flutter `ListenableBuilder` 风格的组件。
class CoreListenableBuilder extends StatefulWidget {
  const CoreListenableBuilder({
    super.key,
    required this.listenable,
    required this.builder,
    this.child,
  });

  final CoreListenable listenable;
  final TransitionBuilder builder;
  final Widget? child;

  @override
  State<CoreListenableBuilder> createState() => _CoreListenableBuilderState();
}

class _CoreListenableBuilderState extends State<CoreListenableBuilder> {
  @override
  void initState() {
    super.initState();
    widget.listenable.addListener(_handleChange);
  }

  @override
  void didUpdateWidget(covariant CoreListenableBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listenable != widget.listenable) {
      oldWidget.listenable.removeListener(_handleChange);
      widget.listenable.addListener(_handleChange);
    }
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_handleChange);
    super.dispose();
  }

  void _handleChange() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, widget.child);
}

/// 将纯 Dart `CoreChangeNotifier` 接入 `package:provider`，保持 `context.watch/read/select` 零改动。
class CoreChangeNotifierProvider<T extends CoreChangeNotifier?>
    extends InheritedProvider<T> {
  CoreChangeNotifierProvider.value({
    super.key,
    required super.value,
    super.updateShouldNotify,
    super.builder,
    super.child,
  }) : super.value(startListening: _startListening);

  static VoidCallback _startListening(
    InheritedContext<CoreChangeNotifier?> element,
    CoreChangeNotifier? value,
  ) {
    if (value == null) return () {};
    value.addListener(element.markNeedsNotifyDependents);
    return () => value.removeListener(element.markNeedsNotifyDependents);
  }
}

/// 合并任意数量的 Flutter `Listenable` 与纯 Dart `CoreListenable`，无状态、无需手动释放。
Listenable mergeListenables(Iterable<Object?> sources) =>
    _MergedCoreListenable(List<Object?>.of(sources));

class _MergedCoreListenable extends Listenable {
  const _MergedCoreListenable(this._sources);

  final List<Object?> _sources;

  @override
  void addListener(VoidCallback listener) {
    for (final source in _sources) {
      if (source is Listenable) {
        source.addListener(listener);
      } else if (source is CoreListenable) {
        source.addListener(listener);
      }
    }
  }

  @override
  void removeListener(VoidCallback listener) {
    for (final source in _sources) {
      if (source is Listenable) {
        source.removeListener(listener);
      } else if (source is CoreListenable) {
        source.removeListener(listener);
      }
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! _MergedCoreListenable ||
        other._sources.length != _sources.length) {
      return false;
    }
    for (var i = 0; i < _sources.length; i++) {
      if (!identical(_sources[i], other._sources[i])) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(_sources.map(identityHashCode));
}
