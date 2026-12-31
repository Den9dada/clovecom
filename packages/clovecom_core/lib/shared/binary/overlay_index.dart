import 'dart:collection';

/// 源数据及其仍然可见的半开区间。裁剪只改变边界，最终输出时才切分源数据。
typedef VisibleRange<T> = ({int start, int end, T source});

/// 按调用顺序叠写，始终保留按地址排序、互不相交的非空区间。
final class OverlayIndex<T> {
  final _ranges = SplayTreeMap<int, VisibleRange<T>>();

  Iterable<VisibleRange<T>> get ranges => _ranges.values;

  void write(int start, int end, T source) {
    if (start >= end) return;
    final previous = _ranges.lastKeyBefore(start);
    if (previous != null) {
      final left = _ranges[previous]!;
      if (left.end > start) {
        _ranges[previous] = (start: previous, end: start, source: left.source);
        if (left.end > end) {
          _ranges[end] = (start: end, end: left.end, source: left.source);
        }
      }
    }

    // 相同起点也要替换。只删除实际相交的节点，尾段越界时留下右侧。
    var key = _ranges.containsKey(start) ? start : _ranges.firstKeyAfter(start);
    while (key != null && key < end) {
      final hit = _ranges.remove(key)!;
      if (hit.end > end) {
        _ranges[end] = (start: end, end: hit.end, source: hit.source);
        break;
      }
      key = _ranges.firstKeyAfter(start);
    }
    _ranges[start] = (start: start, end: end, source: source);
  }
}
