import 'communication_transport.dart';

/// 独占物理资源直至调用方确认连接关闭。
class PhysicalResourceLock {
  final _owners = <({String namespace, String key}), String>{};

  void Function() acquire(InterfaceResource resource, String id) {
    final key = (namespace: resource.namespace, key: resource.key);
    if (_owners[key] case final owner?) {
      throw StateError('${resource.label} 已被连接 $owner 占用');
    }
    _owners[key] = id;
    var released = false;
    return () {
      if (released) return;
      released = true;
      _owners.remove(key);
    };
  }
}
