import 'dart:collection';

/// 双维度有界环形日志缓冲深模块（同时约束条数上限与估算字节预算）。
///
/// 防止高频短日志耗尽条数槽位，也防止单条超大字符串（如 Lua 通用脚本打印数百 KB 载荷）
/// 在条数未封顶前造成数百 MiB 堆内存膨胀。
class BoundedLogBuffer<T> {
  BoundedLogBuffer({
    required this.maxEntries,
    required this.maxBytes,
    required this.byteEstimator,
  }) : assert(maxEntries > 0),
       assert(maxBytes > 0);

  final int maxEntries;
  final int maxBytes;
  final int Function(T entry) byteEstimator;

  final ListQueue<({T entry, int bytes})> _queue =
      ListQueue<({T entry, int bytes})>();
  int _totalBytes = 0;

  int get length => _queue.length;
  int get totalBytes => _totalBytes;
  bool get isEmpty => _queue.isEmpty;
  bool get isNotEmpty => _queue.isNotEmpty;

  void add(T entry) {
    final rawBytes = byteEstimator(entry);
    final entryBytes = rawBytes < 0 ? 0 : rawBytes;
    _queue.addLast((entry: entry, bytes: entryBytes));
    _totalBytes += entryBytes;
    while (_queue.length > maxEntries ||
        (_totalBytes > maxBytes && _queue.length > 1)) {
      final removed = _queue.removeFirst();
      _totalBytes -= removed.bytes;
    }
  }

  void clear() {
    _queue.clear();
    _totalBytes = 0;
  }

  List<T> toUnmodifiableList() =>
      List<T>.unmodifiable(_queue.map((e) => e.entry));

  Iterable<T> get entries => _queue.map((e) => e.entry);
}
