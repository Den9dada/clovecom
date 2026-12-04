import 'dart:typed_data';

import 'package:clovecom/features/toolbox/presentation/toolbox_view.dart';
import 'package:clovecom/features/toolbox/presentation/widgets/hex_ascii_viewer.dart';
import 'package:clovecom/shared/design_system/widgets/tool_split_view.dart';
import 'package:clovecom/features/toolbox/presentation/widgets/tool_status_panel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('大文件只布局视口附近的行，末行可定位、复制和编辑', (tester) async {
    final bytes = Uint8List(1024 * 1024)..last = 0x5A;
    late ScrollMetrics metrics;
    (int, int)? edit;
    String? clipboard;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map<Object?, Object?>)['text'] as String;
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              height: 200,
              width: 470,
              child: HexAsciiViewer(
                bytes: bytes,
                onByteChanged: (index, value) => edit = (index, value),
                onScrollChanged: (value) => metrics = value,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final rows = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is HexEditorPainter,
    );
    expect(rows.evaluate().length, lessThan(30));
    final list = tester.widget<ListView>(find.byType(ListView));
    final position = list.controller!.position;
    expect(metrics.viewportDimension, position.viewportDimension);
    expect(position.viewportDimension, lessThan(200));
    final horizontal = tester
        .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
        .controller!;
    expect(horizontal.position.maxScrollExtent, greaterThan(0));
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    final last = rows.last;
    final painter =
        tester.widget<CustomPaint>(last).painter as HexEditorPainter;
    expect(painter.firstByte, bytes.length - 16);
    expect(rows.evaluate().length, lessThan(30));
    expect(metrics.pixels, metrics.maxScrollExtent);
    final bounds = tester.getRect(last);
    await tester.tapAt(Offset(bounds.left + 119, bounds.center.dy));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(clipboard, startsWith('000FFFF0  00 00'));
    expect(clipboard, endsWith('...............Z'));
    expect(edit, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    expect(edit, (bytes.length - 16, 0xAB));
    horizontal.jumpTo(horizontal.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('toolbox shows registered tool tabs', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ToolboxView()));
    await tester.pump();

    expect(find.text('HxE'), findsWidgets);
    expect(find.text('BIN拼接'), findsWidgets);
    expect(find.text('CRC计算'), findsWidgets);
    expect(find.text('HEX/BIN互转'), findsNothing);
    expect(find.text('BIN编辑'), findsNothing);
    expect(find.text('文件转换、编辑与拼接'), findsNothing);
    // HxE 不再内嵌文件导入按钮、顶部导出工具栏或左侧编辑操作卡片，所有编辑与导出集成至右键菜单
    expect(find.text('导入文件'), findsNothing);
    expect(find.text('编辑操作'), findsNothing);
    expect(find.text('导出BIN'), findsNothing);
    expect(find.text('导出HEX'), findsNothing);
  });

  testWidgets('带控制区的工具页在窄区独立布局参数和结果', (tester) async {
    tester.view.physicalSize = const Size(560, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: ToolboxView()));
    for (final title in ['BIN拼接', 'CRC计算']) {
      await tester.tap(find.text(title).first);
      await tester.pumpAndSettle();
      final split = find.byType(ToolSplitView);
      expect(split, findsOneWidget);
      final layout = find.descendant(of: split, matching: find.byType(Flex));
      expect(tester.widget<Flex>(layout.first).direction, Axis.vertical);
      expect(tester.takeException(), isNull);
    }
    tester.view.physicalSize = const Size(1120, 640);
    await tester.pumpAndSettle();
    final layout = find.descendant(
      of: find.byType(ToolSplitView),
      matching: find.byType(Flex),
    );
    expect(tester.widget<Flex>(layout.first).direction, Axis.horizontal);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'hex ascii viewer shows offset header and renders without overflow',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HexAsciiViewer(bytes: Uint8List.fromList([0x41, 0x00, 0x7A])),
          ),
        ),
      );

      expect(find.textContaining('offset'), findsOneWidget);
      expect(find.text('ASCII'), findsOneWidget);
      expect(find.byType(HexAsciiViewer), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('hex ascii viewer accepts tap and renders without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HexAsciiViewer(
            bytes: const [0x41, 0x42, 0x43],
            onByteChanged: (_, _) {},
          ),
        ),
      ),
    );

    expect(find.byType(HexAsciiViewer), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tapAt(const Offset(110, 50));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('hex ascii viewer with more rows renders without overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HexAsciiViewer(
            bytes: List<int>.generate(64, (i) => i),
            onByteChanged: (_, _) {},
          ),
        ),
      ),
    );

    expect(find.byType(HexAsciiViewer), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'editable hex ascii viewer renders custom paint without overflow',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HexAsciiViewer(
              bytes: List<int>.generate(32, (index) => index),
              onByteChanged: (_, _) {},
            ),
          ),
        ),
      );

      expect(find.textContaining('offset'), findsOneWidget);
      expect(find.byType(HexAsciiViewer), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('toolbox keeps tool state when switching tabs', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: ToolboxView()));
    await tester.pump();

    await tester.tap(find.text('BIN拼接').last);
    await tester.pumpAndSettle();

    // 点击"新增HEX段"打开对话框
    await tester.tap(find.text('新增HEX段'));
    await tester.pumpAndSettle();

    // 在对话框中输入地址和HEX数据
    final textFields = find.byType(TextField);
    await tester.enterText(textFields.first, '0x1000');
    await tester.enterText(textFields.last, '01 02');
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();

    expect(find.text('手动HEX 1'), findsOneWidget);

    await tester.tap(find.text('HxE').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('BIN拼接').last);
    await tester.pumpAndSettle();

    expect(find.text('手动HEX 1'), findsOneWidget);
  });

  testWidgets('tool status panel exposes dismiss button for errors', (
    tester,
  ) async {
    var dismissed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ToolStatusPanel(
            title: '错误',
            message: '正常',
            error: '失败',
            onDismissError: () => dismissed = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('关闭错误提示'));
    await tester.pump();

    expect(dismissed, isTrue);
  });
}
