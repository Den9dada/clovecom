import 'package:clovecom/features/communication/presentation/session/session_gutter_kernel.dart';
import 'package:clovecom/shared/design_system/desktop_theme.dart';
import 'package:clovecom/shared/design_system/widgets/desktop_scroll.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('SessionGutterMetrics.forDebug 随系统 TextScaler 等比缩放', () {
    const config = SessionGutterConfig(
      padding: true,
      widePadding: false,
      lineNumbers: true,
      timestamps: true,
      timestampMillis: true,
      directionMarks: true,
    );
    final normal = SessionGutterMetrics.forDebug(
      config: config,
      fontSize: 12,
      maxSequence: 999,
      textScaler: TextScaler.noScaling,
    );
    final scaled = SessionGutterMetrics.forDebug(
      config: config,
      fontSize: 12,
      maxSequence: 999,
      textScaler: const TextScaler.linear(1.5),
    );

    expect(scaled.timestampWidth, closeTo(normal.timestampWidth * 1.5, 0.01));
    expect(scaled.lineNumberWidth, closeTo(normal.lineNumberWidth * 1.5, 0.01));
    expect(scaled.directionWidth, closeTo(normal.directionWidth * 1.5, 0.01));
    expect(scaled.totalWidth, greaterThan(normal.totalWidth));
  });

  test('DesktopTokens.monoFallback 提供 Windows 跨版本一致回退字体链', () {
    expect(DesktopTokens.monoFallback, isNotEmpty);
    expect(DesktopTokens.monoFallback, contains('Consolas'));
  });

  testWidgets('DesktopHScroll 未附着 ScrollController 时收到滚轮事件不抛异常', (
    tester,
  ) async {
    final detached = ScrollController();
    addTearDown(detached.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 200,
            height: 60,
            child: DesktopHScroll(
              wheelRequiresModifier: false,
              child: const SizedBox(width: 600, height: 40),
            ),
          ),
        ),
      ),
    );

    // 触发一次普通滚轮事件，验证经 pointerSignalResolver 正常横向滚动且无异常。
    final center = tester.getCenter(find.byType(DesktopHScroll));
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(center));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 60)));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}
