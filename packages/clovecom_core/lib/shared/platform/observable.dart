/// 纯 Dart 观察者原语（零 Flutter SDK 依赖），供核心包与 CLI 共享。
typedef CoreVoidCallback = void Function();

/// 可注册/取消无参监听器的对象契约，语义对齐 Flutter `Listenable`。
abstract class CoreListenable {
  const CoreListenable();

  void addListener(CoreVoidCallback listener);
  void removeListener(CoreVoidCallback listener);
}

/// 持有只读值的可观察对象契约，语义对齐 Flutter `ValueListenable<T>`。
abstract class CoreValueListenable<T> extends CoreListenable {
  const CoreValueListenable();

  T get value;
}

/// 纯 Dart 可变通知基类，语义对齐 Flutter `ChangeNotifier`。
class CoreChangeNotifier implements CoreListenable {
  final List<CoreVoidCallback> _listeners = <CoreVoidCallback>[];
  bool _disposed = false;

  bool get hasListeners => _listeners.isNotEmpty;
  bool get isDisposed => _disposed;

  @override
  void addListener(CoreVoidCallback listener) {
    assert(!_disposed, '已释放的 $runtimeType 不允许继续注册监听器。');
    _listeners.add(listener);
  }

  @override
  void removeListener(CoreVoidCallback listener) {
    if (_disposed) return;
    _listeners.remove(listener);
  }

  void notifyListeners() {
    if (_disposed || _listeners.isEmpty) return;
    final snapshot = List<CoreVoidCallback>.of(_listeners);
    for (final listener in snapshot) {
      if (_disposed) break;
      if (_listeners.contains(listener)) {
        listener();
      }
    }
  }

  void dispose() {
    _disposed = true;
    _listeners.clear();
  }
}

/// 纯 Dart 值通知器，语义对齐 Flutter `ValueNotifier<T>`。
class CoreValueNotifier<T> extends CoreChangeNotifier
    implements CoreValueListenable<T> {
  CoreValueNotifier(this._value);

  T _value;

  @override
  T get value => _value;

  set value(T newValue) {
    if (_value == newValue) return;
    _value = newValue;
    notifyListeners();
  }

  @override
  String toString() => '$runtimeType($value)';
}
