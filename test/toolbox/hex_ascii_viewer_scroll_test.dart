import 'dart:typed_data';

import 'package:clovecom/features/toolbox/presentation/widgets/hex_ascii_viewer.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('HEX 查看器仅右侧空白区支持鼠标按住拖拽滚动，数据区保持禁止', (tester) async {
    tester.view.physicalSize = const Size(1200, 500);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final bytes = Uint8List.fromList(
      List<int>.generate(16 * 120, (i) => i & 0xFF),
    );
    final controller = HexAsciiViewerController();
    addTearDown(controller.dispose);

    double currentPixels() {
      return Scrollable.of(
        find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(CustomPaint),
            )
            .first
            .evaluate()
            .first,
      ).position.pixels;
    }

    await tester.pumpWidget(
      FluentApp(
        home: SizedBox(
          width: 1200,
          height: 400,
          child: HexAsciiViewer(
            bytes: bytes,
            controller: controller,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listRect = tester.getRect(find.byType(ListView));
    final blankFinder = find.byKey(const ValueKey('hex-viewer-blank-scroll-area'));
    expect(blankFinder, findsOneWidget);
    final blankRect = tester.getRect(blankFinder);

    final painter =
        tester
                .widget<CustomPaint>(
                  find.byWidgetPredicate(
                    (w) => w is CustomPaint && w.painter is HexEditorPainter,
                  ).first,
                )
                .painter
            as HexEditorPainter;
    final cw = painter.charWidth;
    final hexStart = listRect.left + painter.hPad + painter.addressColWidth + painter.gap;
    final asciiStart = hexStart + (16 * 3 - 1) * cw + cw * 3;

    // 1. 地址列按住鼠标向上拖拽 -> 不滚动
    var gesture = await tester.startGesture(
      Offset(listRect.left + 40, listRect.top + 120),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, -140));
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(currentPixels(), 0);

    // 2. HEX 区按住鼠标向下拖拽（并滑入右侧空白区）-> 形成选区且不滚动
    gesture = await tester.startGesture(
      Offset(hexStart + cw * 2, listRect.top + 12),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveTo(Offset(blankRect.left + 80, listRect.top + 160));
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.hasSelection, isTrue);
    expect(controller.selection!.end, greaterThan(controller.selection!.start));
    expect(currentPixels(), 0);

    // 3. ASCII 区按住鼠标向下拖拽 -> 形成选区且不滚动
    gesture = await tester.startGesture(
      Offset(asciiStart + cw * 2, listRect.top + 12),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, 140));
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(controller.hasSelection, isTrue);
    expect(controller.selection!.end, greaterThan(controller.selection!.start));
    expect(currentPixels(), 0);

    // 4. 右侧空白区按住鼠标向上拖拽 -> 页面向下滚动；再向下拖拽 -> 偏移回落
    final blankCenter = Offset(blankRect.center.dx, blankRect.center.dy);
    gesture = await tester.startGesture(
      blankCenter,
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, -180));
    await tester.pumpAndSettle();
    final afterDragUp = currentPixels();
    expect(afterDragUp, greaterThan(80));
    await gesture.up();
    await tester.pumpAndSettle();

    gesture = await tester.startGesture(
      blankCenter,
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(currentPixels(), lessThan(afterDragUp));
    await gesture.up();
    await tester.pumpAndSettle();

    // 5. 数据区鼠标滚轮仍正常滚动
    final beforeWheel = currentPixels();
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: Offset(hexStart + cw * 4, listRect.center.dy),
        scrollDelta: const Offset(0, 120),
      ),
    );
    await tester.pumpAndSettle();
    expect(currentPixels(), greaterThan(beforeWheel));

    // 6. 最右侧垂直滚动条滑块按住向下拖拽 -> 页面向下滚动（未与右侧空白区手势冲突）
    final scrollPosition = Scrollable.of(
      find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(CustomPaint),
          )
          .first
          .evaluate()
          .first,
    ).position;
    final beforeThumb = scrollPosition.pixels;
    final trackHeight = listRect.height - 4;
    final thumbHeight =
        trackHeight *
        (scrollPosition.viewportDimension /
            (scrollPosition.maxScrollExtent + scrollPosition.viewportDimension));
    final thumbTop =
        listRect.top +
        2 +
        (trackHeight - thumbHeight) *
            (beforeThumb / scrollPosition.maxScrollExtent);
    final thumbCenter = Offset(listRect.right - 4, thumbTop + thumbHeight / 2);

    gesture = await tester.startGesture(
      thumbCenter,
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, 100));
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(currentPixels(), greaterThan(beforeThumb));
  });
}
