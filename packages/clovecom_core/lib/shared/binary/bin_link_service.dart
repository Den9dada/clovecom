import 'dart:typed_data';

import 'bin_link_segment.dart';
import 'byte_source.dart';
import '../checksum/crc_params.dart';
import '../checksum/crc32_combine.dart';
import '../checksum/crc_calculator.dart';

/// 同一次规划的布局、诊断、统计与虚拟输出镜像，冲突时没有旧输出。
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
        error: error,
      );
    }

    // 将基底插入段与覆盖补丁段展平为有序不重叠的零拷贝切片，
    // 保持 VirtualBinImage O(切片数) 内存与闭式 CRC32 合成能力。
    final slices = _flattenSegments(
      [for (final e in insertEntries) e.value],
      overwriteSegments,
    );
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
    );
  }

  /// 将有序不重叠的插入段与按先后优先级叠写的覆盖段展平为互不重叠的有序零拷贝切片。
  static List<BinLinkSegment> _flattenSegments(
    List<BinLinkSegment> insertSegments,
    List<BinLinkSegment> overwriteSegments,
  ) {
    var slices = <BinLinkSegment>[
      for (final s in insertSegments)
        if (s.bytes.isNotEmpty) s,
    ];
    for (final patch in overwriteSegments) {
      final pStart = patch.address;
      final pEnd = patch.endAddress;
      if (pEnd <= pStart) continue;
      final next = <BinLinkSegment>[];
      var insertedPatch = false;
      for (final s in slices) {
        final sStart = s.address;
        final sEnd = s.endAddress;
        if (sEnd <= pStart) {
          next.add(s);
        } else if (sStart >= pEnd) {
          if (!insertedPatch) {
            next.add(patch);
            insertedPatch = true;
          }
          next.add(s);
        } else {
          if (sStart < pStart) {
            next.add(_sliceSegment(s, sStart, pStart));
          }
          if (!insertedPatch) {
            next.add(patch);
            insertedPatch = true;
          }
          if (sEnd > pEnd) {
            next.add(_sliceSegment(s, pEnd, sEnd));
          }
        }
      }
      if (!insertedPatch) {
        next.add(patch);
      }
      slices = next;
    }
    return slices;
  }

  static BinLinkSegment _sliceSegment(
    BinLinkSegment seg,
    int startAddr,
    int endAddr,
  ) {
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
