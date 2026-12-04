import 'dart:io';

import 'package:clovecom/features/toolbox/application/bin_link_viewmodel.dart';
import 'package:clovecom/features/toolbox/application/crc_viewmodel.dart';
import 'package:clovecom/features/toolbox/application/hxe_viewmodel.dart';
import 'package:clovecom/features/toolbox/application/toolbox_file_pool.dart';
import 'package:clovecom/features/toolbox/presentation/toolbox_tool_registry.dart';
import 'package:clovecom/features/toolbox/presentation/toolbox_view.dart';
import 'package:clovecom/features/toolbox/presentation/tools/bin_link_tool.dart';
import 'package:clovecom/features/toolbox/presentation/tools/crc_tool.dart';
import 'package:clovecom/features/toolbox/presentation/tools/hxe_tool.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

T _readVmInside<T extends ChangeNotifier>(WidgetTester tester, Type toolType) {
  final descendants = find.descendant(
    of: find.byType(toolType, skipOffstage: false),
    matching: find.byType(Builder, skipOffstage: false),
    skipOffstage: false,
  );
  // 遍历后代找到最内层已被 ChangeNotifierProvider<T> 包裹的 Element
  final all = find.descendant(
    of: find.byType(toolType, skipOffstage: false),
    matching: find.byWidgetPredicate((_) => true, skipOffstage: false),
    skipOffstage: false,
  );
  for (final element in all.evaluate().toList().reversed) {
    try {
      return Provider.of<T>(element, listen: false);
    } catch (_) {}
  }
  throw StateError('未在 $toolType 中找到 $T (builders: ${descendants.evaluate().length})');
}

void main() {
  test('ToolboxFilePool 全局拖拽仅分发给当前激活工具，其他工具严格隔离', () async {
    final pool = ToolboxFilePool(readFileSize: (_) => 16);
    addTearDown(pool.dispose);

    final hxeImported = <String>[];
    final binLinkImported = <String>[];
    pool.registerTool(
      ToolboxToolImportHandler(
        toolId: ToolboxToolRegistry.hxeId,
        toolTitle: 'HxE',
        allowedExtensions: const ['.hex', '.bin'],
        onImportPaths: (paths) async => hxeImported.addAll(paths),
      ),
    );
    pool.registerTool(
      ToolboxToolImportHandler(
        toolId: ToolboxToolRegistry.binLinkId,
        toolTitle: 'BIN拼接',
        allowedExtensions: const ['.bin'],
        onImportPaths: (paths) async => binLinkImported.addAll(paths),
      ),
    );

    // 在 HxE 页拖入 .bin 与 .txt：两者都进入右侧文件列表，但只有 .bin 载入 HxE，BIN 拼接保持空
    final dropRes = await pool.importDroppedPaths(
      activeToolId: ToolboxToolRegistry.hxeId,
      paths: ['C:\\tmp\\app.bin', 'C:\\tmp\\readme.txt'],
    );
    expect(dropRes.addedToPool, 2);
    expect(dropRes.importedCount, 1);
    expect(dropRes.rejectedPaths, hasLength(1));
    expect(pool.length, 2);
    expect(hxeImported, hasLength(1));
    expect(binLinkImported, isEmpty);

    // 切到 BIN 拼接页，从右侧列表双击 app.bin 才进入 BIN 拼接
    final openBin = await pool.openInTool(
      activeToolId: ToolboxToolRegistry.binLinkId,
      paths: [pool.entries.first.path],
    );
    expect(openBin.importedCount, 1);
    expect(binLinkImported, hasLength(1));

    // 双击 readme.txt 被 BIN 拼接拒绝
    final openTxt = await pool.openInTool(
      activeToolId: ToolboxToolRegistry.binLinkId,
      paths: [pool.entries.last.path],
    );
    expect(openTxt.importedCount, 0);
    expect(openTxt.rejectedPaths, hasLength(1));
    expect(binLinkImported, hasLength(1));
  });

  testWidgets('ToolboxView 仅挂唯一全局 DropTarget，文件隔离且悬浮面板不改变工具区尺寸', (
    tester,
  ) async {
    final tempDir = Directory.systemTemp.createTempSync('clovecom_tb_pool_');
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.runAsync(() async {
        for (var i = 0; i < 10; i++) {
          try {
            if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
            break;
          } on FileSystemException {
            await Future<void>.delayed(const Duration(milliseconds: 30));
          }
        }
      });
    });
    final binFile = File('${tempDir.path}${Platform.pathSeparator}fw.bin');
    binFile.writeAsBytesSync([0x10, 0x20, 0x30, 0x40]);

    final pool = ToolboxFilePool();
    addTearDown(pool.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 1100,
            height: 700,
            child: ToolboxView(filePool: pool),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. 工具箱整页只有 1 个全局 DropTarget，各工具不再单独挂 DropTarget
    expect(find.byType(DropTarget), findsOneWidget);

    // 2. 记录工具主区初始尺寸
    final indexedStackFinder = find.byType(IndexedStack);
    final sizeBefore = tester.getSize(indexedStackFinder);

    // 3. 当前在 HxE 页，通过全局拖拽导入 fw.bin
    await tester.runAsync(
      () => pool.importDroppedPaths(
        activeToolId: ToolboxToolRegistry.hxeId,
        paths: [binFile.path],
      ),
    );
    await tester.pumpAndSettle();

    // 验证：fw.bin 进入文件池，且仅在 HxE 中存在，BIN 拼接 / CRC 均为空
    final hxeVm = _readVmInside<HxeViewModel>(tester, HxeTool);
    expect(pool.length, 1);
    expect(hxeVm.files, hasLength(1));
    expect(_readVmInside<BinLinkViewModel>(tester, BinLinkTool).segments, isEmpty);
    expect(_readVmInside<CrcViewModel>(tester, CrcTool).files, isEmpty);
    // HxE 数据区显示多标签页且不再内嵌「导入BIN」按钮或左侧编辑卡片
    expect(find.byKey(const ValueKey('toolbox-data-tab-0')), findsOneWidget);
    expect(find.text('导入BIN'), findsNothing);
    expect(find.text('编辑操作'), findsNothing);

    // 4. 切换到 BIN拼接 页，打开右侧悬浮文件列表面板：工具区尺寸保持完全不变
    await tester.tap(find.text('BIN拼接').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('toolbox-file-pool-toggle')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('toolbox-file-pool-drawer')),
      findsOneWidget,
    );
    expect(find.text('双击载入当前页：BIN拼接'), findsOneWidget);
    expect(tester.getSize(indexedStackFinder), sizeBefore);

    // 5. 在悬浮文件列表中双击 fw.bin，文件才载入 BIN拼接 页
    final item = find.byKey(const ValueKey('toolbox-file-pool-item-fw.bin'));
    expect(item, findsOneWidget);
    final binLinkVm = _readVmInside<BinLinkViewModel>(tester, BinLinkTool);
    final inkWell = tester.widget<InkWell>(item);
    expect(inkWell.onDoubleTap, isNotNull);
    await tester.runAsync(() async {
      inkWell.onDoubleTap!();
      for (var i = 0; i < 40 && binLinkVm.segments.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();

    expect(
      binLinkVm.segments,
      hasLength(1),
      reason:
          'lastError=${binLinkVm.lastError}, supported=${pool.supportsForTool(ToolboxToolRegistry.binLinkId, binFile.path)}',
    );

    // 切回 HxE 并关闭数据区标签页
    await tester.tap(find.byKey(const ValueKey('toolbox-file-pool-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HxE').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('toolbox-data-tab-close-0')));
    await tester.pumpAndSettle();
    expect(hxeVm.files, isEmpty);
    expect(find.byKey(const ValueKey('toolbox-data-tab-0')), findsNothing);
  });
}
