import 'dart:io';

import 'package:clovecom/features/communication/communication.dart';
import 'package:clovecom/features/lua/lua.dart';
import 'package:clovecom/features/lua/lua_page.dart';
import 'package:clovecom/features/protocol_editor/protocol_editor.dart';
import 'package:clovecom/shared/design_system/widgets/ds_toast.dart';
import 'package:clovecom_core/shared/transport/comm_gateway.dart';
import 'package:clovecom_core/shared/transport/connection_definition.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/communication_transports.dart';

void main() {
  test('LuaScriptStore 统一落盘 .lua 文件与 manifest.json，重启后保持删除与分类', () async {
    final dir = await Directory.systemTemp.createTemp('clovecom-lua-store-');
    addTearDown(() => dir.delete(recursive: true));

    final store = LuaScriptStore();
    await store.initialize(directory: dir);
    expect(store.listByCategory(LuaScriptCategory.interaction), hasLength(4));
    expect(store.listByCategory(LuaScriptCategory.general), hasLength(1));
    expect(File('${dir.path}/manifest.json').existsSync(), isTrue);

    final general = store.listByCategory(LuaScriptCategory.general).first;
    expect(File('${dir.path}/${general.id}.lua').existsSync(), isTrue);

    await store.upsert(
      const LuaScriptRecord(
        id: 'script-custom-1',
        name: '自定义工具脚本',
        category: LuaScriptCategory.general,
        source: 'print("ok")',
      ),
    );
    await store.remove(general.id);
    store.dispose();

    final reopened = LuaScriptStore();
    await reopened.initialize(directory: dir);
    addTearDown(reopened.dispose);
    final generals = reopened.listByCategory(LuaScriptCategory.general);
    expect(generals, hasLength(1));
    expect(generals.first.id, 'script-custom-1');
    expect(generals.first.source, 'print("ok")');
  });

  test('isInteractionLuaSource 按 protocol-config 头部自动区分交互协议与通用脚本', () {
    expect(
      isInteractionLuaSource('--[[protocol-config\n{"purpose":"control"}\n]]\nreturn {}'),
      isTrue,
    );
    expect(isInteractionLuaSource('-- 普通注释\nprint(123)'), isFalse);
  });

  test('LuaWorkspaceService 可直接运行通用脚本草稿（含 bytes/checksum 与完整标准库）', () async {
    final store = LuaScriptStore();
    await store.initialize();
    final runtime = LuaRuntime();
    final workspace = LuaWorkspaceService(scriptStore: store, runtime: runtime);
    addTearDown(() {
      workspace.dispose();
      store.dispose();
    });

    final draft = workspace.createGeneralScript(
      '测试脚本',
      source: '''
local d = bytes.from_hex("AA 55")
local c = checksum.compute("crc16_modbus", d)
print("HEX=" .. d:to_hex(), "CRC=" .. string.format("%04X", c))
print("CLOCK=" .. tostring(os.clock() >= 0))
''',
    );

    final diags = await workspace.validateGeneralScript(draft.id);
    expect(diags, isEmpty);

    await workspace.runDraft(draft.id);
    for (var i = 0; i < 100 && workspace.isRunning; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(workspace.isRunning, isFalse);
    final output = workspace.consoleEntries.map((e) => e.message).join('\n');
    expect(output, contains('HEX=AA55'));
    expect(output, contains('CLOCK=true'));
    expect(output, contains('运行完成'));
  });

  test('CommunicationRuntime 实现 CommGateway 并通过物理资源锁仲裁临时连接', () async {
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => RecordingTransport(),
    );
    await runtime.initialize();
    addTearDown(runtime.dispose);

    final CommGateway gateway = runtime;
    expect(gateway.listConnections(), isEmpty);

    final config = ConnectionDefinition.forSerial(
      id: 'ephemeral-com9',
      name: '临时串口',
      params: SerialInterfaceParams(
        serialPort: 'COM9',
        baudRate: 115200,
      ),
    );
    final lease = await gateway.openEphemeral(config, holder: 'Lua:测试脚本');
    expect(lease.released, isFalse);

    // 同一物理串口已被占用，再次申请应抛 StateError
    await expectLater(
      gateway.openEphemeral(config, holder: 'Lua:另一个脚本'),
      throwsStateError,
    );

    await lease.release();
    expect(lease.released, isTrue);

    // 释放后可重新申请
    final lease2 = await gateway.openEphemeral(config, holder: 'Lua:另一个脚本');
    await lease2.release();
  });

  testWidgets('LuaPage 展示双分组列表、re_editor 编辑区与接口说明面板', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = LuaScriptStore();
    await tester.runAsync(() => store.initialize());
    final runtime = LuaRuntime();
    final library = ProtocolLibrary(runtime: runtime, scriptStore: store);
    await tester.runAsync(() => library.initialize());
    final workspace = library.createLuaWorkspace();
    addTearDown(() {
      workspace.dispose();
      library.dispose();
      store.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            DsToastHost(key: DsToastHostState.rootKey, child: child!),
        home: Scaffold(
          body: LuaPage(
            workspaceService: workspace,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('lua-group-interaction')), findsOneWidget);
    expect(find.byKey(const ValueKey('lua-group-general')), findsOneWidget);
    expect(find.byKey(const ValueKey('lua-re-editor')), findsOneWidget);

    // 切换到通用脚本，应显示运行按钮与输出标签
    await tester.tap(find.text(generalSampleScriptName));
    await tester.pump();
    expect(find.byKey(const ValueKey('lua-run-btn')), findsOneWidget);
    expect(find.byKey(const ValueKey('lua-tab-output')), findsOneWidget);

    // 打开接口说明浮层
    await tester.tap(find.byKey(const ValueKey('lua-api-toggle')));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byKey(const ValueKey('lua-api-panel')), findsOneWidget);

    // 卸载组件树，验证无残余计时器
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('LuaWorkspaceService 自动响应脚本库初始化与外部校验摘要更新且保留未保存草稿', () async {
    final store = LuaScriptStore();
    final runtime = LuaRuntime();
    final library = ProtocolLibrary(runtime: runtime, scriptStore: store);
    final workspace = library.createLuaWorkspace();
    addTearDown(() {
      workspace.dispose();
      library.dispose();
      store.dispose();
    });

    expect(workspace.initialized, isFalse);
    await library.initialize();
    expect(workspace.initialized, isTrue);
    expect(workspace.interactionDrafts, isNotEmpty);

    // 新建未保存草稿不会在底层 store 通知时被误删
    final unsavedGeneral = workspace.createGeneralScript('未保存脚本');
    final unsavedInteraction = workspace.createInteraction(
      '未保存交互',
      InteractionPurpose.control,
    );
    await store.updateValidatedDigest(
      library.savedInteractions.first.id,
      library.savedInteractions.first.digest,
    );
    expect(workspace.draftById(unsavedGeneral.id), isNotNull);
    expect(workspace.interaction(unsavedInteraction.id).isNew, isTrue);
    expect(
      workspace.interaction(library.savedInteractions.first.id).runnable,
      isTrue,
    );
  });
}
