import 'dart:math' as math;

import 'communication_session_rows.dart';

/// 调试视口尾锁升降级与多行溢出判定的纯内存决策模块（Candidate #3）。
///
/// 零 Widget / RenderObject 依赖，可毫秒级同步单测：
/// - 针对 RTT 批量多行日志（单包内含大量 `\n`、包数少但总高远超一屏）准确估算溢出，
///   避免 `_resetViewportShell` 误将 `anchor` 从 `1` 降为 `0` 引发多帧闪烁；
/// - 收敛尾锁提升（promote）与降级（demote）判定不变量。
enum TailLayoutAction { none, promote, demote }

class DebugViewportAnchorModel {
  const DebugViewportAnchorModel({
    this.unmeasuredViewportRows = 32,
    this.rowPadding = 2.0,
    this.bytesPerRow = 1024,
  });

  final int unmeasuredViewportRows;
  final double rowPadding;
  final int bytesPerRow;

  /// 估算当前行索引是否已超出一屏（兼容多行文本包）。
  bool estimateOverflow({
    required SessionDisplayRows rows,
    required double fontSize,
    required bool hex,
    required double? viewportHeight,
  }) {
    final count = rows.length;
    if (count == 0) return false;
    final lineHeight = fontSize * 1.4;
    if (viewportHeight == null) {
      if (count >= unmeasuredViewportRows) return true;
    } else if (count * (lineHeight + rowPadding) > viewportHeight + 1) {
      return true;
    }

    final targetHeight = viewportHeight != null
        ? viewportHeight + 1
        : unmeasuredViewportRows * (lineHeight + rowPadding);
    var estimatedHeight = 0.0;
    final sampleCount = math.min(count, 64);
    for (var i = count - 1; i >= count - sampleCount; i--) {
      final row = rows[i];
      var lines = 1;
      final packet = row.record.packet;
      if (packet != null && !hex) {
        final bytes = packet.bytes;
        final start = row.start.clamp(0, bytes.length);
        final end = math.min(bytes.length, start + bytesPerRow);
        for (var j = start; j < end; j++) {
          if (bytes[j] == 0x0A) lines++;
        }
      }
      estimatedHeight += lines * lineHeight + rowPadding;
      if (estimatedHeight > targetHeight) return true;
    }
    return false;
  }

  /// 根据当前尾锁状态、滚动度量与选区状态裁决是否需要升降级 `anchor`。
  TailLayoutAction evaluateTailTransition({
    required bool tailLayout,
    required bool following,
    required bool hasSelection,
    required double minScrollExtent,
    required double maxScrollExtent,
  }) {
    if (!following || hasSelection) return TailLayoutAction.none;
    if (!tailLayout && maxScrollExtent > 0.5) {
      return TailLayoutAction.promote;
    }
    if (tailLayout && minScrollExtent == 0 && maxScrollExtent == 0) {
      return TailLayoutAction.demote;
    }
    return TailLayoutAction.none;
  }
}
