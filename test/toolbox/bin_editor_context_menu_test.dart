import 'dart:io';
import 'dart:math';

import 'package:clovecom/features/toolbox/application/hxe_viewmodel.dart';
import 'package:clovecom/features/toolbox/application/toolbox_file_pool.dart';
import 'package:clovecom/features/toolbox/domain/bin_fill_pattern.dart';
import 'package:clovecom/features/toolbox/presentation/toolbox_tool_registry.dart';
import 'package:clovecom/features/toolbox/presentation/tools/hxe_tool.dart';
import 'package:clovecom/features/toolbox/presentation/widgets/bin_editor_context_menu.dart';
import 'package:clovecom/features/toolbox/presentation/widgets/hex_ascii_viewer.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  group('BinFillPattern 单元测试', () {
    test('zeroPreset 生成全零字节', () {
      final result = BinFillPattern.generate(
        length: 5,
        passes: BinFillPattern.zeroPreset(),
      );
      expect(result, equals([0, 0, 0, 0, 0]));
    });

    test('dodPreset 为 3 轮配置且按固定种子可复现', () {
      final preset = BinFillPattern.dodPreset();
      expect(preset.length, 3);
      expect(preset[0].kind, BinFillPassKind.hexPattern);
      expect(preset[0].hexPattern, '00');
      expect(preset[1].kind, BinFillPassKind.hexPattern);
      expect(preset[1].hexPattern, 'FF');
      expect(preset[2].kind, BinFillPassKind.randomBytes);

      final a = BinFillPattern.generate(
        length: 8,
        passes: preset,
        random: Random(42),
      );
      final b = BinFillPattern.generate(
        length: 8,
        passes: preset,
        random: Random(42),
      );
      expect(a, equals(b));
      expect(a.length, 8);
    });

    test('多字节十六进制模式循环填充', () {
      final result = BinFillPattern.generate(
        length: 5,
        passes: const [BinFillPass.hex('DE AD')],
      );
      expect(result, equals([0xDE, 0xAD, 0xDE, 0xAD, 0xDE]));
    });

    test('随机字节限制在指定闭区间内', () {
      final result = BinFillPattern.generate(
        length: 32,
        passes: const [BinFillPass.random(minByte: 10, maxByte: 12)],
        random: Random(7),
      );
      for (final b in result) {
        expect(b, inInclusiveRange(10, 12));
      }
    });

    test('非法配置抛出 FormatException', () {
      expect(
        () => BinFillPattern.generate(
          length: 4,
          passes: const [BinFillPass.hex('')],
        ),
        throwsFormatException,
      );
      expect(
        () => BinFillPattern.generate(
          length: 4,
          passes: const [BinFillPass.random(minByte: 200, maxByte: 100)],
        ),
        throwsFormatException,
      );
      expect(
        () => BinFillPattern.generate(
          length: 0,
          passes: BinFillPattern.zeroPreset(),
        ),
        throwsFormatException,
      );
    });
  });

  group('剪贴板与偏移格式化辅助函数', () {
    test('formatBinHexBytes 输出大写空格分隔十六进制', () {
      expect(formatBinHexBytes([0x0A, 0xFF, 0x00, 0x1B]), '0A FF 00 1B');
      expect(formatBinHexBytes(const []), '');
    });

    test('parseBinClipboardBytes 优先解析 HEX，失败回退 UTF-8', () {
      expect(parseBinClipboardBytes('AA BB 01'), equals([0xAA, 0xBB, 0x01]));
      expect(parseBinClipboardBytes('Hi'), equals([0x48, 0x69]));
      expect(parseBinClipboardBytes(''), isEmpty);
    });

    test('formatBinOffset 格式化为至少 8 位大写十六进制', () {
      expect(formatBinOffset(0), '00000000');
      expect(formatBinOffset(0x469F2), '000469F2');
    });
  });

  group('HxeViewModel 选区编辑操作', () {
    late Directory tempDir;
    late File sampleFile;
    late HxeViewModel vm;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('bin_ctx_vm_');
      sampleFile = File('${tempDir.path}/sample.bin')
        ..writeAsBytesSync([0x10, 0x20, 0x30, 0x40, 0x50]);
      vm = HxeViewModel();
      await vm.importPaths([sampleFile.path]);
    });

    tearDown(() {
      vm.dispose();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('insertBytesAt / replaceSelectionWithInsert / undoLast', () {
      expect(vm.canUndo, isFalse);
      vm.insertBytesAt(1, [0xAA, 0xBB]);
      expect(vm.bytes, equals([0x10, 0xAA, 0xBB, 0x20, 0x30, 0x40, 0x50]));
      expect(vm.canUndo, isTrue);

      vm.replaceSelectionWithInsert(1, 3, [0x99]);
      expect(vm.bytes, equals([0x10, 0x99, 0x30, 0x40, 0x50]));

      vm.undoLast();
      expect(vm.bytes, equals([0x10, 0xAA, 0xBB, 0x20, 0x30, 0x40, 0x50]));
      vm.undoLast();
      expect(vm.bytes, equals([0x10, 0x20, 0x30, 0x40, 0x50]));
      expect(vm.canUndo, isFalse);
    });

    test('overwriteBytesAt 支持越过末尾自动扩展并可撤销', () {
      vm.overwriteBytesAt(3, [0xAA, 0xBB, 0xCC]);
      expect(vm.bytes, equals([0x10, 0x20, 0x30, 0xAA, 0xBB, 0xCC]));
      vm.undoLast();
      expect(vm.bytes, equals([0x10, 0x20, 0x30, 0x40, 0x50]));
    });

    test('deleteSelection 与 fillSelection 正常工作并可撤销', () {
      vm.fillSelection(1, 3, [0x00, 0x00, 0x00]);
      expect(vm.bytes, equals([0x10, 0x00, 0x00, 0x00, 0x50]));

      vm.deleteSelection(1, 2);
      expect(vm.bytes, equals([0x10, 0x00, 0x50]));

      vm.undoLast();
      expect(vm.bytes, equals([0x10, 0x00, 0x00, 0x00, 0x50]));
      vm.undoLast();
      expect(vm.bytes, equals([0x10, 0x20, 0x30, 0x40, 0x50]));
    });
  });

  group('BIN 编辑数据区右键菜单与对话框交互测试', () {
    Future<void> pumpBinEditor(
      WidgetTester tester, {
      required ToolboxFilePool pool,
      required String filePath,
    }) async {
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: pool,
          child: const MaterialApp(
            home: Scaffold(
              body: SizedBox(width: 1200, height: 800, child: HxeTool()),
            ),
          ),
        ),
      );
      await tester.runAsync(() async {
        await pool.importDroppedPaths(
          activeToolId: ToolboxToolRegistry.hxeId,
          paths: [filePath],
        );
      });
      await tester.pumpAndSettle();
    }

    testWidgets('右键打开菜单显示全部 10 个菜单项，并支持全选、填充选区与撤销', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final tempDir = Directory.systemTemp.createTempSync('bin_ctx_ui1_');
      final binFile = File('${tempDir.path}/demo.bin')
        ..writeAsBytesSync([0x11, 0x22, 0x33, 0x44, 0x55, 0x66]);
      final pool = ToolboxFilePool();

      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        pool.dispose();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      await pumpBinEditor(tester, pool: pool, filePath: binFile.path);

      final viewerFinder = find.byType(HexAsciiViewer);
      expect(viewerFinder, findsOneWidget);
      final viewerCenter = tester.getCenter(viewerFinder);

      // 1. 右键打开上下文菜单，验证出现在鼠标右下侧（即便点击位于窗口右半区 dx > 640）
      final listTopLeft = tester.getTopLeft(
        find.descendant(of: viewerFinder, matching: find.byType(ListView)),
      );
      final clickPos = Offset(
        (listTopLeft.dx + 220).clamp(660.0, 960.0),
        listTopLeft.dy + 20,
      );
      await tester.tapAt(clickPos, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();

      final firstItemRect = tester.getRect(find.text('撤销(U)'));
      expect(firstItemRect.left, greaterThanOrEqualTo(clickPos.dx));
      expect(firstItemRect.top, greaterThanOrEqualTo(clickPos.dy));

      for (final label in [
        '撤销(U)',
        '剪切(T)',
        '复制(C)',
        '插入式粘贴(I)',
        '覆盖式粘贴(W)',
        '删除(D)',
        '填充选区...',
        '选择范围(B)...',
        '全选(A)',
        '复制当前位置(O)',
        '导出BIN',
        '导出HEX...',
        '批量导出BIN',
        '批量导出HEX...',
      ]) {
        expect(find.text(label), findsOneWidget);
      }

      // 2. 点击「全选(A)」
      await tester.tap(find.text('全选(A)'));
      await tester.pumpAndSettle();

      // 3. 再次右键 -> 点击「填充选区...」
      await tester.tapAt(viewerCenter, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('填充选区...'));
      await tester.pumpAndSettle();

      expect(find.text('预置覆写方法'), findsOneWidget);
      await tester.tap(find.text('写入零字节(Z)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();

      final vm = Provider.of<HxeViewModel>(
        tester.element(viewerFinder),
        listen: false,
      );
      expect(vm.bytes, equals([0x00, 0x00, 0x00, 0x00, 0x00, 0x00]));
      expect(vm.canUndo, isTrue);

      // 4. 再次右键 -> 点击「撤销(U)」恢复原始数据
      await tester.tapAt(viewerCenter, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('撤销(U)'));
      await tester.pumpAndSettle();

      expect(vm.bytes, equals([0x11, 0x22, 0x33, 0x44, 0x55, 0x66]));
    });

    testWidgets('选择范围对话框支持进制切换、起止/长度联动，以及剪贴板复制/粘贴/删除', (tester) async {
      var clipboardText = '';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            final map = call.arguments as Map<dynamic, dynamic>;
            clipboardText = (map['text'] as String?) ?? '';
            return null;
          }
          if (call.method == 'Clipboard.getData') {
            return <String, dynamic>{'text': clipboardText};
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      final tempDir = Directory.systemTemp.createTempSync('bin_ctx_ui2_');
      final binFile = File('${tempDir.path}/range.bin')
        ..writeAsBytesSync([0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77]);
      final pool = ToolboxFilePool();

      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        pool.dispose();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      await pumpBinEditor(tester, pool: pool, filePath: binFile.path);
      final viewerFinder = find.byType(HexAsciiViewer);
      final viewerCenter = tester.getCenter(viewerFinder);

      // 打开「选择范围(B)...」
      await tester.tapAt(viewerCenter, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('选择范围(B)...'));
      await tester.pumpAndSettle();

      expect(find.text('选择范围'), findsOneWidget);

      // 输入起始 2，长度 3（十六进制） -> 终止自动联动为 4
      await tester.enterText(find.byKey(const ValueKey('select_range_start')), '2');
      await tester.enterText(find.byKey(const ValueKey('select_range_length')), '3');
      await tester.pump();
      final endField = tester.widget<TextField>(
        find.byKey(const ValueKey('select_range_end')),
      );
      expect(endField.controller?.text, '4');

      // 切换十进制与八进制，值保持一致
      await tester.tap(find.text('十进制'));
      await tester.pump();
      expect(endField.controller?.text, '4');
      await tester.tap(find.text('八进制'));
      await tester.pump();
      expect(endField.controller?.text, '4');

      await tester.tap(find.text('确定'));
      await tester.pumpAndSettle();

      // 复制选中字节 [0x22, 0x33, 0x44]
      await tester.tapAt(viewerCenter, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('复制(C)'));
      await tester.pumpAndSettle();
      expect(clipboardText, '22 33 44');

      // 删除选中字节 [0x22, 0x33, 0x44]
      await tester.tapAt(viewerCenter, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除(D)'));
      await tester.pumpAndSettle();

      final vm = Provider.of<HxeViewModel>(
        tester.element(viewerFinder),
        listen: false,
      );
      expect(vm.bytes, equals([0x00, 0x11, 0x55, 0x66, 0x77]));

      // 插入式粘贴回光标处（偏移 2）
      await tester.tapAt(viewerCenter, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('插入式粘贴(I)'));
      await tester.pumpAndSettle();
      expect(vm.bytes, equals([0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77]));

      // 复制当前位置（选区起点 2 -> 00000002）
      await tester.tapAt(viewerCenter, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('复制当前位置(O)'));
      await tester.pumpAndSettle();
      expect(clipboardText, '00000002');
    });

    testWidgets('选中字节修改两位十六进制后光标自动跳到下一个字节', (tester) async {
      final bytes = <int>[0x10, 0x20, 0x30];
      final controller = HexAsciiViewerController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 900,
              height: 400,
              child: StatefulBuilder(
                builder: (context, setState) => HexAsciiViewer(
                  bytes: List<int>.unmodifiable(bytes),
                  controller: controller,
                  onByteChanged: (index, value) {
                    setState(() => bytes[index] = value);
                  },
                ),
              ),
            ),
          ),
        ),
      );

      // 点击第 0 行第 0 字节聚焦查看器（_hPad=12 + _addressColWidth=100 + _gap=6 = 118）
      final listTopLeft = tester.getTopLeft(find.byType(ListView));
      await tester.tapAt(listTopLeft + const Offset(122, 12));
      await tester.pump();
      expect(controller.cursorOffset, 0);

      // 连续输入 A 5 B C -> 字节 0 变为 0xA5，光标跳到字节 1；字节 1 变为 0xBC，光标跳到字节 2
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.pump();
      expect(controller.cursorOffset, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
      await tester.pump();
      expect(bytes[0], 0xA5);
      expect(controller.cursorOffset, 1);

      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.pump();
      expect(bytes[1], 0xBC);
      expect(controller.cursorOffset, 2);

      // 末尾字节修改完停留在末尾字节不越界
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.pump();
      expect(bytes[2], 0xFE);
      expect(controller.cursorOffset, 2);
    });

    testWidgets('点击数据间空白或 HEX/ASCII 间隔时就近选择相邻字节', (tester) async {
      tester.view.physicalSize = const Size(1200, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final bytes = List<int>.generate(16, (i) => i);
      final controller = HexAsciiViewerController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 900,
              height: 400,
              child: HexAsciiViewer(
                bytes: bytes,
                controller: controller,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final listTopLeft = tester.getTopLeft(find.byType(ListView));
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
      final hexStart = painter.hPad + painter.addressColWidth + painter.gap;

      // 字节 0 ([0, 2*cw]) 与字节 1 ([3*cw, 5*cw]) 之间的空白为 [2*cw, 3*cw]，中点 2.5*cw
      await tester.tapAt(listTopLeft + Offset(hexStart + cw * 2.2, 12));
      await tester.pump();
      expect(controller.cursorOffset, 0);

      await tester.tapAt(listTopLeft + Offset(hexStart + cw * 2.8, 12));
      await tester.pump();
      expect(controller.cursorOffset, 1);

      // HEX 与 ASCII 间隔 [47*cw, 50*cw]：偏左吸附到第 15 字节，偏右吸附到第 0 字节
      await tester.tapAt(listTopLeft + Offset(hexStart + cw * 48.0, 12));
      await tester.pump();
      expect(controller.cursorOffset, 15);

      await tester.tapAt(listTopLeft + Offset(hexStart + cw * 49.5, 12));
      await tester.pump();
      expect(controller.cursorOffset, 0);
    });
  });
}
