import 'dart:math' as math;

import 'package:clovecom_core/shared/binary/bin_link_segment.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import 'bin_link_segment_colors.dart';

/// 融合了 BIN 片段色彩映射、纤细精准滚动滑块与左侧分界快跳标记的 Minimap 控件。
///
/// - 左侧刻度槽：在每个片段分界处向左伸出可点击的彩色分界线标记，点击后数据区快速跳转到分界处；
/// - 右侧映射条：支持点击轨道跳转、1:1 指针拖拽滑块与滚轮联动。
class BinLinkMinimap extends StatefulWidget {
  const BinLinkMinimap({
    super.key,
    required this.segments,
    required this.previewBaseAddress,
    required this.previewEndAddress,
    required this.layoutRevision,
    this.scrollController,
    this.onScrollTo,
    this.scrollRatio = 0,
    this.viewportRatio = 1,
    this.width = 44,
  });

  final List<BinLinkSegment> segments;
  final int previewBaseAddress;
  final int previewEndAddress;
  final int layoutRevision;

  /// 可选外部共享滚动控制器；传入后支持点击跳转、滑块拖拽与滚轮联动。
  final ScrollController? scrollController;

  /// 点击右侧分界标记时触发的地址跳转回调。
  final void Function(int address)? onScrollTo;

  /// 兼容无 `scrollController` 时的静态滚动比例（0.0–1.0）。
  final double scrollRatio;
  final double viewportRatio;
  final double width;

  @override
  State<BinLinkMinimap> createState() => _BinLinkMinimapState();
}

typedef _BoundaryMarker = ({int address, Color color, String label});

class _BinLinkMinimapState extends State<BinLinkMinimap> {
  static const double _kHeaderHeight = 36.0;
  static const double _kMinThumbHeight = 10.0;
  static const double _kThumbHitPadding = 8.0;
  static const double _kMarkerGutterWidth = 18.0;

  bool _hoveredTrack = false;
  bool _dragging = false;
  double? _dragThumbOffset;
  double? _dragThumbTop;
  int? _hoveredMarkerIndex;

  double _scrollFraction = 0.0;
  double _viewportRatio = 1.0;

  @override
  void initState() {
    super.initState();
    widget.scrollController?.addListener(_syncFromController);
    _syncFromController(notify: false);
  }

  @override
  void didUpdateWidget(covariant BinLinkMinimap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController?.removeListener(_syncFromController);
      widget.scrollController?.addListener(_syncFromController);
      _syncFromController(notify: false);
    } else if (widget.scrollController == null) {
      _viewportRatio = widget.viewportRatio.clamp(0.0, 1.0);
      final maxRatio = (1.0 - _viewportRatio).clamp(0.0, 1.0);
      _scrollFraction = maxRatio > 0
          ? (widget.scrollRatio / maxRatio).clamp(0.0, 1.0)
          : 0.0;
    } else if (oldWidget.layoutRevision != widget.layoutRevision) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncFromController();
      });
    }
  }

  @override
  void dispose() {
    widget.scrollController?.removeListener(_syncFromController);
    super.dispose();
  }

  void _syncFromController({bool notify = true}) {
    final ctrl = widget.scrollController;
    if (ctrl == null || !ctrl.hasClients) {
      final maxRatio = (1.0 - widget.viewportRatio).clamp(0.0, 1.0);
      final nextFraction = maxRatio > 0
          ? (widget.scrollRatio / maxRatio).clamp(0.0, 1.0)
          : 0.0;
      final nextViewport = widget.viewportRatio.clamp(0.0, 1.0);
      if (nextFraction != _scrollFraction || nextViewport != _viewportRatio) {
        _scrollFraction = nextFraction;
        _viewportRatio = nextViewport;
        if (notify && mounted) setState(() {});
      }
      return;
    }
    final pos = ctrl.position;
    final maxExtent = pos.maxScrollExtent;
    final total = maxExtent + pos.viewportDimension;
    final nextFraction = maxExtent > 0
        ? (pos.pixels / maxExtent).clamp(0.0, 1.0)
        : 0.0;
    final nextViewport = total > 0
        ? (pos.viewportDimension / total).clamp(0.0, 1.0)
        : 1.0;
    if ((nextFraction - _scrollFraction).abs() > 1e-5 ||
        (nextViewport - _viewportRatio).abs() > 1e-5) {
      _scrollFraction = nextFraction;
      _viewportRatio = nextViewport;
      if (notify && mounted) setState(() {});
    }
  }

  bool get _canScroll {
    final ctrl = widget.scrollController;
    if (ctrl != null && ctrl.hasClients) {
      return ctrl.position.maxScrollExtent > 0;
    }
    return _viewportRatio < 0.999;
  }

  List<_BoundaryMarker> _buildMarkers(FluentDesignTokens tokens) {
    final totalRange = widget.previewEndAddress - widget.previewBaseAddress;
    if (totalRange <= 0) return const [];
    final markers = <_BoundaryMarker>[];
    final seenAddresses = <int>{};

    final enabled = [
      for (var i = 0; i < widget.segments.length; i++)
        if (widget.segments[i].enabled) (index: i, seg: widget.segments[i]),
    ]..sort((a, b) => a.seg.address.compareTo(b.seg.address));

    for (final entry in enabled) {
      final seg = entry.seg;
      if (seg.bytes.isEmpty) continue;
      final addr = seg.address;
      if (addr < widget.previewBaseAddress || addr >= widget.previewEndAddress) {
        continue;
      }
      if (seenAddresses.add(addr)) {
        final hex = '0x${addr.toRadixString(16).toUpperCase()}';
        final suffix = seg.isOverwrite ? ' [覆盖]' : '';
        markers.add((
          address: addr,
          color: resolveBinLinkSegmentColor(
            seg,
            widget.segments,
            tokens: tokens,
          ),
          label: '${seg.name}$suffix ($hex)',
        ));
      }
    }
    // 为每个自动填充区间起点提供快跳标记（含对齐填充与段间间隙）
    final fillIntervals = computeBinLinkFillIntervals(
      widget.segments,
      widget.previewBaseAddress,
      widget.previewEndAddress,
    );
    final fillColor = binLinkFillHighlightColor(tokens);
    for (final gap in fillIntervals) {
      if (seenAddresses.add(gap.start)) {
        final hex = '0x${gap.start.toRadixString(16).toUpperCase()}';
        final count = gap.end - gap.start;
        markers.add((
          address: gap.start,
          color: fillColor,
          label: '填充 $count B ($hex)',
        ));
      }
    }
    markers.sort((a, b) => a.address.compareTo(b.address));
    return markers;
  }

  double _markerY(int address, double trackHeight) {
    final totalRange = widget.previewEndAddress - widget.previewBaseAddress;
    if (totalRange <= 0 || trackHeight <= 0) return 0;
    return ((address - widget.previewBaseAddress) / totalRange * trackHeight)
        .clamp(4.0, trackHeight - 4.0);
  }

  int? _hitMarker(
    Offset localPos,
    double trackHeight,
    List<_BoundaryMarker> markers,
  ) {
    if (localPos.dx > _kMarkerGutterWidth + 2 || markers.isEmpty) return null;
    int? bestIdx;
    var bestDist = 10.0;
    for (var i = 0; i < markers.length; i++) {
      final dist = (localPos.dy - _markerY(markers[i].address, trackHeight))
          .abs();
      if (dist <= bestDist) {
        bestDist = dist;
        bestIdx = i;
      }
    }
    return bestIdx;
  }

  double _thumbHeight(double trackHeight) {
    if (trackHeight <= 0) return 0;
    final minH = trackHeight < _kMinThumbHeight
        ? trackHeight
        : _kMinThumbHeight;
    return (_viewportRatio * trackHeight).clamp(minH, trackHeight);
  }

  double _thumbTop(double trackHeight) {
    final thumbH = _thumbHeight(trackHeight);
    final travel = (trackHeight - thumbH).clamp(0.0, double.infinity);
    if (_dragging && _dragThumbTop != null) {
      return _dragThumbTop!.clamp(0.0, travel);
    }
    return (_scrollFraction * travel).clamp(0.0, travel);
  }

  void _jumpToThumbTop(double nextTop, double trackHeight) {
    final ctrl = widget.scrollController;
    if (ctrl == null || !ctrl.hasClients) return;
    final maxExtent = ctrl.position.maxScrollExtent;
    if (maxExtent <= 0) return;
    final thumbH = _thumbHeight(trackHeight);
    final travel = (trackHeight - thumbH).clamp(0.0, double.infinity);
    final clampedTop = nextTop.clamp(0.0, travel);
    final fraction = travel > 0 ? (clampedTop / travel).clamp(0.0, 1.0) : 0.0;
    _dragThumbTop = clampedTop;
    _scrollFraction = fraction;
    ctrl.jumpTo(fraction * maxExtent);
  }

  void _handlePointerDown(
    Offset localPos,
    double trackHeight,
    List<_BoundaryMarker> markers,
  ) {
    final markerIdx = _hitMarker(localPos, trackHeight, markers);
    if (markerIdx != null && widget.onScrollTo != null) {
      widget.onScrollTo!(markers[markerIdx].address);
      return;
    }
    if (!_canScroll || trackHeight <= 0 || localPos.dx < _kMarkerGutterWidth - 2) {
      return;
    }
    final thumbH = _thumbHeight(trackHeight);
    final currentTop = _thumbTop(trackHeight);
    final insideThumb =
        localPos.dy >= currentTop - _kThumbHitPadding &&
        localPos.dy <= currentTop + thumbH + _kThumbHitPadding;
    setState(() {
      _dragging = true;
      if (insideThumb) {
        _dragThumbOffset = (localPos.dy - currentTop).clamp(0.0, thumbH);
        _dragThumbTop = currentTop;
      } else {
        _dragThumbOffset = thumbH / 2;
        _jumpToThumbTop(localPos.dy - thumbH / 2, trackHeight);
      }
    });
  }

  void _handleDragUpdate(double localY, double trackHeight) {
    if (!_dragging || trackHeight <= 0) return;
    final offset = _dragThumbOffset ?? (_thumbHeight(trackHeight) / 2);
    setState(() {
      _jumpToThumbTop(localY - offset, trackHeight);
    });
  }

  void _handleDragEnd() {
    if (!_dragging) return;
    setState(() {
      _dragging = false;
      _dragThumbOffset = null;
      _dragThumbTop = null;
    });
    _syncFromController();
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final ctrl = widget.scrollController;
    if (ctrl == null || !ctrl.hasClients) return;
    final maxExtent = ctrl.position.maxScrollExtent;
    if (maxExtent <= 0) return;
    final target = (ctrl.offset + event.scrollDelta.dy).clamp(0.0, maxExtent);
    ctrl.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final markers = _buildMarkers(tokens);
    final hoveredMarker =
        _hoveredMarkerIndex != null && _hoveredMarkerIndex! < markers.length
        ? markers[_hoveredMarkerIndex!]
        : null;

    return SizedBox(
      width: widget.width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.bgControl,
          borderRadius: FluentRadius.overlayBorder,
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.all(
            Radius.circular(FluentRadius.overlay - 1),
          ),
          child: Column(
            children: [
              Container(
                height: _kHeaderHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tokens.bgControl,
                  border: Border(
                    bottom: BorderSide(color: tokens.borderSubtle),
                  ),
                ),
                child: Text(
                  'M',
                  style: fluentText(
                    size: FluentFontSizes.bodyXs,
                    weight: FontWeight.w600,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final trackHeight = constraints.maxHeight;
                    final thumbH = _thumbHeight(trackHeight);
                    final thumbTop = _thumbTop(trackHeight);
                    final interactive =
                        (widget.scrollController != null && _canScroll) ||
                        hoveredMarker != null;

                    Widget body = Listener(
                      onPointerSignal: _handlePointerSignal,
                      child: MouseRegion(
                        cursor: interactive
                            ? (_dragging
                                  ? SystemMouseCursors.grabbing
                                  : SystemMouseCursors.click)
                            : SystemMouseCursors.basic,
                        onHover: (e) {
                          final idx = _hitMarker(
                            e.localPosition,
                            trackHeight,
                            markers,
                          );
                          final inTrack =
                              e.localPosition.dx >= _kMarkerGutterWidth - 2;
                          if (idx != _hoveredMarkerIndex ||
                              inTrack != _hoveredTrack) {
                            setState(() {
                              _hoveredMarkerIndex = idx;
                              _hoveredTrack = inTrack;
                            });
                          }
                        },
                        onExit: (_) {
                          if (_hoveredTrack || _hoveredMarkerIndex != null) {
                            setState(() {
                              _hoveredTrack = false;
                              _hoveredMarkerIndex = null;
                            });
                          }
                        },
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) => _handlePointerDown(
                            d.localPosition,
                            trackHeight,
                            markers,
                          ),
                          onTapUp: (_) => _handleDragEnd(),
                          onVerticalDragStart: (d) => _handlePointerDown(
                            d.localPosition,
                            trackHeight,
                            markers,
                          ),
                          onVerticalDragUpdate: (d) => _handleDragUpdate(
                            d.localPosition.dy,
                            trackHeight,
                          ),
                          onVerticalDragEnd: (_) => _handleDragEnd(),
                          onVerticalDragCancel: _handleDragEnd,
                          child: RepaintBoundary(
                            child: CustomPaint(
                              size: Size.infinite,
                              painter: _MinimapPainter(
                                segments: widget.segments,
                                markers: markers,
                                hoveredMarkerIndex: _hoveredMarkerIndex,
                                markerGutterWidth: _kMarkerGutterWidth,
                                previewBaseAddress: widget.previewBaseAddress,
                                previewEndAddress: widget.previewEndAddress,
                                layoutRevision: widget.layoutRevision,
                                showThumb: _canScroll,
                                thumbTop: thumbTop,
                                thumbHeight: thumbH,
                                hovered: _hoveredTrack,
                                dragging: _dragging,
                                bgColor: tokens.bgControl,
                                accentColor: tokens.accentPrimary,
                                tokens: tokens,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );

                    if (hoveredMarker != null) {
                      body = FluentTooltip(
                        message: '跳转至 ${hoveredMarker.label}',
                        child: body,
                      );
                    }
                    return body;
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MinimapPainter extends CustomPainter {
  _MinimapPainter({
    required this.segments,
    required this.markers,
    required this.hoveredMarkerIndex,
    required this.markerGutterWidth,
    required this.previewBaseAddress,
    required this.previewEndAddress,
    required this.layoutRevision,
    required this.showThumb,
    required this.thumbTop,
    required this.thumbHeight,
    required this.hovered,
    required this.dragging,
    required this.bgColor,
    required this.accentColor,
    required this.tokens,
  });

  final List<BinLinkSegment> segments;
  final List<_BoundaryMarker> markers;
  final int? hoveredMarkerIndex;
  final double markerGutterWidth;
  final int previewBaseAddress;
  final int previewEndAddress;
  final int layoutRevision;
  final bool showThumb;
  final double thumbTop;
  final double thumbHeight;
  final bool hovered;
  final bool dragging;
  final Color bgColor;
  final Color accentColor;
  final FluentDesignTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = bgColor,
    );

    final totalRange = previewEndAddress - previewBaseAddress;
    final barLeft = markerGutterWidth + 2.0;
    final barRight = (size.width - 3.0).clamp(barLeft + 6.0, size.width);
    final barInnerW = barRight - barLeft;

    if (totalRange > 0 && size.height > 0) {
      // 1a. 填充区斜线色块（统一覆盖对齐填充与段间间隙）
      final fillIntervals = computeBinLinkFillIntervals(
        segments,
        previewBaseAddress,
        previewEndAddress,
      );
      final fillTint = binLinkFillHighlightColor(tokens);
      final fillBgPaint = Paint()..color = fillTint.withValues(alpha: 0.16);
      final fillHatchPaint = Paint()
        ..color = fillTint.withValues(alpha: 0.40)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8;
      final minGapH = math.min(1.0, size.height);
      for (final gap in fillIntervals) {
        final rawY = (gap.start - previewBaseAddress) / totalRange * size.height;
        final rawH = (gap.end - gap.start) / totalRange * size.height;
        final gh = rawH.clamp(minGapH, size.height).toDouble();
        final gy = rawY.clamp(0.0, math.max(0.0, size.height - gh)).toDouble();
        final rect = Rect.fromLTWH(barLeft, gy, barInnerW, gh);
        canvas.drawRect(rect, fillBgPaint);
        canvas.save();
        canvas.clipRect(rect);
        for (var hy = gy - barInnerW; hy < gy + gh + barInnerW; hy += 5) {
          canvas.drawLine(
            Offset(barLeft, hy),
            Offset(barRight, hy + barInnerW * 0.65),
            fillHatchPaint,
          );
        }
        canvas.restore();
      }

      // 1b. 右侧彩色数据映射条（先画插入基底段，再在顶层叠绘覆盖段）
      final ordered = <BinLinkSegment>[
        for (final s in segments)
          if (s.enabled && s.bytes.isNotEmpty && !s.isOverwrite) s,
        for (final s in segments)
          if (s.enabled && s.bytes.isNotEmpty && s.isOverwrite) s,
      ];
      final minDataH = math.min(1.5, size.height);
      for (final s in ordered) {
        final color = resolveBinLinkSegmentColor(s, segments, tokens: tokens);
        final rawY = (s.address - previewBaseAddress) / totalRange * size.height;
        final rawH = s.bytes.length / totalRange * size.height;
        final dataH = rawH.clamp(minDataH, size.height).toDouble();
        final y = rawY.clamp(0.0, math.max(0.0, size.height - dataH)).toDouble();
        final rect = Rect.fromLTWH(barLeft, y, barInnerW, dataH);
        canvas.drawRect(
          rect,
          Paint()..color = color.withValues(alpha: s.isOverwrite ? 0.95 : 0.80),
        );
        if (s.isOverwrite) {
          canvas.drawRect(
            rect,
            Paint()
              ..color = bgColor.withValues(alpha: 0.9)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.0,
          );
        }
      }

      // 2. 左侧分界快速定位标记（从映射条左边缘向左伸出的彩色分界线 + 圆点）
      for (var i = 0; i < markers.length; i++) {
        final m = markers[i];
        final isHovered = i == hoveredMarkerIndex;
        final y =
            ((m.address - previewBaseAddress) / totalRange * size.height).clamp(
              4.0,
              size.height - 4.0,
            );
        const dotX = 6.0;
        final tickPaint = Paint()
          ..color = isHovered ? accentColor : m.color
          ..strokeWidth = isHovered ? 2.0 : 1.5
          ..strokeCap = StrokeCap.round;
        // 横向向左伸出的分界线（贯穿映射条并连接左侧可点击圆点）
        canvas.drawLine(
          Offset(dotX + 2.5, y),
          Offset(barRight, y),
          tickPaint,
        );
        // 左侧可点击圆点
        canvas.drawCircle(
          Offset(dotX, y),
          isHovered ? 3.5 : 2.5,
          Paint()..color = isHovered ? accentColor : m.color,
        );
      }
    }

    // 3. 纤细精准的当前可视区滑块框（覆盖在左侧映射条上，视觉克制不遮挡色块）
    if (showThumb && thumbHeight > 0) {
      final thumbRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          barLeft - 1.5,
          thumbTop + 0.5,
          barInnerW + 3.0,
          (thumbHeight - 1.0).clamp(4.0, size.height),
        ),
        const Radius.circular(3),
      );
      final fillAlpha = dragging
          ? (tokens.isDark ? 0.36 : 0.42)
          : hovered
          ? (tokens.isDark ? 0.24 : 0.30)
          : (tokens.isDark ? 0.16 : 0.22);
      canvas.drawRRect(
        thumbRect,
        Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: fillAlpha),
      );

      final borderColor = dragging || hovered
          ? accentColor
          : (tokens.isDark
                ? const Color(0xFFFFFFFF).withValues(alpha: 0.72)
                : tokens.textPrimary.withValues(alpha: 0.65));
      canvas.drawRRect(
        thumbRect,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = dragging ? 1.8 : 1.3,
      );

      // 中央 1px 精准定位准星线，指示当前滚动聚焦位置
      final cy = thumbTop + thumbHeight / 2;
      canvas.drawLine(
        Offset(barLeft + 2, cy),
        Offset(barRight - 2, cy),
        Paint()
          ..color = borderColor.withValues(alpha: 0.85)
          ..strokeWidth = 1.0
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_MinimapPainter old) =>
      layoutRevision != old.layoutRevision ||
      previewBaseAddress != old.previewBaseAddress ||
      previewEndAddress != old.previewEndAddress ||
      hoveredMarkerIndex != old.hoveredMarkerIndex ||
      showThumb != old.showThumb ||
      thumbTop != old.thumbTop ||
      thumbHeight != old.thumbHeight ||
      hovered != old.hovered ||
      dragging != old.dragging ||
      bgColor != old.bgColor ||
      accentColor != old.accentColor ||
      tokens != old.tokens;
}
