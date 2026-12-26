import 'dart:io';

import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom_core/features/communication/application/serial/serial_write_result.dart';
import 'package:clovecom/features/protocol_editor/protocol_editor.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/application/quick_command_catalog.dart';
import 'package:clovecom_core/features/communication/application/communication_configuration_store.dart';
import 'package:clovecom_core/features/lua/lua.dart';
import 'package:clovecom_core/features/communication/application/network/interface_scan.dart';
import 'package:clovecom/features/communication/presentation/quick_command_panel.dart';
import 'package:clovecom/features/communication/presentation/serial_port_view.dart';
import 'package:clovecom/shared/platform/core_listenable_bridge.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../src/application/communication_runtime_test.dart' show FakeTransport;

class _RecordingTransport extends FakeTransport {
  final List<Uint8List> written = [];

  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) async {
    written.add(Uint8List.fromList(bytes));
    return super.write(bytes, timeoutMs);
  }
}

void main() {
  testWidgets('右侧边栏支持多标签切换、上下拆分及快捷指令一键发送', (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late _RecordingTransport transport;
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport = _RecordingTransport(),
      interfaceScanner: () async => InterfaceScanResult(
        serialPorts: [
          PortDetailInfo(
            portName: 'COM3',
            friendlyName: '测试串口',
            hardwareID: '',
            manufactureName: '',
          ),
        ],
        nics: const [],
      ),
    );
    addTearDown(runtime.dispose);

    await tester.pumpWidget(
      CoreChangeNotifierProvider<CommunicationRuntime>.value(
        value: runtime,
        child: const FluentApp(home: SerialPortView()),
      ),
    );
    await tester.pumpAndSettle();

    // 面板选项齿轮按钮位于折叠会话列表按钮左侧
    final gearRect = tester.getRect(
      find.byKey(const ValueKey('right-sidebar-gear-top')),
    );
    final collapseRect = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is FluentTooltip && w.message == '折叠会话列表',
      ),
    );
    expect(gearRect.right, lessThanOrEqualTo(collapseRect.left + 1));
    expect(gearRect.center.dy, closeTo(collapseRect.center.dy, 2));

    // 1. 通过会话列表右键菜单首项「新建会话」创建并打开一个串口会话
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('session-list-body'))),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('新建会话'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('connection-serial-interface')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('串口 · COM3 - 测试串口'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('连接'));
    await tester.pumpAndSettle();

    final connId = runtime.snapshot.connections.single.id;
    await tester.tapAt(
      tester.getCenter(find.byKey(ValueKey('session-list-$connId'))),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('打开会话'));
    await tester.pumpAndSettle();

    // 2. 面板选项勾选/取消勾选本窗口显示的标签页
    await tester.tap(find.byKey(const ValueKey('right-sidebar-gear-top')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('快捷指令').last);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('right-sidebar-tab-quickCommands')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('right-sidebar-gear-top')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('快捷指令').last);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('right-sidebar-tab-quickCommands')),
      findsOneWidget,
    );
    // 切回会话标签，再通过齿轮菜单将「会话」拆出到新窗口（原窗口保留「快捷指令」，新窗口独占「会话」）
    await tester.tap(find.byKey(const ValueKey('right-sidebar-tab-sessions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('right-sidebar-gear-top')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('拆分'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('communication-session-list')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-command-panel')), findsOneWidget);
    expect(find.byKey(const ValueKey('right-sidebar-gear-1')), findsOneWidget);
    // 拆分后「会话」已从首窗口迁出到第二窗口，不产生重复标签页
    expect(find.byKey(const ValueKey('right-sidebar-tab-sessions')), findsNothing);
    expect(
      find.byKey(const ValueKey('right-sidebar-tab-quickCommands')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('right-sidebar-pane-1-tab-sessions')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('right-sidebar-pane-1-tab-quickCommands')),
      findsNothing,
    );
    // 在下方窗口勾选「快捷指令」，仅添加到下方窗口，不合并关闭上方窗口
    await tester.tap(find.byKey(const ValueKey('right-sidebar-gear-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('快捷指令').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('right-sidebar-gear-1')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('right-sidebar-tab-quickCommands')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('right-sidebar-pane-1-tab-quickCommands')),
      findsOneWidget,
    );
    // 切回下方窗口的「会话」标签，保持上方「快捷指令」供后续步骤测试
    await tester.tap(
      find.byKey(const ValueKey('right-sidebar-pane-1-tab-sessions')),
    );
    await tester.pumpAndSettle();

    // 3. 新建一条 HEX 快捷指令并点击发送（内嵌编辑器展开，无弹窗）
    await tester.tap(find.byKey(const ValueKey('quick-command-empty-add')));
    await tester.pumpAndSettle();
    expect(find.byType(FluentDialog), findsNothing);
    expect(
      find.byKey(const ValueKey('quick-command-inline-editor')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('quick-command-name-input')),
      'GetVersion',
    );
    // 验证类型下拉列表、校验下拉列表（统一小字号与紧凑高度）、延时/重复纵向排列及去掉取消按键
    expect(find.text('文本(T)'), findsOneWidget);
    final kindSelectRect = tester.getRect(
      find.byKey(const ValueKey('quick-command-kind-select')),
    );
    final checksumSelectRect = tester.getRect(
      find.byKey(const ValueKey('quick-command-checksum-select')),
    );
    expect(kindSelectRect.height, lessThanOrEqualTo(24));
    expect(checksumSelectRect.height, lessThanOrEqualTo(24));
    final delayRect = tester.getRect(
      find.byKey(const ValueKey('quick-command-delay-input')),
    );
    final repeatRect = tester.getRect(
      find.byKey(const ValueKey('quick-command-repeat-input')),
    );
    expect(repeatRect.top, greaterThan(delayRect.bottom));
    expect(repeatRect.left, closeTo(delayRect.left, 0.5));
    expect(delayRect.width, greaterThanOrEqualTo(60));
    expect(repeatRect.width, closeTo(delayRect.width, 0.5));
    expect(find.text('ms'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is FluentTooltip && w.message == '单位：ms',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('quick-command-close')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-command-cancel')), findsNothing);
    final saveRect = tester.getRect(
      find.byKey(const ValueKey('quick-command-save')),
    );
    expect(saveRect.width, lessThanOrEqualTo(50));
    expect(saveRect.height, greaterThanOrEqualTo(34));

    await tester.tap(find.byKey(const ValueKey('quick-command-kind-select')));
    await tester.pumpAndSettle();
    expect(find.text('文件(F)'), findsOneWidget);
    await tester.tap(find.text('HEX(H)'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('quick-command-payload-input')),
      '42 4C 20 24',
    );
    await tester.tap(find.byKey(const ValueKey('quick-command-save')));
    await tester.pumpAndSettle();

    expect(find.text('H'), findsOneWidget);
    expect(find.text('GetVersion'), findsOneWidget);
    expect(find.text('42 4C 20 24'), findsOneWidget);
    expect(find.text('接口 0'), findsOneWidget);

    // 未选择接口时点击发送不触发写入
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('quick-command-send-0')));
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();
    expect(transport.written, isEmpty);

    // 打开接口多选下拉，勾选已连接的串口会话
    await tester.tap(find.byKey(const ValueKey('quick-command-target-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('quick-command-target-$connId')));
    await tester.pumpAndSettle();
    // 点击空白处收起菜单
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('接口 1'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('quick-command-send-0')));
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pumpAndSettle();

    expect(transport.written, isNotEmpty);
    expect(transport.written.last, [0x42, 0x4C, 0x20, 0x24]);
  });

  test('独立快捷指令配置文件支持编码、解码与文件数据源字段持久化', () async {
    final dir = await Directory.systemTemp.createTemp('clovecom-qcmd-store-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/quick_commands.json');
    final store = FileCommunicationConfigurationStore(file: file);

    final items = [
      const SessionQuickCommand(
        name: 'Ping',
        payload: 'AT',
        kind: QuickCommandKind.text,
        appendCR: true,
        appendLF: true,
      ),
      const SessionQuickCommand(
        name: '',
        payload: 'C:/tmp/app.bin',
        kind: QuickCommandKind.file,
        filePath: 'C:/tmp/app.bin',
        protocolId: 'proto-raw-bin',
        enabled: true,
        delayMs: 250,
        repeatCount: 3,
      ),
    ];

    final writer = QuickCommandCatalog(store: store);
    await writer.ready;
    writer.replaceAll(items);
    await writer.saveNow();
    writer.dispose();

    final reader = QuickCommandCatalog(store: store);
    addTearDown(reader.dispose);
    await reader.ready;
    final loaded = reader.commands;
    expect(loaded, hasLength(2));
    expect(loaded[0].kind, QuickCommandKind.text);
    expect(loaded[0].appendCR, isTrue);
    expect(loaded[0].enabled, isFalse);
    expect(loaded[0].delayMs, 500);
    expect(loaded[0].repeatCount, 1);
    expect(loaded[1].kind, QuickCommandKind.file);
    expect(loaded[1].displayName(1), '02');
    expect(loaded[1].filePath, 'C:/tmp/app.bin');
    expect(loaded[1].protocolId, 'proto-raw-bin');
    expect(loaded[1].enabled, isTrue);
    expect(loaded[1].delayMs, 250);
    expect(loaded[1].repeatCount, 3);
  });

  testWidgets('名称留空时显示固定序号，批量发送按序号顺序执行已启用指令及重复次数', (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late _RecordingTransport transport;
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport = _RecordingTransport(),
      interfaceScanner: () async => InterfaceScanResult(
        serialPorts: [
          PortDetailInfo(
            portName: 'COM5',
            friendlyName: '批量测试串口',
            hardwareID: '',
            manufactureName: '',
          ),
        ],
        nics: const [],
      ),
    );
    addTearDown(runtime.dispose);

    await tester.pumpWidget(
      CoreChangeNotifierProvider<CommunicationRuntime>.value(
        value: runtime,
        child: const FluentApp(home: SerialPortView()),
      ),
    );
    await tester.pumpAndSettle();

    // 通过会话列表右键菜单新建并打开一个串口会话
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('session-list-body'))),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('新建会话'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('connection-serial-interface')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('串口 · COM5 - 批量测试串口'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('连接'));
    await tester.pumpAndSettle();

    final connId = runtime.snapshot.connections.single.id;
    await tester.tapAt(
      tester.getCenter(find.byKey(ValueKey('session-list-$connId'))),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('打开会话'));
    await tester.pumpAndSettle();

    // 切换到「快捷指令」标签
    await tester.tap(find.byKey(const ValueKey('right-sidebar-tab-quickCommands')));
    await tester.pumpAndSettle();

    // 新建 3 条名称留空的指令（序号应固定显示为 01 / 02 / 03），并在列表中勾选启用 01（重复2次）与 03（重复1次）
    Future<void> addCmd({
      required String payload,
      required String delay,
      required String repeat,
    }) async {
      final emptyAdd = find.byKey(const ValueKey('quick-command-empty-add'));
      if (emptyAdd.evaluate().isNotEmpty) {
        await tester.tap(emptyAdd);
        await tester.pumpAndSettle();
      } else {
        await tester.tapAt(
          tester.getRect(find.byKey(const ValueKey('quick-command-panel'))).center,
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('quick-cmd-menu-new')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('quick-cmd-menu-new-text')));
        await tester.pumpAndSettle();
      }
      await tester.enterText(
        find.byKey(const ValueKey('quick-command-payload-input')),
        payload,
      );
      await tester.enterText(
        find.byKey(const ValueKey('quick-command-delay-input')),
        delay,
      );
      await tester.enterText(
        find.byKey(const ValueKey('quick-command-repeat-input')),
        repeat,
      );
      await tester.tap(find.byKey(const ValueKey('quick-command-save')));
      await tester.pumpAndSettle();
    }

    await addCmd(payload: 'CMD1', delay: '0', repeat: '2');
    await addCmd(payload: 'CMD2', delay: '0', repeat: '1');
    await addCmd(payload: 'CMD3', delay: '0', repeat: '1');

    // 名称留空时发送按键显示发送图标，不再显示序号；类型列显示 T
    expect(find.text('01'), findsNothing);
    expect(find.text('02'), findsNothing);
    expect(find.text('03'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('quick-command-panel')),
        matching: find.byIcon(FluentAppIcons.send),
      ),
      findsNWidgets(3),
    );
    expect(find.text('T'), findsNWidgets(3));

    // 单击不同行在单帧内立即切换选中背景，无双击 300ms 延迟
    Color? rowBg(int idx) {
      final box = tester.widget<Container>(
        find.byKey(ValueKey('quick-command-row-$idx')),
      );
      return (box.decoration as BoxDecoration?)?.color;
    }

    await tester.tap(find.text('CMD1'));
    await tester.pump();
    final selectedBg = rowBg(0);
    await tester.tap(find.text('CMD2'));
    await tester.pump();
    expect(rowBg(1), selectedBg);
    expect(rowBg(0), isNot(selectedBg));

    // 验证列宽相邻联动拉伸：先将重复列拉宽至极限，再向右拉「延迟|重复」分隔线仍可顺畅向右借用重复列空间
    final delayBefore = tester.getCenter(
      find.byKey(const ValueKey('quick-cmd-col-resize-delay')),
    );
    await tester.drag(
      find.byKey(const ValueKey('quick-cmd-col-resize-repeat')),
      const Offset(200, 0),
    );
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const ValueKey('quick-cmd-col-resize-delay')),
      const Offset(24, 0),
    );
    await tester.pumpAndSettle();

    final delayAfter = tester.getCenter(
      find.byKey(const ValueKey('quick-cmd-col-resize-delay')),
    );
    expect(delayAfter.dx, greaterThan(delayBefore.dx + 10));

    // 在指令列表勾选启用第 1 条与第 3 条
    await tester.tap(find.byKey(const ValueKey('quick-command-enable-0')));
    await tester.tap(find.byKey(const ValueKey('quick-command-enable-2')));
    await tester.pumpAndSettle();

    // 未选择发送接口时，启动批量发送不可触发写入
    expect(find.text('接口 0'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('quick-command-batch-toggle')));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pumpAndSettle();
    expect(transport.written, isEmpty);

    // 选择发送接口后启动批量发送（默认单次执行）
    await tester.tap(find.byKey(const ValueKey('quick-command-target-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('quick-command-target-$connId')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('接口 1'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('quick-command-batch-toggle')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(
      transport.written.map(String.fromCharCodes).toList(),
      ['CMD1', 'CMD1', 'CMD3'],
    );
  });

  testWidgets('快捷指令右键菜单新建文件数据源时默认选中二进制传输协议', (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final library = ProtocolLibrary();
    await tester.runAsync(() => library.initialize());
    addTearDown(library.dispose);

    final runtime = CommunicationRuntime(
      transportFactory: (_) async => _RecordingTransport(),
      interfaceScanner: () async =>
          const InterfaceScanResult(serialPorts: [], nics: []),
    );
    addTearDown(runtime.dispose);

    await tester.pumpWidget(
      CoreChangeNotifierProvider<ProtocolLibrary>.value(
        value: library,
        child: CoreChangeNotifierProvider<CommunicationRuntime>.value(
          value: runtime,
          child: const FluentApp(
            home: SerialPortView(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 切换到「快捷指令」标签
    await tester.tap(find.byKey(const ValueKey('right-sidebar-tab-quickCommands')));
    await tester.pumpAndSettle();

    // 在表格空白区右键打开菜单
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('quick-command-body'))),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('quick-cmd-menu-new')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-cmd-menu-find')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-cmd-menu-clear')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-cmd-menu-sort')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-cmd-menu-save')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-cmd-menu-import')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-cmd-menu-export')), findsOneWidget);

    // 展开「新建(N)」并选择「文件数据源...」
    await tester.tap(find.byKey(const ValueKey('quick-cmd-menu-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('quick-cmd-menu-new-file')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('quick-command-file-path-input')), findsOneWidget);
    expect(find.text(rawBinaryProtocolName), findsOneWidget);

    // 填写路径并保存
    await tester.enterText(
      find.byKey(const ValueKey('quick-command-file-path-input')),
      'C:/firmware/demo.bin',
    );
    await tester.tap(find.byKey(const ValueKey('quick-command-save')));
    await tester.pumpAndSettle();

    expect(find.text('demo.bin'), findsOneWidget);
  });

  testWidgets('右侧边栏切换标签保留会话筛选状态，拖拽调宽与拆分调高顺畅生效', (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final runtime = CommunicationRuntime(
      transportFactory: (_) async => _RecordingTransport(),
      interfaceScanner: () async =>
          const InterfaceScanResult(serialPorts: [], nics: []),
    );
    addTearDown(runtime.dispose);

    await tester.pumpWidget(
      CoreChangeNotifierProvider<CommunicationRuntime>.value(
        value: runtime,
        child: const FluentApp(home: SerialPortView()),
      ),
    );
    await tester.pumpAndSettle();

    // 在会话面板输入筛选词，切到「快捷指令」再切回「会话」，筛选文本保持不丢失
    await tester.enterText(
      find.byKey(const ValueKey('session-list-filter')),
      'COM9',
    );
    await tester.pump();
    await tester.tap(
      find.byKey(const ValueKey('right-sidebar-tab-quickCommands')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('right-sidebar-tab-sessions')));
    await tester.pump();
    expect(
      tester
          .widget<FluentTextBox>(find.byKey(const ValueKey('session-list-filter')))
          .controller!
          .text,
      'COM9',
    );

    // 拆分后拖拽上下分隔条，上下窗口高度比例实时变化
    await tester.tap(find.byKey(const ValueKey('right-sidebar-gear-top')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('拆分'));
    await tester.pumpAndSettle();

    final topPaneBefore = tester.getSize(
      find.byKey(const ValueKey('right-sidebar-pane-0')),
    );
    final divider = find.byKey(const ValueKey('right-sidebar-split-resize-0'));
    await tester.drag(divider, const Offset(0, 80));
    await tester.pump();
    final topPaneAfter = tester.getSize(
      find.byKey(const ValueKey('right-sidebar-pane-0')),
    );
    expect(topPaneAfter.height, greaterThan(topPaneBefore.height + 50));
    await tester.pump(kDoubleTapTimeout);
    await tester.tap(divider);
    await tester.pump(kDoubleTapMinTime);
    await tester.tap(divider);
    await tester.pump();
    expect(
      tester.getSize(find.byKey(const ValueKey('right-sidebar-pane-0'))).height,
      closeTo(topPaneBefore.height, 1),
    );
    await tester.pump(kDoubleTapMinTime);
  });

  testWidgets('快捷指令面板唤出右键菜单后点击面板空白处可关闭菜单', (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final runtime = CommunicationRuntime(
      transportFactory: (_) async => _RecordingTransport(),
      interfaceScanner: () async =>
          const InterfaceScanResult(serialPorts: [], nics: []),
    );
    addTearDown(runtime.dispose);

    await tester.pumpWidget(
      CoreChangeNotifierProvider<CommunicationRuntime>.value(
        value: runtime,
        child: const FluentApp(home: SerialPortView()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('right-sidebar-tab-quickCommands')),
    );
    await tester.pumpAndSettle();

    final bodyRect = tester.getRect(
      find.byKey(const ValueKey('quick-command-body')),
    );
    // 在快捷指令表格空白区右键唤出菜单
    await tester.tapAt(
      bodyRect.center,
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick-cmd-menu-new')), findsOneWidget);

    // 点击同一面板内的空白区域，菜单应立即关闭
    await tester.tapAt(Offset(bodyRect.left + 12, bodyRect.bottom - 12));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick-cmd-menu-new')), findsNothing);

    // 再次唤出后点击面板外部空白区域，菜单也应关闭
    await tester.tapAt(
      bodyRect.center,
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick-cmd-menu-new')), findsOneWidget);
    await tester.tapAt(const Offset(40, 40));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick-cmd-menu-new')), findsNothing);

    // 切回会话列表标签，右键唤出菜单后点击空白区域也应关闭
    await tester.tap(find.byKey(const ValueKey('right-sidebar-tab-sessions')));
    await tester.pumpAndSettle();
    final sessionBodyRect = tester.getRect(
      find.byKey(const ValueKey('session-list-body')),
    );
    await tester.tapAt(
      sessionBodyRect.center,
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.text('新建会话'), findsOneWidget);
    await tester.tapAt(
      Offset(sessionBodyRect.left + 12, sessionBodyRect.bottom - 12),
    );
    await tester.pumpAndSettle();
    expect(find.text('新建会话'), findsNothing);
  });

  testWidgets('快捷指令支持按住 Ctrl 多选、批量复制与批量删除', (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final runtime = CommunicationRuntime(
      transportFactory: (_) async => _RecordingTransport(),
      interfaceScanner: () async =>
          const InterfaceScanResult(serialPorts: [], nics: []),
    );
    addTearDown(runtime.dispose);

    await tester.pumpWidget(
      CoreChangeNotifierProvider<CommunicationRuntime>.value(
        value: runtime,
        child: const FluentApp(home: SerialPortView()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('right-sidebar-tab-quickCommands')),
    );
    await tester.pumpAndSettle();

    final catalog = tester
        .state<QuickCommandPanelState>(find.byType(QuickCommandPanel))
        .catalog;
    catalog.appendAll(const [
      SessionQuickCommand(
        name: 'CmdA',
        payload: 'AT+A',
        kind: QuickCommandKind.text,
      ),
      SessionQuickCommand(
        name: 'CmdB',
        payload: 'AT+B',
        kind: QuickCommandKind.text,
      ),
      SessionQuickCommand(
        name: 'CmdC',
        payload: 'AT+C',
        kind: QuickCommandKind.text,
      ),
    ]);
    await tester.pumpAndSettle();

    Color? rowBg(int index) {
      final container = tester.widget<Container>(
        find.byKey(ValueKey('quick-command-row-$index')),
      );
      return (container.decoration as BoxDecoration?)?.color;
    }

    final context = tester.element(
      find.byKey(const ValueKey('quick-command-panel')),
    );
    final selectedColor = context.fluentTokens.accentSubtle;

    // 1. 普通单击选中第 0 行
    await tester.tap(find.text('AT+A'));
    await tester.pump();
    expect(rowBg(0), selectedColor);
    expect(rowBg(1), isNot(selectedColor));
    expect(rowBg(2), isNot(selectedColor));

    // 2. 按住 Ctrl 点击第 2 行加入多选，再 Ctrl 点击第 0 行取消，再 Ctrl 选回第 0 行
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(find.text('AT+C'));
    await tester.pump();
    expect(rowBg(0), selectedColor);
    expect(rowBg(1), isNot(selectedColor));
    expect(rowBg(2), selectedColor);

    await tester.tap(find.text('AT+A'));
    await tester.pump();
    expect(rowBg(0), isNot(selectedColor));
    expect(rowBg(2), selectedColor);

    await tester.tap(find.text('AT+A'));
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(rowBg(0), selectedColor);
    expect(rowBg(2), selectedColor);

    // 3. 在已选中的第 2 行上右键，保持多选并展示批量操作菜单
    await tester.tapAt(
      tester.getCenter(find.text('AT+C')),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick-cmd-menu-send')), findsNothing);
    expect(find.byKey(const ValueKey('quick-cmd-menu-edit')), findsNothing);
    expect(find.text('复制 (2项)'), findsOneWidget);
    expect(find.text('删除 (2项)'), findsOneWidget);

    // 4. 批量复制
    await tester.tap(find.byKey(const ValueKey('quick-cmd-menu-duplicate')));
    await tester.pumpAndSettle();
    expect(
      catalog.commands.map((c) => c.name).toList(),
      ['CmdA', 'CmdB', 'CmdC', 'CmdA 副本', 'CmdC 副本'],
    );
    expect(
      catalog.commands.map((c) => c.payload).toList(),
      ['AT+A', 'AT+B', 'AT+C', 'AT+A', 'AT+C'],
    );

    // 5. 原多选仍保留（第 0、2 行），再次右键执行批量删除
    await tester.tapAt(
      tester.getCenter(find.text('AT+A').first),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.text('删除 (2项)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quick-cmd-menu-delete')));
    await tester.pumpAndSettle();
    expect(
      catalog.commands.map((c) => c.name).toList(),
      ['CmdB', 'CmdA 副本', 'CmdC 副本'],
    );

    // 6. 在未选中的行上右键应单选该行并显示单条菜单
    await tester.tapAt(
      tester.getCenter(find.text('AT+B')),
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quick-cmd-menu-send')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick-cmd-menu-edit')), findsOneWidget);
    expect(find.text('复制'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);
    // 关闭右键菜单
    await tester.tapAt(const Offset(40, 40));
    await tester.pumpAndSettle();

    // 7. 按住 Ctrl 长按鼠标左键滑动多选（向下扫选 1..2，回滑到 1 自动撤销 2，再下滑选回 2）
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    final drag = await tester.startGesture(
      tester.getCenter(find.text('AT+A')),
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryMouseButton,
    );
    await tester.pump();
    expect(rowBg(0), selectedColor);
    expect(rowBg(1), selectedColor);
    expect(rowBg(2), isNot(selectedColor));

    await drag.moveTo(tester.getCenter(find.text('AT+C')));
    await tester.pump();
    expect(rowBg(0), selectedColor);
    expect(rowBg(1), selectedColor);
    expect(rowBg(2), selectedColor);

    // 不松手回滑到第 1 行，第 2 行恢复未选中
    await drag.moveTo(tester.getCenter(find.text('AT+A')));
    await tester.pump();
    expect(rowBg(0), selectedColor);
    expect(rowBg(1), selectedColor);
    expect(rowBg(2), isNot(selectedColor));

    // 再次滑到第 2 行并松开鼠标（先松开 Ctrl 再松开鼠标也保留多选）
    await drag.moveTo(tester.getCenter(find.text('AT+C')));
    await tester.pump();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await drag.up();
    await tester.pumpAndSettle();
    expect(rowBg(0), selectedColor);
    expect(rowBg(1), selectedColor);
    expect(rowBg(2), selectedColor);

    // 8. 在已选中的第 0 行按住 Ctrl 左键向下滑到第 1 行，批量取消选中 0..1，仅保留第 2 行
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    final deselectDrag = await tester.startGesture(
      tester.getCenter(find.text('AT+B')),
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryMouseButton,
    );
    await tester.pump();
    await deselectDrag.moveTo(tester.getCenter(find.text('AT+A')));
    await tester.pump();
    await deselectDrag.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(rowBg(0), isNot(selectedColor));
    expect(rowBg(1), isNot(selectedColor));
    expect(rowBg(2), selectedColor);
  });
}
