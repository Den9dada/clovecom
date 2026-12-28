import 'dart:math' as math;

import 'package:clovecom_core/shared/binary/bin_link_segment.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import 'bin_link_segment_colors.dart';

class BinLinkSegmentLayout extends StatelessWidget {
  const BinLinkSegmentLayout({
    super.key,
    required this.segments,
    required this.previewBaseAddress,
    required this.previewEndAddress,
    required this.overlappingPairs,
    required this.layoutRevision,
  });

  final List<BinLinkSegment> segments;
  final int previewBaseAddress;
  final int previewEndAddress;
  final List<({int i, int j})> overlappingPairs;
  final int layoutRevision;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;

    return FluentCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: tokens.bgSidebar,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(7),
              ),
              border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
            ),
            child: Row(
              children: [
                Icon(
                  FluentAppIcons.map,
                  size: 14,
                  color: tokens.accentPrimary,
                ),
                const SizedBox(width: 6),
                Text(
                  'Segment Layout',
                  style: fluentText(
                    size: FluentFontSizes.bodySm,
                    weight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                const Spacer(),
                Text(
                  '0x${previewBaseAddress.toRadixString(16).toUpperCase()}',
                  style: fluentMono(
                    size: FluentFontSizes.bodyXs,
                    color: tokens.textSecondary,
                  ),
                ),
                Text(
                  ' ~ ',
                  style: fluentText(
                    size: FluentFontSizes.bodyXs,
                    color: tokens.textSecondary,
                  ),
                ),
                Text(
                  '0x${previewEndAddress.toRadixString(16).toUpperCase()}',
                  style: fluentMono(
                    size: FluentFontSizes.bodyXs,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return CustomPaint(
                    size: Size(constraints.maxWidth, constraints.maxHeight),
                    painter: _SegmentLayoutPainter(
                      segments: segments,
                      baseAddress: previewBaseAddress,
                      endAddress: previewEndAddress,
                      overlappingPairs: overlappingPairs,
                      layoutRevision: layoutRevision,
                      bgColor: tokens.bgCanvas,
                      textColor: tokens.textPrimary,
                      subtleColor: tokens.textSecondary,
                      errorColor: tokens.statusError,
                      tokens: tokens,
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentLayoutPainter extends CustomPainter {
  _SegmentLayoutPainter({
    required this.segments,
    required this.baseAddress,
    required this.endAddress,
    required this.overlappingPairs,
    required this.layoutRevision,
    required this.bgColor,
    required this.textColor,
    required this.subtleColor,
    required this.errorColor,
    required this.tokens,
  });

  final List<BinLinkSegment> segments;
  final int baseAddress;
  final int endAddress;
  final List<({int i, int j})> overlappingPairs;
  final int layoutRevision;
  final Color bgColor;
  final Color textColor;
  final Color subtleColor;
  final Color errorColor;
  final FluentDesignTokens tokens;

  static const _barH = 24.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final hasEnabled = segments.any((s) => s.enabled);
    if (!hasEnabled) {
      _drawEmpty(canvas, size);
      return;
    }

    final totalRange = endAddress - baseAddress;
    if (totalRange <= 0) return;

    final centerY = size.height / 2;
    final y = centerY - _barH / 2;

    // 绘制轴线
    final axisPaint = Paint()
      ..color = subtleColor.withValues(alpha: 0.3)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, centerY), Offset(size.width, centerY), axisPaint);

    // 1. 统一绘制所有自动填充区间色块（包含段间间隙、段前/段尾与对齐填充）
    final fillIntervals = computeBinLinkFillIntervals(
      segments,
      baseAddress,
      endAddress,
    );
    final fillTint = binLinkFillHighlightColor(tokens);
    final fillBgPaint = Paint()..color = fillTint.withValues(alpha: 0.14);
    final fillHatchPaint = Paint()
      ..color = fillTint.withValues(alpha: 0.36)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    final minGapW = math.min(1.5, size.width);
    for (final gap in fillIntervals) {
      final rawX = (gap.start - baseAddress) / totalRange * size.width;
      final rawW = (gap.end - gap.start) / totalRange * size.width;
      final gw = rawW.clamp(minGapW, size.width).toDouble();
      final gx = rawX.clamp(0.0, math.max(0.0, size.width - gw)).toDouble();
      final gapRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(gx, y, gw, _barH),
        const Radius.circular(3),
      );
      canvas.drawRRect(gapRect, fillBgPaint);
      canvas.save();
      canvas.clipRRect(gapRect);
      for (var hx = gx - _barH; hx < gx + gw + _barH; hx += 6) {
        canvas.drawLine(
          Offset(hx, y + _barH),
          Offset(hx + _barH * 0.6, y),
          fillHatchPaint,
        );
      }
      canvas.restore();
    }

    // 2. 分层绘制有效数据分段块与地址标注：先绘制插入基底段，再在顶层叠绘覆盖段（加细描边区分层级）
    final drawOrder = <int>[
      for (var i = 0; i < segments.length; i++)
        if (segments[i].enabled && !segments[i].isOverwrite) i,
      for (var i = 0; i < segments.length; i++)
        if (segments[i].enabled && segments[i].isOverwrite) i,
    ];
    final minDataW = math.min(2.0, size.width);
    for (final i in drawOrder) {
      final s = segments[i];
      if (s.bytes.isEmpty) continue;
      final rawX = (s.address - baseAddress) / totalRange * size.width;
      final rawW = s.bytes.length / totalRange * size.width;
      final dataW = rawW.clamp(minDataW, size.width).toDouble();
      final x = rawX.clamp(0.0, math.max(0.0, size.width - dataW)).toDouble();

      final isOverlapping =
          !s.isOverwrite &&
          overlappingPairs.any((p) => i == p.i || i == p.j);
      final color = isOverlapping
          ? errorColor
          : resolveBinLinkSegmentColor(s, segments, tokens: tokens);

      // 分段数据块
      final barRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, dataW, _barH),
        const Radius.circular(3),
      );
      canvas.drawRRect(barRect, Paint()..color = color);
      if (s.isOverwrite) {
        canvas.drawRRect(
          barRect,
          Paint()
            ..color = bgColor.withValues(alpha: 0.9)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }

      // 地址标注（块宽足够时画在内部，过窄时单行画在上方避免竖排折行）
      final addrText = '0x${s.address.toRadixString(16).toUpperCase()}';
      if (dataW > 30) {
        final addrTP = TextPainter(
          text: TextSpan(
            text: addrText,
            style: fluentMono(
              size: FluentFontSizes.dataAnnotation,
              color: dataW > 50 ? textColor : subtleColor,
            ),
          ),
          maxLines: 1,
          ellipsis: '…',
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: (dataW - 8).clamp(16.0, double.infinity));
        addrTP.paint(canvas, Offset(x + 4, y + (_barH - addrTP.height) / 2));
        addrTP.dispose();
      } else {
        final addrTP = TextPainter(
          text: TextSpan(
            text: addrText,
            style: fluentMono(
              size: FluentFontSizes.dataAnnotation,
              color: subtleColor,
            ),
          ),
          maxLines: 1,
          textDirection: TextDirection.ltr,
        )..layout();
        final labelX = (x + dataW / 2 - addrTP.width / 2).clamp(
          0.0,
          (size.width - addrTP.width).clamp(0.0, double.infinity),
        );
        addrTP.paint(canvas, Offset(labelX, y - addrTP.height - 2));
        addrTP.dispose();
      }
    }
  }

  void _drawEmpty(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: TextSpan(
        text: '暂无启用的分段',
        style: fluentText(
          color: subtleColor,
          size: FluentFontSizes.bodyMd,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2),
    );
  }

  @override
  bool shouldRepaint(_SegmentLayoutPainter old) =>
      layoutRevision != old.layoutRevision ||
      baseAddress != old.baseAddress ||
      endAddress != old.endAddress ||
      bgColor != old.bgColor ||
      textColor != old.textColor ||
      subtleColor != old.subtleColor ||
      errorColor != old.errorColor ||
      tokens != old.tokens;
}
