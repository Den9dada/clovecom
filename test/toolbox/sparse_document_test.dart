import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:clovecom/features/toolbox/application/hxe_viewmodel.dart';
import 'package:clovecom/features/toolbox/domain/bin_file_entry.dart';
import 'package:clovecom/features/toolbox/presentation/tools/hxe_tool.dart';
import 'package:clovecom/features/toolbox/presentation/widgets/hex_ascii_viewer.dart';
import 'package:clovecom/features/toolbox/presentation/widgets/bin_editor_context_menu.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:clovecom_core/shared/binary/binary.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _ExportDialogs extends FileSelectorPlatform {
  File? destination;
  Directory? directory;

  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async => destination == null ? null : FileSaveLocation(destination!.path);

  @override
  Future<String?> getDirectoryPath({
    String? initialDirectory,
    String? confirmButtonText,
  }) async => directory?.path;
}

void main() {

  group('HxE 导出预检和写入', () {
    late Directory dir;
    late HxeViewModel vm;
    late _ExportDialogs dialogs;
    File output(String name) => File.fromUri(dir.uri.resolve(name));
    void add(String name, [int b = 0xAA]) {
      vm.loadBinBytes(name: name, path: 'source/$name', bytes: [0]);
      vm.overwriteBytesAt(0, [b]);
    }

    setUp(() async {
      final previous = FileSelectorPlatform.instance;
      dir = await Directory.systemTemp.createTemp('hxe-export-');
      dialogs = _ExportDialogs()..directory = dir;
      FileSelectorPlatform.instance = dialogs;
      vm = HxeViewModel();
      addTearDown(() async {
        FileSelectorPlatform.instance = previous;
        vm.dispose();
        await dir.delete(recursive: true);
      });
    });

    for (final hex in [true,false]) {
      test('同批同名导出 ${hex ? "HEX" : "BIN"}，包括无冲突文件在内全部不写', () async {
        add('keep.bin');
        add('app.bin');
        vm.loadHexContent(name: 'app.hex', path: 'app.hex',
            content: HexWriter.bytesToHex([1]));
        vm.overwriteBytesAt(0,[0xBB]);
        final r = hex ? await vm.exportBatchHex() : await vm.exportBatchBin();
        expect(r.error, isNotNull);
        expect(r.failures.map((e) => e.source), ['source/app.bin', 'app.hex']);
        expect(r.saved, 0);
        expect(dir.listSync(), isEmpty);
        expect(vm.files.every((f) => f.hasUnsavedChanges), isTrue);
      });

      test('导出 ${hex ? "HEX" : "BIN"} 确认前固定快照，覆盖选择只询问一次', () async {
        add('a.bin');
        add('b.bin',0xBB);
        final ext=hex?'hex':'bin';
        final a=output('a.$ext');
        final b=output('b.$ext');
        await a.writeAsBytes([1]);
        var called=0;
        Future<ExistingFilesChoice> choose(List<String> paths) async {
          called++;
          expect(paths,[a.path]);
          expect(vm.canExportCurrent,isFalse);
          expect((await vm.exportCurrentBin()).error, isNotNull);
          vm.replaceByte(0,'CC');
          add('late.bin');
          return ExistingFilesChoice.overwrite;
        }
        final result = hex ? await vm.exportBatchHex(decideExisting: choose)
            : await vm.exportBatchBin(decideExisting: choose);
        expect(called,1);
        expect(result.saved,2, reason: '${result.failures}');
        expect(result.items, hasLength(2));
        expect(vm.canExportBatch,isTrue);
        expect(vm.files.map((f)=>f.hasUnsavedChanges),[false,true,true]);
        expect(hex?IntelHexParser.parse(await b.readAsString()).bytes:await b.readAsBytes(), [0xBB]);
        expect(hex?IntelHexParser.parse(await a.readAsString()).bytes:await a.readAsBytes(), [0xAA]);
        expect(await output('late.$ext').exists(), isFalse);
      });
    }

    test('取消或未授权不写，跳过已有文件仍写出新文件', () async {
      add('a.bin');
      add('b.bin');
      await output('a.bin').writeAsBytes([1]);
      expect((await vm.exportBatchBin()).cancelled,isTrue);
      expect((await vm.exportBatchBin(decideExisting: (_) async=>ExistingFilesChoice.cancel)).cancelled,isTrue);
      expect(await output('b.bin').exists(), isFalse);
      final r=await vm.exportBatchBin(decideExisting: (_) async=>ExistingFilesChoice.skip);
      expect([r.saved, r.skipped], [1,1]);
      expect(await output('a.bin').readAsBytes(), [1]);
      expect(await output('b.bin').readAsBytes(), [0xAA]);
      expect(vm.files.map((f)=>f.hasUnsavedChanges),[true,false]);
    });

    test('新建和等长修改的目标拒绝覆盖，其他文件继续写出', () async {
      add('a.bin');
      add('b.bin');
      add('c.bin');
      final a=output('a.bin');
      await a.writeAsBytes([1]);
      final oldTime=await a.lastModified();
      final r=await vm.exportBatchBin(decideExisting: (_) async {
        await a.writeAsBytes([2]);
        await a.setLastModified(oldTime);
        await output('b.bin').writeAsBytes([3]);
        return ExistingFilesChoice.overwrite;
      });
      expect([r.saved, r.failures.length], [1,2]);
      expect(await a.readAsBytes(), [2]);
      expect(await output('b.bin').readAsBytes(), [3]);
      expect(await output('c.bin').readAsBytes(), [0xAA]);
      expect(vm.files.map((f)=>f.hasUnsavedChanges),[true,true,false]);
    });

    test('其中一份写入失败，结果、基线与末次通知均反映其余成功项', () async {
      add('a.bin');
      add('b.bin');
      add('c.bin');
      await Directory(output('b.bin').path).create();
      List<bool>? state;
      vm.addListener(() {state = vm.files.map((f)=>f.hasUnsavedChanges).toList();});
      final r=await vm.exportBatchBin();
      expect(r.saved,2);
      expect(r.failures.single.source,'source/b.bin');
      expect(state,[false,true,false]);
      expect(vm.lastError,isNotNull);
    });

    test('默认各用原始基址，统一指定时完整核对末字节，越界不写', () async {
      vm.loadHexContent(name:'one.hex',path:'one.hex',content:HexWriter.bytesToHex([1],baseAddress: 0x12));
      vm.loadHexContent(name:'two.hex',path:'two.hex',content:HexWriter.bytesToHex([2,3],baseAddress: 0x34567));
      expect((await vm.exportBatchHex(baseAddress:0xffffffff)).error, isNotNull);
      expect((await vm.exportBatchHex(baseAddress:-1)).error, isNotNull);
      expect(dir.listSync(), isEmpty);
      expect((await vm.exportBatchHex()).saved, 2);
      expect(IntelHexParser.parse(await output('one.hex').readAsString()).baseAddress,0x12);
      expect(IntelHexParser.parse(await output('two.hex').readAsString()).baseAddress,0x34567);
    });
  });

  testWidgets('批量 HEX 默认使用各文档基址，手动输入无效地址时保留对话框', (tester) async {
    await tester.pumpWidget(const FluentApp(locale: Locale('zh'), home: HxeTool()));
    await tester.pumpAndSettle();
    final viewer=find.byType(HexAsciiViewer);
    final vm=tester.element(viewer).read<HxeViewModel>();
    vm.loadBinBytes(name:'x.bin',path:'x.bin',bytes:[1,2]);
    await tester.pumpAndSettle();
    expect(tester.widget<HexAsciiViewer>(viewer).onAction!(HexViewerAction.exportBatchHex), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(FluentTextBox),findsNothing);
    await tester.tap(find.byType(FluentToggleSwitch));
    await tester.pumpAndSettle();
    for (final address in ['wrong','-1','0xffffffff']) {
      await tester.enterText(find.byType(EditableText),address);
      await tester.tap(find.text('导出'));
      await tester.pumpAndSettle();
      expect(find.textContaining('0xFFFFFFFF'),findsOneWidget);
      expect(find.byType(FluentDialog),findsOneWidget);
    }
  });
  for (final english in [false, true]) {
    testWidgets('HEX 导出始终显示跳过空洞选项，无空洞时置灰并说明原因（${english ? '英文' : '中文'}）', (
      tester,
    ) async {
      await tester.pumpWidget(
        FluentApp(locale: Locale(english ? 'en' : 'zh'), home: const HxeTool()),
      );
      await tester.pumpAndSettle();
      final viewer = find.byType(HexAsciiViewer);
      final vm = tester.element(viewer).read<HxeViewModel>();
      vm.loadHexContent(
        name: 'a.hex',
        path: 'a.hex',
        content: ':0200100011FFDE\n:0100130022CA\n:00000001FF',
      );
      await tester.pumpAndSettle();
      final option = find.text(english ? 'Skip address gaps' : '跳过地址空洞');
      final check = find.byType(FluentCheckbox);
      Future<void> open(HexViewerAction action) async {
        expect(tester.widget<HexAsciiViewer>(viewer).onAction!(action), isTrue);
        await tester.pumpAndSettle();
        expect(option, findsOneWidget);
        expect(tester.widget<FluentCheckbox>(check).value, isFalse);
      }

      Future<void> close() async {
        Navigator.of(tester.element(find.byType(FluentDialog))).pop();
        await tester.pumpAndSettle();
      }

      Future<void> verifyOption(
        HexViewerAction action, {
        String? reason,
      }) async {
        await open(action);
        final enabled = reason == null;
        expect(
          tester.widget<FluentCheckbox>(check).onChanged,
          enabled ? isNotNull : isNull,
        );
        final tokens = tester.element(option).fluentTokens;
        expect(
          tester.widget<Text>(option).style?.color,
          enabled ? tokens.textPrimary : tokens.textDisabled,
        );
        if (reason != null) {
          final hint = find.textContaining(reason);
          expect(hint, findsOneWidget);
          expect(
            tester.getTopLeft(hint).dy,
            greaterThan(tester.getBottomLeft(option).dy),
          );
        }
        await tester.tap(option);
        await tester.pumpAndSettle();
        expect(tester.widget<FluentCheckbox>(check).value, enabled);
        await close();
      }

      await verifyOption(HexViewerAction.exportHex);
      vm.loadBinBytes(name: 'b.bin', path: 'b.bin', bytes: [0xFF, 0xFF]);
      await tester.pumpAndSettle();
      await verifyOption(
        HexViewerAction.exportHex,
        reason: english ? 'BIN files use consecutive addresses' : 'BIN 文件的地址连续',
      );
      await verifyOption(HexViewerAction.exportBatchHex);
      vm.switchToFile(0);
      vm.overwriteBytesAt(2, [0x55]);
      await tester.pumpAndSettle();
      await verifyOption(
        HexViewerAction.exportHex,
        reason: english ? 'This file has no address gaps' : '当前文件没有地址空洞',
      );
      await verifyOption(
        HexViewerAction.exportBatchHex,
        reason: english ? 'None of the files' : '本次导出的文件都没有地址空洞',
      );
      vm.undoLast();
      await tester.pumpAndSettle();
      await verifyOption(HexViewerAction.exportHex);
      expect(tester.takeException(), isNull);
    });
  }

  test('单文件和混合批量导出保留数据、地址和保存状态，取消不覆盖文件', () async {
    final dir = await Directory.systemTemp.createTemp('hxe-batch-');
    addTearDown(() => dir.delete(recursive: true));
    final original = FileSelectorPlatform.instance;
    final dialogs = _ExportDialogs();
    FileSelectorPlatform.instance = dialogs;
    addTearDown(() => FileSelectorPlatform.instance = original);
    final a = File.fromUri(dir.uri.resolve('a.hex'));
    final b = File.fromUri(dir.uri.resolve('b.hex'));
    const content = ':0200100011FFDE\n:0100130022CA\n:00000001FF\n';
    await a.writeAsString(content);
    final vm = HxeViewModel();
    addTearDown(vm.dispose);
    await vm.importPaths([a.path]);
    vm.replaceByte(0, '33');
    await vm.exportCurrentHex(skipHoles: true);
    expect(vm.hasUnsavedChanges, isTrue);
    expect(await a.readAsString(), content);
    dialogs.destination = a;
    await vm.exportCurrentHex(skipHoles: true);
    expect(vm.hasUnsavedChanges, isFalse);
    expect(
      await a.readAsString(),
      ':0200100033FFBC\n:0100130022CA\n:00000001FF\n',
    );
    vm.undoLast();
    expect(vm.hasUnsavedChanges, isTrue);
    vm.loadBinBytes(name: 'b.bin', path: 'b.bin', bytes: [0xFF, 0xFF]);
    await vm.exportBatchHex(skipHoles: true);
    expect(vm.files.first.hasUnsavedChanges, isTrue);
    expect(await b.exists(), isFalse);
    dialogs.directory = dir;
    Future<ExistingFilesChoice> overwrite(List<String> _) async => ExistingFilesChoice.overwrite;
    await vm.exportBatchHex(skipHoles: true, decideExisting: overwrite);
    expect(vm.files.first.hasUnsavedChanges, isFalse);
    expect(await a.readAsString(), content);
    expect(await b.readAsString(), HexWriter.bytesToHex([255, 255]));
    await vm.exportBatchHex(baseAddress: 0x1FFFD, skipHoles: true, decideExisting: overwrite);
    final relocated = IntelHexParser.parse(await a.readAsString());
    expect(relocated.baseAddress, 0x1FFFD);
    expect((relocated.bytes as SparseBytes).dataRanges.toList(), [
      (start: 0, end: 2),
      (start: 3, end: 4),
    ]);
    expect(
      await b.readAsString(),
      HexWriter.bytesToHex([255, 255], baseAddress: 0x1FFFD),
    );
    await vm.exportBatchHex(decideExisting: overwrite);
    expect(await a.readAsString(), ':0400100011FFFF22BB\n:00000001FF\n');
  });

  test('跨 Isolate 导入、编辑、撤销及后台导出保留空洞位置和显式 FF', () async {
    final dir = await Directory.systemTemp.createTemp('hxe-export-');
    addTearDown(() => dir.delete(recursive: true));
    final input = File.fromUri(dir.uri.resolve('a.hex'));
    final output = File.fromUri(dir.uri.resolve('b.hex'));
    const content =
        ':0200100011FFDE\n:020000040002F8\n:0100100022CD\n:00000001FF\n';
    await input.writeAsString(content);
    final vm = HxeViewModel();
    addTearDown(vm.dispose);
    await vm.importPaths([input.path]);
    final doc = vm.activeFile!;
    final original = doc.takeExportSnapshot();
    vm.overwriteBytesAt(65000, [0xAA, 0xFF]);
    final edited = doc.takeExportSnapshot();
    final pending = HxeViewModel.writeHexSnapshot(
      edited,
      output.path,
      vm.baseAddress,
      skipHoles: true,
    );
    vm.undoLast();
    await pending;
    final parsed = IntelHexParser.parse(await output.readAsString());
    expect((parsed.bytes as SparseBytes).dataRanges.toList(), [
      (start: 0, end: 2),
      (start: 65000, end: 65002),
      (start: 131072, end: 131073),
    ]);
    expect(parsed.bytes[65000], 0xAA);
    expect(parsed.bytes[65001], 0xFF);
    expect(vm.hasUnsavedChanges, isFalse);
    expect(
      HexWriter.bytesToHex(vm.bytes, baseAddress: 16, skipHoles: true),
      content,
    );
    await HxeViewModel.writeHexSnapshot(
      original,
      output.path,
      16,
      skipHoles: true,
    );
    expect(await output.readAsString(), content);
    await HxeViewModel.writeHexSnapshot(original, output.path, 16);
    expect(
      await output.readAsString(),
      HexWriter.bytesToHex(
        (original as SparseBytes).materialize(),
        baseAddress: 16,
      ),
    );
  });

  test('后台读取 BIN 后原文件变动不改变编辑快照，保存基线与撤销仍有效', () async {
    final dir = await Directory.systemTemp.createTemp('hxe-owned-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/data.bin');
    await file.writeAsBytes([1, 2, 3]);
    final vm = HxeViewModel();
    addTearDown(vm.dispose);
    await vm.importPaths([file.path]);
    expect(vm.lastError, isNull);
    await file.writeAsBytes([4, 5]);
    final snapshot = vm.activeFile!.takeExportSnapshot();
    vm.replaceByte(1, 'AA');
    expect(vm.bytes, [1, 0xAA, 3]);
    expect(snapshot, [1, 2, 3]);
    expect(vm.hasUnsavedChanges, isTrue);
    vm.undoLast();
    expect(vm.hasUnsavedChanges, isFalse);
    expect(vm.bytes, [1, 2, 3]);
    final dense = [5, 6, 7];
    vm.loadBinBytes(name: 'memory.bin', path: 'memory.bin', bytes: dense);
    dense[1] = 0;
    expect(vm.bytes, [5, 6, 7]);
  });

  testWidgets('稀疏文档可滚动至远端记录并跨空洞复制选区', (tester) async {
    const size = 0x10000001;
    final bytes = SparseBytes.fromRecords(size, [
      (offset: 0, data: Uint8List.fromList([0x11])),
      (offset: size - 1, data: Uint8List.fromList([0x22])),
    ]);
    await tester.pumpWidget(
      FluentApp(home: HexAsciiViewer(bytes: bytes, showAddressHoles: true)),
    );
    await tester.pumpAndSettle();
    expect(find.text('地址空洞'), findsOneWidget);
    final list = tester.widget<ListView>(find.byType(ListView));
    final scroll = list.controller!;
    expect(scroll.position.maxScrollExtent, greaterThan(size ~/ 16));
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(scroll.position.extentAfter, 0);
    expect(formatBinHexBytes(bytes, size - 3, size), 'FF FF 22');
    expect(tester.takeException(), isNull);
  });

  test('超大空洞支持编辑、撤销、保存旧快照，删除超预算区间不分配等长缓冲', () {
    final vm = HxeViewModel();
    addTearDown(vm.dispose);
    vm.loadHexContent(
      name: 'test.hex',
      path: 'test.hex',
      content: ':0100000011EE\n:020000041000EA\n:0100000022DD\n:00000001FF',
    );
    const last = 0x10000000;
    expect(vm.bytes.length, last + 1);
    final doc = vm.activeFile!;
    final original = doc.takeExportSnapshot() as SparseBytes;
    vm.replaceByte(last - 1, 'FF');
    expect(doc.revision, 0);
    vm.replaceByte(last - 1, '00');
    final edited = doc.takeExportSnapshot() as SparseBytes;
    expect(edited.readRange(last - 2, last + 1), [255, 0, 34]);
    expect(original[last - 1], 255);
    vm.insertBytesAt(1, [0xAB, 0xCD]);
    expect(vm.bytes[last + 1], 0);
    doc.markSaved(edited);
    expect(vm.hasUnsavedChanges, isTrue);
    vm.undoLast();
    expect(vm.hasUnsavedChanges, isFalse);
    vm.undoLast();
    expect(vm.hasUnsavedChanges, isTrue);
    vm.replaceByte(last - 1, '00');
    expect(vm.hasUnsavedChanges, isFalse);
    vm.deleteSelection(1, last - 1);
    expect(vm.bytes, [0x11, 0x22]);
    expect(vm.canUndo, isFalse);
    expect(doc.historyBytes, 0);
    expect(edited[last - 1], 0);
  });

  test('稀疏编辑与连续文档随机对照，保存基线、版本、撤销预算一致', () {
    final random = Random(12345);
    BinFileEntry entry(List<int> data) =>
        BinFileEntry(name: 'f.hex', path: '', bytes: data, maxHistoryBytes: 64);
    final dense = entry(List.filled(50, 255));
    final sparse = entry(SparseBytes.repeated(50, [255]));
    for (var i = 0; i < 500; i++) {
      final length = dense.currentBytes.length;
      final start = random.nextInt(length + 1);
      final removed = random.nextInt(min(8, length - start) + 1);
      final data = List.generate(random.nextInt(8), (_) => random.nextInt(256));
      final kind = random.nextInt(7);
      for (final doc in [dense, sparse]) {
        switch (kind) {
          case 0:
            doc.insert(start, data);
          case 1:
            if (removed > 0) doc.delete(start, removed);
          case 2:
            doc.replace(start, data.take(length - start).toList());
          case 3:
            doc.splice(start, removed, data);
          case 4:
            doc.undo();
          case 5:
            doc.markSaved(doc.takeExportSnapshot());
          case 6:
            doc.replace(start, List.filled(removed, 255));
        }
      }
      expect(sparse.currentBytes, dense.currentBytes, reason: '操作 $i');
      expect(sparse.revision, dense.revision);
      expect(sparse.hasUnsavedChanges, dense.hasUnsavedChanges);
      expect(sparse.historyBytes, dense.historyBytes);
      expect(sparse.history.length, dense.history.length);
    }
    final before = sparse.revision;
    expect(() => sparse.delete(-1, 1), throwsRangeError);
    expect(() => sparse.splice(0, -1, []), throwsRangeError);
    expect(sparse.revision, before);
  });

  test('异步导入稀疏文件和跨空洞导出保持基址、快照与填充语义', () async {
    final dir = await Directory.systemTemp.createTemp('hxe-sparse-');
    addTearDown(() => dir.delete(recursive: true));
    final input = File('${dir.path}/input.hex');
    await input.writeAsString(
      ':0100100011DE\n:020000040002F8\n:0100100022CD\n:00000001FF',
    );
    final vm = HxeViewModel();
    addTearDown(vm.dispose);
    await vm.importPaths([input.path]);
    expect(vm.lastError, isNull);
    expect(vm.baseAddress, 16);
    final snapshot = vm.activeFile!.takeExportSnapshot() as SparseBytes;
    expect(snapshot.length, 131073);
    final out = File('${dir.path}/result.hex');
    final writing = HxeViewModel.writeHexSnapshot(
      snapshot,
      out.path,
      vm.baseAddress,
    );
    vm.fillSelection(1, 131071, SparseBytes.repeated(131071, [0xAA, 0x55]));
    await writing;
    vm.activeFile!.markSaved(snapshot);
    expect(vm.hasUnsavedChanges, isTrue);
    expect(vm.bytes[131071], 0xAA);
    vm.undoLast();
    expect(vm.hasUnsavedChanges, isFalse);
    final reference = Uint8List(131073)
      ..fillRange(0, 131073, 255)
      ..first = 0x11
      ..last = 0x22;
    expect(
      await out.readAsString(),
      HexWriter.bytesToHex(reference, baseAddress: 16),
    );
  });
}
