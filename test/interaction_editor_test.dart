import 'dart:convert';

import 'package:clovecom/features/lua/lua.dart';
import 'package:clovecom/features/lua/lua_page.dart';
import 'package:clovecom/features/protocol_editor/protocol_editor.dart';
import 'package:clovecom/features/protocol_editor/protocol_editor_page.dart';
import 'package:clovecom/shared/design_system/widgets/ds_toast.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/protocol_messages.dart';

void main() {
  testWidgets('协议编辑页专注解析协议，不再包含交互协议子标签', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final library = ProtocolLibrary();
    await tester.runAsync(() => library.initialize());
    library.importProtocol(jsonEncode(mixedProtocol().toJson()));
    addTearDown(library.dispose);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            DsToastHost(key: DsToastHostState.rootKey, child: child!),
        home: Scaffold(body: ProtocolEditorPage(library: library)),
      ),
    );
    await tester.pump();

    expect(find.text('交互协议编辑'), findsNothing);
    expect(find.text('解析协议编辑'), findsNothing);
    expect(find.text('协议列表'), findsOneWidget);
  });

  testWidgets('Lua 页管理交互协议草稿、查找面板、校验保存与接口说明文档', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = LuaScriptStore();
    await tester.runAsync(() => store.initialize());
    final runtime = LuaRuntime();
    final library = ProtocolLibrary(runtime: runtime, scriptStore: store);
    await tester.runAsync(() => library.initialize());
    final workspace = LuaWorkspaceService(scriptStore: store, runtime: runtime);
    workspace.syncFromStore();
    final draft = (await tester.runAsync(
      () async => workspace.createInteraction('控制脚本', InteractionPurpose.control),
    ))!;
    addTearDown(() {
      rootBundle.clear();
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
            protocolLibrary: library,
            workspaceService: workspace,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() => tester.tap(find.text('控制脚本 *')));
    await tester.pump();

    for (var i = 0; i < 120 && draft.validating; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(draft.validating, isFalse);

    // 打开查找栏
    await tester.tap(find.byKey(const ValueKey('lua-find-toggle')));
    await tester.pump();
    expect(find.byKey(const ValueKey('lua-find-panel')), findsOneWidget);

    // 打开接口说明浮层并切换标签
    await tester.tap(find.byKey(const ValueKey('lua-api-toggle')));
    await tester.pump();
    for (var i = 0;
        i < 40 &&
            find.byKey(const ValueKey('lua-api-chapters')).evaluate().isEmpty;
        i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('lua-api-panel')), findsOneWidget);
    expect(find.text('API约定'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('lua-usage-tab')));
    await tester.pumpAndSettle();
    expect(find.text('使用概览'), findsOneWidget);

    // 保存新建交互协议
    await tester.tap(find.byKey(const ValueKey('lua-save-btn')));
    await tester.pump();
    for (var i = 0; i < 60 && draft.isDirty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    expect(library.savedInteraction(draft.id), isNotNull);

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
    '接口说明面板右键菜单不异常，AI协议编辑提示词可复制',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? clipboardText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboardText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final store = LuaScriptStore();
      await tester.runAsync(() => store.initialize());
      final runtime = LuaRuntime();
      final library = ProtocolLibrary(runtime: runtime, scriptStore: store);
      await tester.runAsync(() => library.initialize());
      final workspace = LuaWorkspaceService(
        scriptStore: store,
        runtime: runtime,
      );
      workspace.syncFromStore();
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
              protocolLibrary: library,
              workspaceService: workspace,
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('lua-api-toggle')));
      await tester.pump();
      for (var i = 0;
          i < 40 &&
              find.byKey(const ValueKey('lua-api-chapters')).evaluate().isEmpty;
          i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }

      expect(find.byKey(const ValueKey('lua-api-chapters')), findsOneWidget);
      // 切换到 Lua编辑提示词：验证交互协议与通用脚本两套提示词均可切换并复制
      await tester.tap(find.byKey(const ValueKey('lua-ai-prompt-tab')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('lua-prompt-interaction')), findsOneWidget);
      expect(find.byKey(const ValueKey('lua-prompt-general')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('lua-ai-prompt-copy')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(clipboardText, contains('交互协议'));

      await tester.tap(find.byKey(const ValueKey('lua-prompt-general')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byKey(const ValueKey('lua-ai-prompt-copy')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(clipboardText, contains('通用脚本'));

      // 右键点击接口文档区域不抛出异常
      final apiPanel = find.byKey(const ValueKey('lua-api-panel'));
      final rightClick = await tester.startGesture(
        tester.getCenter(apiPanel),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await rightClick.up();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);

      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
