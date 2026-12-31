part of 'byte_source.dart';

// 每段占据 [start, 下一段起点)，最后一段延伸到文档末尾。
// 地址空洞使用单字节 FF，裁剪时只移动相位，已公开的快照永不改写。
typedef _Piece = ({int start, Uint8List data, int phase, bool hole});
typedef _InputRecord = ({int offset, Uint8List data});

/// 以不可变片段表示的逻辑字节序列，供 HEX 文档、选区及流式导出共享。
final class SparseBytes extends _BaseByteSource with ListMixin<int> {
  SparseBytes._(this.length, this._pieces);

  final List<_Piece> _pieces;
  static final _erased = Uint8List.fromList([0xFF]);

  @override
  final int length;

  // 显式标记随快照跨 Isolate 传递，不能依赖填充值或静态缓冲区的身份。
  late final bool hasHoles = _pieces.any((piece) => piece.hole);

  /// 合并相邻的有效片段，按地址返回非空半开区间。显式 FF 也属于有效数据。
  Iterable<({int start, int end})> get dataRanges sync* {
    int? start;
    for (final piece in _pieces) {
      if (!piece.hole) {
        start ??= piece.start;
      } else if (start != null) {
        yield (start: start, end: piece.start);
        start = null;
      }
    }
    if (start != null) yield (start: start, end: length);
  }

  /// 输入按文件顺序叠写，未提供内容的地址补 FF。
  factory SparseBytes.fromRecords(
    int length,
    Iterable<({int offset, Uint8List data})> records,
  ) {
    RangeError.checkNotNegative(length, 'length');
    final pieces = <_Piece>[];
    var cursor = 0;
    for (final range in _visibleRanges(length, records)) {
      if (cursor < range.start) {
        pieces.add((start: cursor, data: _erased, phase: 0, hole: true));
      }
      final source = range.source;
      final data = source.data.sublist(
        range.start - source.offset,
        range.end - source.offset,
      );
      pieces.add((start: range.start, data: data, phase: 0, hole: false));
      cursor = range.end;
    }
    if (cursor < length) {
      pieces.add((start: cursor, data: _erased, phase: 0, hole: true));
    }
    return SparseBytes._(length, pieces);
  }

  // 常见 HEX 已按地址排列，直接顺序读取即可。发生交叠时仍须按原文件顺序覆盖。
  static Iterable<VisibleRange<_InputRecord>> _visibleRanges(
    int length,
    Iterable<_InputRecord> records,
  ) sync* {
    if (records is List<_InputRecord>) {
      var ascending = true, descending = true;
      for (var i = 1; i < records.length; i++) {
        final a = records[i - 1], b = records[i];
        if (a.offset + a.data.length > b.offset) ascending = false;
        if (b.offset + b.data.length > a.offset) descending = false;
        if (!ascending && !descending) break;
      }
      if (ascending || descending) {
        final ordered = ascending ? records : records.reversed;
        for (final record in ordered) {
          final start = record.offset;
          final end = start + record.data.length;
          RangeError.checkValidRange(start, end, length);
          if (start < end) yield (start: start, end: end, source: record);
        }
        return;
      }
    }
    final index = OverlayIndex<_InputRecord>();
    for (final record in records) {
      final end = record.offset + record.data.length;
      RangeError.checkValidRange(record.offset, end, length);
      index.write(record.offset, end, record);
    }
    yield* index.ranges;
  }

  factory SparseBytes.repeated(int length, List<int> pattern) {
    RangeError.checkNotNegative(length, 'length');
    if (length == 0) return SparseBytes._(0, const []);
    if (pattern.isEmpty) throw ArgumentError.value(pattern, 'pattern');
    final data = Uint8List.fromList(pattern);
    return SparseBytes._(length, [
      (start: 0, data: data, phase: 0, hole: false),
    ]);
  }

  int _index(int offset) {
    var lo = 0, hi = _pieces.length;
    while (lo + 1 < hi) {
      final mid = (lo + hi) >> 1;
      if (_pieces[mid].start <= offset) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  int _end(int i) => i + 1 == _pieces.length ? length : _pieces[i + 1].start;

  static int _phase(_Piece p, int offset) =>
      (p.phase + offset - p.start) % p.data.length;

  /// 读取指定地址的数据。空洞返回 null，值为 FF 的数据字节返回 0xFF。
  int? dataByteAt(int index) {
    RangeError.checkValidIndex(index, this);
    final p = _pieces[_index(index)];
    return p.hole ? null : p.data[_phase(p, index)];
  }

  @override
  int byteAt(int index) => dataByteAt(index) ?? 0xFF;

  @override
  int operator [](int index) => byteAt(index);

  @override
  void operator []=(int index, int value) => throw UnsupportedError('只读字节快照');

  @override
  set length(int value) => throw UnsupportedError('只读字节快照');

  @override
  List<int> asListView() => this;

  @override
  void copyRange(int start, int end, Uint8List dst, [int dstOffset = 0]) {
    RangeError.checkValidRange(start, end, length);
    RangeError.checkValidRange(dstOffset, dstOffset + end - start, dst.length);
    for (var i = _index(start); start < end; i++) {
      final p = _pieces[i];
      final count = math.min(end, _end(i)) - start;
      final data = p.data;
      if (data.length == 1) {
        dst.fillRange(dstOffset, dstOffset + count, data.first);
      } else {
        final phase = _phase(p, start);
        var copied = math.min(count, data.length - phase);
        dst.setRange(dstOffset, dstOffset + copied, data, phase);
        if (copied < count && phase > 0) {
          final tail = math.min(phase, count - copied);
          dst.setRange(dstOffset + copied, dstOffset + copied + tail, data);
          copied += tail;
        }
        // 已有一个完整周期后直接在目标缓冲内倍增，避免逐字节计算余数。
        while (copied < count) {
          final next = math.min(count, copied * 2);
          dst.setRange(dstOffset + copied, dstOffset + next, dst, dstOffset);
          copied = next;
        }
      }
      start += count;
      dstOffset += count;
    }
  }

  void _append(List<_Piece> out, int from, int to, int destination) {
    for (var i = _index(from); from < to; i++) {
      final p = _pieces[i];
      final phase = _phase(p, from);
      final prev = out.lastOrNull;
      if (prev == null ||
          prev.hole != p.hole ||
          !identical(prev.data, p.data) ||
          _phase(prev, destination) != phase) {
        out.add((start: destination, data: p.data, phase: phase, hole: p.hole));
      }
      final next = math.min(to, _end(i));
      destination += next - from;
      from = next;
    }
  }

  SparseBytes slice(int start, int end) {
    RangeError.checkValidRange(start, end, length);
    final pieces = <_Piece>[];
    _append(pieces, start, end, 0);
    return SparseBytes._(end - start, pieces);
  }

  SparseBytes splice(int start, int removed, SparseBytes inserted) {
    RangeError.checkValidRange(start, start + removed, length);
    final pieces = <_Piece>[];
    _append(pieces, 0, start, 0);
    inserted._append(pieces, 0, inserted.length, start);
    _append(pieces, start + removed, length, start + inserted.length);
    return SparseBytes._(length - removed + inserted.length, pieces);
  }

  /// 精确比较逻辑内容。共享区间直接跳过，不展开空洞或重复填充值。
  bool sameContent(SparseBytes other) {
    if (identical(this, other)) return true;
    if (length != other.length) return false;
    var a = 0, b = 0, pos = 0;
    while (pos < length) {
      final left = _pieces[a], right = other._pieces[b];
      final end = math.min(_end(a), other._end(b));
      final x = _phase(left, pos), y = _phase(right, pos);
      if (!identical(left.data, right.data) || x != y) {
        // 两个周期序列若在两周期长度之和内相同，后续必然相同。
        final limit = math.min(end - pos, left.data.length + right.data.length);
        for (var i = 0; i < limit; i++) {
          if (left.data[(x + i) % left.data.length] !=
              right.data[(y + i) % right.data.length]) {
            return false;
          }
        }
      }
      if (end == _end(a)) a++;
      if (end == other._end(b)) b++;
      pos = end;
    }
    return true;
  }
}
