import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show TextScaler;

import '../../application/communication_sessions.dart';

/// 通信会话左边距栏（Gutter）共享配置快照。
class SessionGutterConfig {
  const SessionGutterConfig({
    required this.padding,
    required this.widePadding,
    required this.lineNumbers,
    required this.timestamps,
    required this.timestampMillis,
    this.directionMarks = false,
    this.directionArrows = false,
  });

  factory SessionGutterConfig.fromDisplay(
    SessionDisplay display, {
    bool includeDirectionMarks = false,
  }) => SessionGutterConfig(
    padding: display.gutterPadding,
    widePadding: display.wideGutterPadding,
    lineNumbers: display.lineNumbers,
    timestamps: display.timestamps,
    timestampMillis: display.timestampMillis,
    directionMarks: includeDirectionMarks && display.directionMarks,
    directionArrows: includeDirectionMarks && display.directionArrows,
  );

  final bool padding;
  final bool widePadding;
  final bool lineNumbers;
  final bool timestamps;
  final bool timestampMillis;
  final bool directionMarks;
  final bool directionArrows;
}

/// 统一格式化会话时间戳：`[HH:MM:SS]` 或 `[HH:MM:SS.mmm]`。
String formatSessionTimestamp(DateTime dt, {required bool millis}) {
  final h = dt.hour.toString().padLeft(2, '0');
  final m = dt.minute.toString().padLeft(2, '0');
  final s = dt.second.toString().padLeft(2, '0');
  if (!millis) return '[$h:$m:$s]';
  final ms = dt.millisecond.toString().padLeft(3, '0');
  return '[$h:$m:$s.$ms]';
}

/// 调试模式与终端模式共用的左边距栏列宽度量。
class SessionGutterMetrics {
  const SessionGutterMetrics._({
    required this.pad,
    required this.lineNumberDigits,
    required this.timestampWidth,
    required this.lineNumberWidth,
    required this.directionWidth,
    required this.columnsWidth,
    required this.totalWidth,
  });

  /// 共享的左边距内留白规则：关闭留白 2px，常规 5px，加宽 10px。
  static double paddingWidth({
    required bool gutterPadding,
    required bool wideGutterPadding,
  }) => gutterPadding ? (wideGutterPadding ? 10.0 : 5.0) : 2.0;

  /// 共享的行号位数下限（至少 4 位，避免滚屏时列宽频繁抖动）。
  static int computeLineNumberDigits(int maxLineNumber) =>
      math.max(4, maxLineNumber > 0 ? maxLineNumber.toString().length : 1);

  /// 终端模式（基于固定等宽 `cellWidth`）的左边距栏度量。
  factory SessionGutterMetrics.forTerminal({
    required SessionGutterConfig config,
    required double cellWidth,
    required int totalRows,
  }) {
    final pad = paddingWidth(
      gutterPadding: config.padding,
      wideGutterPadding: config.widePadding,
    );
    final digits = computeLineNumberDigits(totalRows);
    final tsW = config.timestamps
        ? ((config.timestampMillis ? 14 : 10) * cellWidth).ceilToDouble()
        : 0.0;
    final numW = config.lineNumbers
        ? (digits * cellWidth).ceilToDouble()
        : 0.0;
    if (!config.timestamps && !config.lineNumbers) {
      return SessionGutterMetrics._(
        pad: pad,
        lineNumberDigits: digits,
        timestampWidth: 0,
        lineNumberWidth: 0,
        directionWidth: 0,
        columnsWidth: 0,
        totalWidth: 0,
      );
    }
    final inner = (config.timestamps && config.lineNumbers)
        ? tsW + pad + numW
        : (config.timestamps ? tsW : numW);
    return SessionGutterMetrics._(
      pad: pad,
      lineNumberDigits: digits,
      timestampWidth: tsW,
      lineNumberWidth: numW,
      directionWidth: 0,
      columnsWidth: inner,
      totalWidth: pad + inner + pad,
    );
  }

  /// 调试模式（基于 `fontSize` 比例估算）的左边距栏度量。
  factory SessionGutterMetrics.forDebug({
    required SessionGutterConfig config,
    required double fontSize,
    required int maxSequence,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final scaledFont = textScaler.scale(fontSize);
    final pad = paddingWidth(
      gutterPadding: config.padding,
      wideGutterPadding: config.widePadding,
    );
    final digits = computeLineNumberDigits(maxSequence);
    final tsW = config.timestamps
        ? scaledFont * (config.timestampMillis ? 7.8 : 5.6)
        : 0.0;
    final numW = config.lineNumbers ? scaledFont * (digits * 0.56) : 0.0;
    final dirW = config.directionMarks ? scaledFont * 1.35 : 0.0;
    final columns =
        (config.timestamps ? tsW + pad : 0.0) +
        (config.lineNumbers ? numW + pad : 0.0) +
        (config.directionMarks ? dirW + pad : 0.0);
    return SessionGutterMetrics._(
      pad: pad,
      lineNumberDigits: digits,
      timestampWidth: tsW,
      lineNumberWidth: numW,
      directionWidth: dirW,
      columnsWidth: columns,
      totalWidth: math.max(8.0, columns),
    );
  }

  final double pad;
  final int lineNumberDigits;
  final double timestampWidth;
  final double lineNumberWidth;
  final double directionWidth;
  final double columnsWidth;
  final double totalWidth;
}

/// 有界 LRU `ui.Paragraph` 左边距栏标签缓存，供 `RenderTerminalBox` 复用，
/// 消除每帧对每行现场创建与销毁大量原生排版对象。
class SessionGutterParagraphCache {
  SessionGutterParagraphCache({this.maxEntries = 256});

  final int maxEntries;
  final LinkedHashMap<String, ui.Paragraph> _entries = LinkedHashMap();

  int get length => _entries.length;

  /// 获取或构建已布局的 `ui.Paragraph`。
  ui.Paragraph obtain({
    required String text,
    required String fontFamily,
    required double fontSize,
    required double width,
    required ui.Color color,
    required ui.TextAlign align,
  }) {
    final key =
        '$fontFamily|${fontSize.toStringAsFixed(2)}|'
        '${width.toStringAsFixed(1)}|${color.toARGB32()}|${align.index}|$text';
    final cached = _entries.remove(key);
    if (cached != null) {
      _entries[key] = cached;
      return cached;
    }

    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        fontFamily: fontFamily,
        fontSize: fontSize,
        textAlign: align,
        maxLines: 1,
      ),
    )
      ..pushStyle(
        ui.TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: const [
            'Consolas',
            'Menlo',
            'Courier New',
            'Microsoft YaHei',
          ],
          fontSize: fontSize,
          color: color,
        ),
      )
      ..addText(text);
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: width));
    if (_entries.length >= maxEntries) {
      final oldestKey = _entries.keys.first;
      _entries.remove(oldestKey)?.dispose();
    }
    _entries[key] = paragraph;
    return paragraph;
  }

  void clear() {
    for (final p in _entries.values) {
      p.dispose();
    }
    _entries.clear();
  }

  void dispose() => clear();
}
