import 'dart:typed_data';

import 'bin_link_segment.dart';
import 'byte_source.dart';
import 'overlay_index.dart';
import '../checksum/crc_params.dart';
import '../checksum/crc32_combine.dart';
import '../checksum/crc_calculator.dart';

/// 自动填充区间（半开区间 `[start, end)`，统一覆盖段前/段间间隙与段尾对齐填充）。
typedef BinLinkAddressInterval = ({int start, int end});

/// 规范化的片段布局几何描述（按绘制层级排好序，不含 UI 颜色）。
class BinLinkSegmentSpan {
  const BinLinkSegmentSpan({
    required this.segmentIndex,
    required this.name,
    required this.address,
    required this.length,
    required this.isOverwrite,
    required this.resolvedColorIndex,
    required this.isOverlapping,
  });

  final int segmentIndex;
  final String name;
  final int address;
  final int length;
  final bool isOverwrite;
  final int resolvedColorIndex;
  final bool isOverlapping;

  int get endAddress => address + length;
}

/// 同一次规划的布局、诊断、统计、规范几何与虚拟输出镜像，冲突时没有旧输出。
class BinLinkResult {
  const BinLinkResult({
    required this.baseAddress,
    this.image = const EmptyByteSource(),
    this.outputCrc32,
    this.paddingBytes = 0,
    this.enabledCount = 0,
    this.originalSize = 0,
    this.layoutEndAddress = 0,
    this.overlappingPairs = const [],
    this.fillIntervals = const [],
    this.segmentSpans = const [],
    this.error,
  });
  final int baseAddress;
  final ByteSource image;
  final int? outputCrc32;
  final int paddingBytes;
  final int enabledCount;
  final int originalSize;
  final int layoutEndAddress;
  final List<({int i, int j})> overlappingPairs;
  final List<BinLinkAddressInterval> fillIntervals;
  final List<BinLinkSegmentSpan> segmentSpans;
  final String? error;
  bool get canExport => enabledCount > 0 && error == null;
}

class BinLinkService {
  const BinLinkService._();
  static final _crc32Params = CrcPresets.byName('CRC-32').params;
  static int computeSegmentCrc(List<int> bytes) =>
      bytes.isEmpty ? 0 : CrcCalculator.calculate(bytes, _crc32Params);
  static int computeOutputCrc(List<int> bytes) => computeSegmentCrc(bytes);

  static int alignAddress(int address, int alignment) {
    if (alignment <= 0) return address;
    final remainder = address % alignment;
    return remainder == 0 ? address : address + alignment - remainder;
  }

  static List<({int i, int j})> findOverlaps(List<BinLinkSegment> segments) {
    final sorted =
        segments
            .asMap()
            .entries
            .where((e) => e.value.enabled && !e.value.isOverwrite)
            .toList()
          ..sort((a, b) => a.value.address.compareTo(b.value.address));
    return _conflicts(sorted);
  }

  static List<({int i, int j})> _conflicts(
    List<MapEntry<int, BinLinkSegment>> sorted,
  ) {
    final pairs = <({int i, int j})>[];
    for (var i = 0; i < sorted.length; i++) {
      final a = sorted[i];
      if (a.value.alignedEndAddress <= a.value.address) continue;
      for (var j = i + 1; j < sorted.length; j++) {
        final b = sorted[j];
        if (b.value.address >= a.value.alignedEndAddress) break;
        if (b.value.alignedEndAddress > b.value.address) {
          pairs.add((i: a.key, j: b.key));
        }
      }
    }
    return List.unmodifiable(pairs);
  }

  static BinLinkResult plan(
    List<BinLinkSegment> segments, {
    required int fillByte,
    int Function(BinLinkSegment)? segmentCrc,
  }) {
    final enabledEntries = segments
        .asMap()
        .entries
        .where((e) => e.value.enabled)
        .toList();
    final insertEntries =
        enabledEntries.where((e) => !e.value.isOverwrite).toList()
          ..sort((a, b) => a.value.address.compareTo(b.value.address));
    // 覆盖段按列表先后顺序保留：靠后者覆盖靠前者。
    final overwriteSegments = <BinLinkSegment>[
      for (final e in enabledEntries)
        if (e.value.isOverwrite && e.value.bytes.isNotEmpty) e.value,
    ];
    final conflicts = _conflicts(insertEntries);
    final end = enabledEntries.fold<int>(
      0,
      (max, e) =>
          e.value.alignedEndAddress > max ? e.value.alignedEndAddress : max,
    );
    final fillIntervals = _computeFillIntervals(enabledEntries, 0, end);
    final segmentSpans = _buildSegmentSpans(
      segments,
      enabledEntries,
      conflicts,
    );
    String? error;
    if (fillByte < 0 || fillByte > 0xFF) {
      error = '填充值必须是单字节';
    } else if (enabledEntries.any((e) => e.value.address < 0)) {
      error = '地址不能为负数';
    } else if (conflicts.isNotEmpty) {
      error =
          '片段地址重叠: ${conflicts.map((p) => '${segments[p.i].name} 与 ${segments[p.j].name}').join('；')}';
    }
    if (error != null || enabledEntries.isEmpty) {
      final rawSize = enabledEntries.fold<int>(
        0,
        (total, e) => total + e.value.bytes.length,
      );
      return BinLinkResult(
        baseAddress: 0,
        image: const EmptyByteSource(),
        enabledCount: enabledEntries.length,
        originalSize: rawSize,
        layoutEndAddress: end,
        overlappingPairs: conflicts,
        fillIntervals: fillIntervals,
        segmentSpans: segmentSpans,
        error: error,
      );
    }

    // 将基底插入段与覆盖补丁段展平为有序不重叠的零拷贝切片，
    // 保持 VirtualBinImage O(切片数) 内存与闭式 CRC32 合成能力。
    final slices = _flattenSegments([
      for (final e in insertEntries) e.value,
    ], overwriteSegments);
    final effectiveDataSize = slices.fold<int>(
      0,
      (total, s) => total + s.bytes.length,
    );

    final runs = <Crc32Run>[];
    var cursor = 0;
    for (final slice in slices) {
      final addr = slice.address;
      if (addr > cursor) {
        runs.add(Crc32FillRun(byte: fillByte, length: addr - cursor));
      }
      final crc = slice.crc != null
          ? (segmentCrc?.call(slice) ?? slice.crc!)
          : computeSegmentCrc(slice.bytes);
      runs.add(Crc32DataRun(crc: crc, length: slice.bytes.length));
      cursor = addr + slice.bytes.length;
    }
    if (end > cursor) {
      runs.add(Crc32FillRun(byte: fillByte, length: end - cursor));
    }
    final image = VirtualBinImage(
      sortedSegments: slices,
      fillByte: fillByte,
      length: end,
    );
    return BinLinkResult(
      baseAddress: 0,
      image: image,
      outputCrc32: synthesizeCrc32(runs),
      paddingBytes: end - effectiveDataSize,
      enabledCount: enabledEntries.length,
      originalSize: effectiveDataSize,
      layoutEndAddress: end,
      fillIntervals: fillIntervals,
      segmentSpans: segmentSpans,
    );
  }

  /// 解析片段展示色索引：插入段用自身 `colorIndex`，覆盖段优先继承宿主插入段。
  static int resolveSegmentColorIndex(
    BinLinkSegment seg,
    List<BinLinkSegment> allSegments,
  ) {
    if (!seg.isOverwrite) return seg.colorIndex;
    BinLinkSegment? overlapHost;
    for (final candidate in allSegments) {
      if (!candidate.enabled ||
          candidate.isOverwrite ||
          candidate.bytes.isEmpty) {
        continue;
      }
      if (seg.address >= candidate.address &&
          seg.address < candidate.endAddress) {
        return candidate.colorIndex;
      }
      if (overlapHost == null &&
          seg.bytes.isNotEmpty &&
          seg.address < candidate.endAddress &&
          seg.endAddress > candidate.address) {
        overlapHost = candidate;
      }
    }
    return overlapHost?.colorIndex ?? seg.colorIndex;
  }

  static List<BinLinkAddressInterval> _computeFillIntervals(
    List<MapEntry<int, BinLinkSegment>> enabledEntries,
    int baseAddress,
    int endAddress,
  ) {
    if (endAddress <= baseAddress || enabledEntries.isEmpty) return const [];
    final dataRanges = <BinLinkAddressInterval>[
      for (final entry in enabledEntries)
        if (entry.value.bytes.isNotEmpty)
          (
            start: entry.value.address.clamp(baseAddress, endAddress),
            end: entry.value.endAddress.clamp(baseAddress, endAddress),
          ),
    ].where((r) => r.end > r.start).toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    final fills = <BinLinkAddressInterval>[];
    var cursor = baseAddress;
    for (final r in dataRanges) {
      if (r.start > cursor) {
        fills.add((start: cursor, end: r.start));
      }
      if (r.end > cursor) {
        cursor = r.end;
      }
    }
    if (cursor < endAddress) {
      fills.add((start: cursor, end: endAddress));
    }
    return List.unmodifiable(fills);
  }

  static List<BinLinkSegmentSpan> _buildSegmentSpans(
    List<BinLinkSegment> allSegments,
    List<MapEntry<int, BinLinkSegment>> enabledEntries,
    List<({int i, int j})> conflicts,
  ) {
    if (enabledEntries.isEmpty) return const [];
    final conflictSet = <int>{
      for (final p in conflicts) ...[p.i, p.j],
    };
    final ordered = <MapEntry<int, BinLinkSegment>>[
      for (final e in enabledEntries)
        if (!e.value.isOverwrite && e.value.bytes.isNotEmpty) e,
      for (final e in enabledEntries)
        if (e.value.isOverwrite && e.value.bytes.isNotEmpty) e,
    ];
    return List.unmodifiable([
      for (final e in ordered)
        BinLinkSegmentSpan(
          segmentIndex: e.key,
          name: e.value.name,
          address: e.value.address,
          length: e.value.bytes.length,
          isOverwrite: e.value.isOverwrite,
          resolvedColorIndex: resolveSegmentColorIndex(e.value, allSegments),
          isOverlapping: !e.value.isOverwrite && conflictSet.contains(e.key),
        ),
    ]);
  }

  /// 按先后顺序解析覆盖优先级，再与基底归并。紧凑字节数组的切片共享底层存储。
  static List<BinLinkSegment> _flattenSegments(
    List<BinLinkSegment> insertSegments,
    List<BinLinkSegment> overwriteSegments,
  ) {
    final base = <BinLinkSegment>[
      for (final s in insertSegments)
        if (s.bytes.isNotEmpty) s,
    ];
    if (overwriteSegments.isEmpty) return base;

    // 已经有序且互不重叠的连续追加/逆序写入都不需要建立树。
    var ascending = true, descending = true;
    for (var i = 1; i < overwriteSegments.length; i++) {
      final prev = overwriteSegments[i - 1], next = overwriteSegments[i];
      ascending &= prev.endAddress <= next.address;
      descending &= next.endAddress <= prev.address;
      if (!ascending && !descending) break;
    }
    final Iterable<BinLinkSegment> patches;
    if (ascending || descending) {
      patches = ascending ? overwriteSegments : overwriteSegments.reversed;
    } else {
      final index = OverlayIndex<BinLinkSegment>();
      for (final patch in overwriteSegments) {
        index.write(patch.address, patch.endAddress, patch);
      }
      patches = index.ranges.map(
        (r) => _sliceSegment(r.source, r.start, r.end),
      );
    }
    if (base.isEmpty) return patches.toList(growable: false);

    // 两组内部已无重叠，按地址单向归并。只在输出时裁剪基底，避免
    // 逆序补丁逐字节覆盖同一大文件时反复生成剩余部分的切片。
    final result = <BinLinkSegment>[];
    var i = 0;
    var coveredUntil = 0;
    void emitBaseBefore(int? stop) {
      while (i < base.length) {
        final s = base[i];
        if (stop != null && s.address >= stop) break;
        final start = s.address < coveredUntil ? coveredUntil : s.address;
        final clipped = stop != null && s.endAddress > stop;
        final end = clipped ? stop : s.endAddress;
        if (start < end) result.add(_sliceSegment(s, start, end));
        if (clipped) break;
        i++;
      }
    }

    for (final patch in patches) {
      emitBaseBefore(patch.address);
      result.add(patch);
      coveredUntil = patch.endAddress;
    }
    emitBaseBefore(null);
    return result;
  }

  static BinLinkSegment _sliceSegment(
    BinLinkSegment seg,
    int startAddr,
    int endAddr,
  ) {
    if (startAddr == seg.address && endAddr == seg.endAddress) return seg;
    final offset = startAddr - seg.address;
    final length = endAddr - startAddr;
    final raw = seg.bytes;
    final List<int> view = raw is Uint8List
        ? Uint8List.sublistView(raw, offset, offset + length)
        : raw.sublist(offset, offset + length);
    return BinLinkSegment(
      name: seg.name,
      address: startAddr,
      bytes: view,
      isManual: seg.isManual,
      enabled: seg.enabled,
      alignment: 0,
      addressLocked: seg.addressLocked,
      writeMode: seg.writeMode,
      colorIndex: seg.colorIndex,
      crc: null,
    );
  }

  /// 保留原有算法入口，所有规则由规划统一决定。
  static BinLinkResult link(
    List<BinLinkSegment> segments, {
    required int fillByte,
  }) {
    final result = plan(segments, fillByte: fillByte);
    if (result.error != null) {
      if (fillByte < 0 ||
          fillByte > 0xFF ||
          segments.any((s) => s.enabled && s.address < 0)) {
        throw RangeError(result.error);
      }
      throw StateError(result.error!);
    }
    return result;
  }
}
