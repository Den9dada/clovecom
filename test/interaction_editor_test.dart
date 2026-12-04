import 'dart:convert';
import 'package:clovecom/features/protocol_editor/protocol_editor.dart';
import 'package:clovecom/features/protocol_editor/protocol_editor_page.dart';
import 'package:clovecom/shared/design_system/desktop_theme.dart';
import 'package:clovecom/shared/design_system/widgets/ds_toast.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/protocol_messages.dart';

void main() {
  testWidgets('解析与交互列表切换保留草稿，错误脚本可编辑和保存', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = ProtocolLibrary();
    await tester.runAsync(() => app.initialize());
    app.importProtocol(jsonEncode(mixedProtocol().toJson()));
    final draft = (await tester.runAsync(
      () async => app.createInteraction('控制脚本', InteractionPurpose.control),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            DsToastHost(key: DsToastHostState.rootKey, child: child!),
        home: Scaffold(body: ProtocolEditorPage(library: app)),
      ),
    );
    await tester.tap(find.text('交互协议编辑'));
    await tester.pump();
    await tester.runAsync(() => tester.tap(find.text('控制脚本 *')));
    await tester.pump();
    // 自动校验也显示等待动画，先让真实 Lua 进程完成再等待界面稳定。
    for (var i = 0; i < 120 && draft.validating; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(draft.validating, isFalse);
    final panel = find.byKey(const ValueKey('interaction-find-panel'));
    final original = tester.getRect(panel);
    await tester.drag(
      find.byKey(const ValueKey('interaction-find-resize')),
      const Offset(-100, 0),
    );
    await tester.pump();
    expect(tester.getRect(panel).width, greaterThan(original.width));
    expect(tester.getRect(panel).right, closeTo(original.right, 0.5));
    expect(
      tester.getCenter(find.text('保存')).dy,
      closeTo(tester.getCenter(find.text('解析协议编辑')).dy, 2),
    );
    final originalSource = draft.source;
    await tester.tap(find.text('接口说明'));
    await tester.pump();
    for (
      var i = 0;
      i < 40 &&
          find.byKey(const ValueKey('lua-api-chapters')).evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    final apiPanel = find.byKey(const ValueKey('lua-api-panel'));
    final workspace = find.byKey(const ValueKey('interaction-workspace'));
    expect(apiPanel, findsOneWidget);
    expect(
      tester.getSize(apiPanel).width,
      closeTo(tester.getSize(workspace).width - 32, 0.5),
    );
    expect(
      tester.getSize(apiPanel).height,
      closeTo((tester.getSize(workspace).height - 28) / 2, 0.5),
    );
    expect(
      tester.getRect(apiPanel).top,
      closeTo(tester.getRect(workspace).top + 12, 0.5),
    );
    expect(find.text('API约定'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lua-usage-tab')));
    await tester.pumpAndSettle();
    expect(find.text('使用概览'), findsOneWidget);
    expect(find.text('API约定'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('lua-api-chapters')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编写完整脚本').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('return {run=function(ctx)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lua-api-tab')));
    await tester.pumpAndSettle();
    expect(find.text('全部API说明'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('lua-api-chapters')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('接口配置与运行时状态').last);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('ctx.data_source:describe()', findRichText: true),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('lua-api-chapters')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('文件输出').last);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('ctx.outputs.file:create', findRichText: true),
      findsOneWidget,
    );
    tester.view.physicalSize = const Size(800, 700);
    await tester.pump();
    expect(
      tester.getSize(apiPanel).width,
      closeTo(tester.getSize(workspace).width - 32, 0.5),
    );
    expect(
      tester.getSize(apiPanel).height,
      closeTo((tester.getSize(workspace).height - 28) / 2, 0.5),
    );
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(1280, 900);
    await tester.pump();
    final initialApiRect = tester.getRect(apiPanel);
    final apiResize = find.byKey(const ValueKey('lua-api-resize'));
    await tester.drag(apiResize, const Offset(0, 80));
    await tester.pump();
    expect(tester.getRect(apiPanel).height, greaterThan(initialApiRect.height));
    expect(tester.getRect(apiPanel).top, closeTo(initialApiRect.top, 0.5));
    await tester.drag(apiResize, const Offset(0, -1000));
    await tester.pump();
    expect(tester.getSize(apiPanel).height, closeTo(200, 0.5));
    await tester.drag(apiResize, const Offset(0, 1000));
    await tester.pump();
    expect(
      tester.getSize(apiPanel).height,
      closeTo(tester.getSize(workspace).height - 108, 0.5),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('lua-api-close')));
    await tester.pump();
    expect(apiPanel, findsNothing);
    expect(draft.source, originalSource);
    final editor = find.byWidgetPredicate(
      (w) => w is TextField && w.key == ValueKey(draft.id),
    );
    await tester.enterText(editor, 'local a = 1\nlocal b = 2\nreturn {}');
    await tester.pump();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    final codeRect = tester.getRect(
      find.byKey(const ValueKey('interaction-code-hover')),
    );
    await mouse.moveTo(codeRect.topLeft + const Offset(20, 34));
    await tester.pump();
    final hoverLine = find.byKey(const ValueKey('interaction-hover-line'));
    final secondLineRect = tester.getRect(hoverLine);
    expect(secondLineRect.top, closeTo(codeRect.top + 29, 0.5));
    expect(secondLineRect.height, closeTo(21, 0.5));
    expect(tester.widget<TextField>(editor).decoration!.filled, isFalse);
    await mouse.moveTo(codeRect.topLeft + const Offset(20, 55));
    await tester.pump();
    expect(
      tester.getRect(hoverLine).top,
      closeTo(secondLineRect.top + 21, 0.5),
    );
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(hoverLine, findsNothing);
    await mouse.removePointer();
    List<InlineSpan> lineNumbers() =>
        (tester
                    .widget<Text>(
                      find.byKey(const ValueKey('interaction-line-numbers')),
                    )
                    .textSpan!
                as TextSpan)
            .children!;
    expect(lineNumbers()[2].style?.fontWeight, FontWeight.w600);
    final codeController = tester.widget<TextField>(editor).controller!;
    codeController.selection = const TextSelection.collapsed(offset: 12);
    await tester.pump();
    expect(lineNumbers()[1].style?.fontWeight, FontWeight.w600);
    expect(lineNumbers()[2].style, isNull);
    expect(draft.source, 'local a = 1\nlocal b = 2\nreturn {}');
    await tester.enterText(editor, 'return {run=function(}');
    await tester.pump();
    expect(draft.source, 'return {run=function(}');
    final validateButton = find.byKey(
      const ValueKey('interaction-validate-button'),
    );
    final idleButtonRect = tester.getRect(validateButton);
    final progress = find.descendant(
      of: validateButton,
      matching: find.byType(CircularProgressIndicator),
    );
    await tester.runAsync(() => tester.tap(find.text('校验')));
    await tester.pump();
    expect(progress, findsOneWidget);
    expect(tester.getRect(validateButton), idleButtonRect);
    for (var i = 0; i < 120 && progress.evaluate().isNotEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(progress, findsNothing);
    expect(tester.getRect(validateButton), idleButtonRect);
    expect(find.textContaining('校验未通过：发现'), findsOneWidget);
    await tester.tap(find.text('解析协议编辑'));
    await tester.pump();
    expect(find.text('帧结构'), findsOneWidget);
    await tester.tap(find.text('交互协议编辑'));
    await tester.pump();
    await tester.runAsync(() => tester.tap(find.text('控制脚本 *')));
    await tester.pump();
    expect(
      tester.widget<TextField>(editor).controller!.text,
      'return {run=function(}',
    );
    await tester.runAsync(() => tester.tap(find.text('保存')));
    await tester.pump();
    // 保存也会发起真实进程校验；结束前让其完成，避免遗留进程超时计时器。
    for (var i = 0; i < 120 && draft.validating; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(draft.validating, isFalse);
    expect(app.savedInteraction(draft.id)!.source, 'return {run=function(}');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    app.dispose();
  });

  testWidgets(
    '接口说明按键常驻，右键菜单不异常，AI协议编辑提示词可复制，Ctrl+A可全选整篇文档',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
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

      // 清理前序测试在 rootBundle 中缓存的 Future，避免跨测试 Zone 复用导致 FutureBuilder 挂起。
      rootBundle.clear();

      final app = ProtocolLibrary();
      await tester.runAsync(() => app.initialize());

      await tester.pumpWidget(
        MaterialApp(
          theme: buildDesktopTheme(),
          builder: (context, child) =>
              DsToastHost(key: DsToastHostState.rootKey, child: child!),
          home: Scaffold(body: ProtocolEditorPage(library: app)),
        ),
      );

      // 切换到交互协议编辑且未选中任何脚本时，接口说明按键仍常驻显示。
      await tester.tap(find.text('交互协议编辑'));
      await tester.pump();
      final apiButton = find.byKey(const ValueKey('interaction-api-button'));
      expect(apiButton, findsOneWidget);
      expect(find.text('保存'), findsNothing);

      // 未选中脚本也可以打开接口说明面板。
      await tester.tap(apiButton);
      await tester.pump();
      for (
        var i = 0;
        i < 40 &&
            find.byKey(const ValueKey('lua-api-chapters')).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }
      expect(find.byKey(const ValueKey('lua-api-panel')), findsOneWidget);
      expect(find.byKey(const ValueKey('lua-api-chapters')), findsOneWidget);

      // 在接口说明内容区右键，不应触发 BoxConstraints 异常，且应展示中文右键菜单。
      final content = find.byKey(const ValueKey('lua-api-content'));
      final tapPoint = tester.getCenter(content);
      final rightClick = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await rightClick.addPointer(location: tapPoint);
      await tester.pump();
      await rightClick.down(tapPoint);
      await rightClick.up();
      await rightClick.removePointer();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('lua-api-context-menu')), findsOneWidget);
      expect(find.text('全选'), findsOneWidget);
      expect(find.text('Ctrl+A'), findsOneWidget);

      // 通过右键全选 + Ctrl+C 复制，验证选中了从首章到末章的完整内容。
      await tester.tap(find.text('全选'));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(copiedText, isNotNull);
      expect(copiedText, contains('API约定'));
      expect(copiedText, contains('错误码'));
      expect(copiedText, contains('RuntimeUnavailable'));

      // 切换到 AI协议编辑提示词，并验证复制提示词按键。
      copiedText = null;
      await tester.tap(find.byKey(const ValueKey('lua-ai-prompt-tab')));
      await tester.pumpAndSettle();
      expect(find.text('提示词说明'), findsOneWidget);
      final copyPromptButton = find.byKey(
        const ValueKey('lua-ai-prompt-copy'),
      );
      expect(copyPromptButton, findsOneWidget);
      await tester.tap(copyPromptButton);
      await tester.pump();
      expect(copiedText, isNotNull);
      expect(copiedText, contains('protocol-config'));
      expect(copiedText, contains('Lua 交互协议 AI 编辑提示词'));
      expect(
        find.descendant(of: copyPromptButton, matching: find.text('复制')),
        findsOneWidget,
      );
      expect(find.text('已复制 AI 协议编辑提示词'), findsOneWidget);
      expect(find.byKey(const ValueKey('lua-api-transparency')), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);

      // 在 AI协议编辑提示词页也支持 Ctrl+A 全选整篇文档。
      copiedText = null;
      await tester.tapAt(tester.getCenter(content));
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(copiedText, isNotNull);
      expect(copiedText, contains('提示词说明'));
      expect(copiedText, contains('请补充你的协议需求'));

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      app.dispose();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
