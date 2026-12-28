import 'package:clovecom_core/shared/binary/bin_link_segment.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';

/// 高色相分离度的 BIN 片段区分色板（按大跨度色相交错排列，浅/深模式分别校准对比度）。
const _kLightSegmentPalette = <Color>[
  Color(0xFF2563EB), // 亮蓝
  Color(0xFF059669), // 翠绿
  Color(0xFF7C3AED), // 紫罗兰
  Color(0xFFD97706), // 琥珀橙
  Color(0xFFDB2777), // 玫红
  Color(0xFF0891B2), // 青碧
  Color(0xFFDC2626), // 赤红
  Color(0xFF4F46E5), // 靛蓝
];

const _kDarkSegmentPalette = <Color>[
  Color(0xFF60A5FA), // 亮蓝
  Color(0xFF34D399), // 翠绿
  Color(0xFFA78BFA), // 紫罗兰
  Color(0xFFFBBF24), // 琥珀黄
  Color(0xFFF472B6), // 亮玫红
  Color(0xFF22D3EE), // 亮青
  Color(0xFFF87171), // 亮红
  Color(0xFF818CF8), // 亮靛蓝
];

/// 按片段绑定的稳定 `colorIndex` 获取高对比区分色（换位不变色）。
Color binLinkSegmentColor(int colorIndex, {FluentDesignTokens? tokens}) {
  final isDark = tokens?.isDark ?? false;
  final palette = isDark ? _kDarkSegmentPalette : _kLightSegmentPalette;
  return palette[colorIndex.abs() % palette.length];
}

/// 解析片段最终展示颜色：
/// - 插入段使用自身绑定的 `colorIndex`；
/// - 覆盖段优先继承其所覆盖的目标插入段颜色（先匹配起点所在插入段，其次匹配任意相交插入段），
///   未落在任何插入段上时回退为自身 `colorIndex`。
Color resolveBinLinkSegmentColor(
  BinLinkSegment seg,
  List<BinLinkSegment> allSegments, {
  FluentDesignTokens? tokens,
}) {
  if (!seg.isOverwrite) {
    return binLinkSegmentColor(seg.colorIndex, tokens: tokens);
  }
  BinLinkSegment? overlapHost;
  for (final candidate in allSegments) {
    if (!candidate.enabled ||
        candidate.isOverwrite ||
        candidate.bytes.isEmpty) {
      continue;
    }
    if (seg.address >= candidate.address && seg.address < candidate.endAddress) {
      return binLinkSegmentColor(candidate.colorIndex, tokens: tokens);
    }
    if (overlapHost == null &&
        seg.bytes.isNotEmpty &&
        seg.address < candidate.endAddress &&
        seg.endAddress > candidate.address) {
      overlapHost = candidate;
    }
  }
  if (overlapHost != null) {
    return binLinkSegmentColor(overlapHost.colorIndex, tokens: tokens);
  }
  return binLinkSegmentColor(seg.colorIndex, tokens: tokens);
}

/// 本应用自动填充字节的高对比纯文本高亮色（与常规正文与地址列均保持高辨识度）。
Color binLinkFillHighlightColor(FluentDesignTokens tokens) =>
    tokens.isDark ? const Color(0xFFFF6BB5) : const Color(0xFFD61F69);

/// 计算 `[baseAddress, endAddress)` 内所有自动填充区间（半开区间 `[start, end)`，
/// 统一覆盖段前间隙、段间间隙与段尾对齐填充）。
List<({int start, int end})> computeBinLinkFillIntervals(
  List<BinLinkSegment> segments,
  int baseAddress,
  int endAddress,
) {
  if (endAddress <= baseAddress) return const [];
  final dataRanges = <({int start, int end})>[
    for (final s in segments)
      if (s.enabled && s.bytes.isNotEmpty)
        (
          start: s.address.clamp(baseAddress, endAddress),
          end: s.endAddress.clamp(baseAddress, endAddress),
        ),
  ].where((r) => r.end > r.start).toList()
    ..sort((a, b) => a.start.compareTo(b.start));

  final fills = <({int start, int end})>[];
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
  return fills;
}
