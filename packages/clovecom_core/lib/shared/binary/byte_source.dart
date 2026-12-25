import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'bin_link_segment.dart';

/// 只读随机访问与分块流式字节源接缝。
///
/// 供十六进制查看器、流式文件导出与增量校验统一消费，
/// 避免高地址稀疏 BIN 拼接规划或大固件文档为满足 `List<int>` 契约而提前全量物化。
abstract interface class ByteSource {
  int get length;
  bool get isEmpty;
  bool get isNotEmpty;

  /// 随机读取指定偏移的单字节（0..255）。
  int byteAt(int index);

  /// 将 `[start, end)` 区间拷贝到 `dst[dstOffset ..]`。
  void copyRange(int start, int end, Uint8List dst, [int dstOffset = 0]);

  /// 读取 `[start, end)` 区间为紧凑 `Uint8List`。
  Uint8List readRange(int start, int end);

  /// 按 `chunkSize` 分块流式输出全部字节。
  Stream<Uint8List> openStream({int chunkSize = 65536});

  /// 按 `chunkSize` 分块写入目标 `StreamSink`。
  Future<void> writeToSink(
    StreamSink<List<int>> sink, {
    int chunkSize = 65536,
  });

  /// 返回轻量只读 `List<int>` 视图适配器，不分配底层拷贝。
  List<int> asListView();

  /// 显式物化为连续 `Uint8List`（仅用于小规模测试或明确需要连续缓冲的场景）。
  Uint8List materialize();
}

abstract base class _BaseByteSource implements ByteSource {
  const _BaseByteSource();

  @override
  bool get isEmpty => length == 0;

  @override
  bool get isNotEmpty => length > 0;

  @override
  Uint8List readRange(int start, int end) {
    RangeError.checkValidRange(start, end, length);
    final count = end - start;
    if (count == 0) return Uint8List(0);
    final out = Uint8List(count);
    copyRange(start, end, out, 0);
    return out;
  }

  @override
  Stream<Uint8List> openStream({int chunkSize = 65536}) async* {
    if (chunkSize <= 0) {
      throw ArgumentError.value(chunkSize, 'chunkSize', '分块大小必须大于 0');
    }
    var offset = 0;
    while (offset < length) {
      final end = math.min(offset + chunkSize, length);
      yield readRange(offset, end);
      offset = end;
    }
  }

  @override
  Future<void> writeToSink(
    StreamSink<List<int>> sink, {
    int chunkSize = 65536,
  }) async {
    if (chunkSize <= 0) {
      throw ArgumentError.value(chunkSize, 'chunkSize', '分块大小必须大于 0');
    }
    if (length == 0) return;
    final step = math.min(chunkSize, length);
    var offset = 0;
    while (offset < length) {
      final end = math.min(offset + step, length);
      final chunk = Uint8List(end - offset);
      copyRange(offset, end, chunk, 0);
      sink.add(chunk);
      offset = end;
    }
  }

  @override
  List<int> asListView() => _ByteSourceListView(this);

  @override
  Uint8List materialize() => readRange(0, length);
}

/// 空字节源常量适配器。
final class EmptyByteSource extends _BaseByteSource {
  const EmptyByteSource();

  @override
  int get length => 0;

  @override
  int byteAt(int index) => throw RangeError.index(index, this);

  @override
  void copyRange(int start, int end, Uint8List dst, [int dstOffset = 0]) {
    RangeError.checkValidRange(start, end, 0);
  }

  @override
  List<int> asListView() => const <int>[];
}

/// 连续内存字节源适配器。
final class MemoryByteSource extends _BaseByteSource {
  MemoryByteSource(List<int> bytes)
    : _bytes = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);

  final Uint8List _bytes;

  @override
  int get length => _bytes.length;

  @override
  int byteAt(int index) => _bytes[index];

  @override
  void copyRange(int start, int end, Uint8List dst, [int dstOffset = 0]) {
    RangeError.checkValidRange(start, end, _bytes.length);
    dst.setRange(dstOffset, dstOffset + (end - start), _bytes, start);
  }

  @override
  List<int> asListView() => _bytes.asUnmodifiableView();
}

/// 虚拟 BIN 拼接镜像适配器：仅持有有序不重叠的启用片段与填充字节。
///
/// 内存占用恒为 `O(段数)` 而非 `O(layoutEndAddress)`，支持 `O(log S)` 单字节随机读取、
/// 区间批量填充/拷贝与 64 KiB 分块流式落盘。
final class VirtualBinImage extends _BaseByteSource {
  VirtualBinImage({
    required List<BinLinkSegment> sortedSegments,
    required int fillByte,
    required this.length,
  }) : _segments = List<BinLinkSegment>.unmodifiable(sortedSegments),
       _fillByte = fillByte & 0xFF;

  final List<BinLinkSegment> _segments;
  final int _fillByte;
  late final List<int> _listView = _ByteSourceListView(this);

  @override
  final int length;

  int get fillByte => _fillByte;
  int get segmentCount => _segments.length;

  @override
  List<int> asListView() => _listView;

  @override
  int byteAt(int index) {
    RangeError.checkValidIndex(index, this);
    final segIndex = _findSegmentIndex(index);
    if (segIndex < 0) return _fillByte;
    final seg = _segments[segIndex];
    return seg.bytes[index - seg.address] & 0xFF;
  }

  @override
  void copyRange(int start, int end, Uint8List dst, [int dstOffset = 0]) {
    RangeError.checkValidRange(start, end, length);
    final count = end - start;
    if (count == 0) return;
    dst.fillRange(dstOffset, dstOffset + count, _fillByte);
    if (_segments.isEmpty) return;

    var segIndex = _lowerBoundSegment(start);
    while (segIndex < _segments.length) {
      final seg = _segments[segIndex];
      if (seg.address >= end) break;
      final segEnd = seg.address + seg.bytes.length;
      if (segEnd > start) {
        final copyStart = math.max(start, seg.address);
        final copyEnd = math.min(end, segEnd);
        dst.setRange(
          dstOffset + (copyStart - start),
          dstOffset + (copyEnd - start),
          seg.bytes,
          copyStart - seg.address,
        );
      }
      segIndex++;
    }
  }

  int _findSegmentIndex(int address) {
    var lo = 0;
    var hi = _segments.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final seg = _segments[mid];
      if (address < seg.address) {
        hi = mid - 1;
      } else if (address >= seg.address + seg.bytes.length) {
        lo = mid + 1;
      } else {
        return mid;
      }
    }
    return -1;
  }

  /// 返回首个 `seg.address + seg.bytes.length > start` 的段下标。
  int _lowerBoundSegment(int start) {
    var lo = 0;
    var hi = _segments.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      final seg = _segments[mid];
      if (seg.address + seg.bytes.length <= start) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }
}

/// 多段零拷贝拼接字节源适配器（供多文件 CRC 预览等场景复用，不拼接新大数组）。
final class ConcatByteSource extends _BaseByteSource {
  ConcatByteSource(List<List<int>> parts)
    : _parts = List<List<int>>.unmodifiable(
        parts.where((p) => p.isNotEmpty),
      ),
      _offsets = _buildOffsets(parts);

  final List<List<int>> _parts;
  final List<int> _offsets;
  late final List<int> _listView = _ByteSourceListView(this);

  static List<int> _buildOffsets(List<List<int>> parts) {
    final offsets = <int>[];
    var total = 0;
    for (final p in parts) {
      if (p.isEmpty) continue;
      offsets.add(total);
      total += p.length;
    }
    offsets.add(total);
    return List<int>.unmodifiable(offsets);
  }

  @override
  int get length => _offsets.last;

  @override
  List<int> asListView() => _listView;

  @override
  int byteAt(int index) {
    RangeError.checkValidIndex(index, this);
    var lo = 0;
    var hi = _parts.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (index < _offsets[mid]) {
        hi = mid - 1;
      } else if (index >= _offsets[mid + 1]) {
        lo = mid + 1;
      } else {
        return _parts[mid][index - _offsets[mid]] & 0xFF;
      }
    }
    throw RangeError.index(index, this);
  }

  @override
  void copyRange(int start, int end, Uint8List dst, [int dstOffset = 0]) {
    RangeError.checkValidRange(start, end, length);
    var cursor = start;
    var dstCursor = dstOffset;
    for (var i = 0; i < _parts.length && cursor < end; i++) {
      final partStart = _offsets[i];
      final partEnd = _offsets[i + 1];
      if (partEnd <= cursor) continue;
      final copyEnd = math.min(end, partEnd);
      final len = copyEnd - cursor;
      dst.setRange(dstCursor, dstCursor + len, _parts[i], cursor - partStart);
      dstCursor += len;
      cursor = copyEnd;
    }
  }
}

/// 供 `HexAsciiViewer` 等只读查看器零拷贝消费的 `List<int>` 轻量视图适配器。
final class _ByteSourceListView extends ListBase<int> {
  _ByteSourceListView(this._source);

  final ByteSource _source;

  @override
  int get length => _source.length;

  @override
  set length(int newLength) {
    throw UnsupportedError('ByteSource 只读视图不支持修改长度');
  }

  @override
  int operator [](int index) => _source.byteAt(index);

  @override
  void operator []=(int index, int value) {
    throw UnsupportedError('ByteSource 只读视图不支持写入');
  }
}
