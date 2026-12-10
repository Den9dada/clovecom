import 'dart:ui' as ui;

import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/presentation/session/session_gutter_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatSessionTimestamp 按秒和毫秒统一格式化', () {
    final dt = DateTime(2026, 11, 28, 9, 5, 7, 42);
    expect(formatSessionTimestamp(dt, millis: false), '[09:05:07]');
    expect(formatSessionTimestamp(dt, millis: true), '[09:05:07.042]');
  });

  test('SessionGutterMetrics 终端模式度量与开关联动', () {
    const off = SessionGutterConfig(
      padding: true,
      widePadding: false,
      lineNumbers: false,
      timestamps: false,
      timestampMillis: false,
    );
    final offMetrics = SessionGutterMetrics.forTerminal(
      config: off,
      cellWidth: 8,
      totalRows: 100,
    );
    expect(offMetrics.totalWidth, 0);

    const on = SessionGutterConfig(
      padding: true,
      widePadding: true,
      lineNumbers: true,
      timestamps: true,
      timestampMillis: true,
    );
    final onMetrics = SessionGutterMetrics.forTerminal(
      config: on,
      cellWidth: 8,
      totalRows: 12345,
    );
    expect(onMetrics.pad, 10.0);
    expect(onMetrics.lineNumberDigits, 5);
    expect(onMetrics.timestampWidth, 14 * 8.0);
    expect(onMetrics.lineNumberWidth, 5 * 8.0);
    expect(onMetrics.totalWidth, 10 + (14 * 8.0) + 10 + (5 * 8.0) + 10);
  });

  test('SessionGutterMetrics 调试模式从 SessionDisplay 计算列宽与下限', () {
    final display = SessionDisplay(DisplayConfig())
      ..fontSize = 14
      ..timestamps = false
      ..lineNumbers = false
      ..directionMarks = false;
    final empty = SessionGutterMetrics.forDebug(
      config: SessionGutterConfig.fromDisplay(
        display,
        includeDirectionMarks: true,
      ),
      fontSize: display.fontSize,
      maxSequence: 1,
    );
    expect(empty.columnsWidth, 0);
    expect(empty.totalWidth, 8.0);

    display
      ..timestamps = true
      ..lineNumbers = true
      ..directionMarks = true;
    final full = SessionGutterMetrics.forDebug(
      config: SessionGutterConfig.fromDisplay(
        display,
        includeDirectionMarks: true,
      ),
      fontSize: display.fontSize,
      maxSequence: 99999,
    );
    expect(full.lineNumberDigits, 5);
    expect(full.totalWidth, greaterThan(100));
  });

  test('SessionGutterParagraphCache 命中复用且超出上限时按 LRU 淘汰', () {
    final cache = SessionGutterParagraphCache(maxEntries: 2);
    addTearDown(cache.dispose);

    final p1 = cache.obtain(
      text: '1',
      fontFamily: 'monospace',
      fontSize: 13,
      width: 40,
      color: const ui.Color(0xFFCCCCCC),
      align: ui.TextAlign.right,
    );
    final p1Again = cache.obtain(
      text: '1',
      fontFamily: 'monospace',
      fontSize: 13,
      width: 40,
      color: const ui.Color(0xFFCCCCCC),
      align: ui.TextAlign.right,
    );
    expect(identical(p1, p1Again), isTrue);
    expect(cache.length, 1);

    cache.obtain(
      text: '2',
      fontFamily: 'monospace',
      fontSize: 13,
      width: 40,
      color: const ui.Color(0xFFCCCCCC),
      align: ui.TextAlign.right,
    );
    cache.obtain(
      text: '3',
      fontFamily: 'monospace',
      fontSize: 13,
      width: 40,
      color: const ui.Color(0xFFCCCCCC),
      align: ui.TextAlign.right,
    );
    expect(cache.length, 2);

    cache.clear();
    expect(cache.length, 0);
  });
}
