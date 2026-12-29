import 'dart:io';

import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/application/session_layout.dart';
import 'package:clovecom/features/communication/presentation/communication_session_workspace.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/communication_transports.dart' show add, RecordingTransport;

void main() {
  group('resolveSessionDropZone', () {
    const size = Size(400, 200);

    test('识别四边 25% 拆分区域与中心 50%x50% 合并区域', () {
      expect(
        resolveSessionDropZone(const Offset(40, 100), size),
        SessionDrop.left,
      );
      expect(
        resolveSessionDropZone(const Offset(360, 100), size),
        SessionDrop.right,
      );
      expect(
        resolveSessionDropZone(const Offset(200, 20), size),
        SessionDrop.top,
      );
      expect(
        resolveSessionDropZone(const Offset(200, 180), size),
        SessionDrop.bottom,
      );
      expect(
        resolveSessionDropZone(const Offset(200, 100), size),
        SessionDrop.tabs,
      );
      expect(
        resolveSessionDropZone(const Offset(100, 50), size),
        SessionDrop.tabs,
      );
    });

    test('四角按相对归一化距离最近边判定并钳位越界坐标', () {
      // x=0.05, y=0.10 -> left 更近
      expect(
        resolveSessionDropZone(const Offset(20, 20), size),
        SessionDrop.left,
      );
      // x=0.10, y=0.05 -> top 更近
      expect(
        resolveSessionDropZone(const Offset(40, 10), size),
        SessionDrop.top,
      );
      // 1-x=0.05, 1-y=0.10 -> right 更近
      expect(
        resolveSessionDropZone(const Offset(380, 180), size),
        SessionDrop.right,
      );
      // 越界坐标钳位后仍能返回最近边
      expect(
        resolveSessionDropZone(const Offset(-50, 100), size),
        SessionDrop.left,
      );
      expect(
        resolveSessionDropZone(const Offset(200, 500), size),
        SessionDrop.bottom,
      );
    });

    test('零或负尺寸返回 null', () {
      expect(resolveSessionDropZone(Offset.zero, Size.zero), isNull);
      expect(
        resolveSessionDropZone(const Offset(10, 10), const Size(0, 100)),
        isNull,
      );
      expect(
        resolveSessionDropZone(const Offset(10, 10), const Size(100, -1)),
        isNull,
      );
    });

    test('边缘被拒绝时，角落吸附到邻近有效边缘，中段回退到合并区，合并也被拒则返回 null', () {
      // top 被拒，上边缘中段回退到 tabs
      expect(
        resolveSessionDropZone(
          const Offset(200, 10),
          size,
          isAllowed: (z) => z != SessionDrop.top,
        ),
        SessionDrop.tabs,
      );
      // top 被拒，但左上角仍满足 left < 0.25 -> 吸附到 left
      expect(
        resolveSessionDropZone(
          const Offset(40, 10),
          size,
          isAllowed: (z) => z != SessionDrop.top,
        ),
        SessionDrop.left,
      );
      // tabs 被拒且指针在中心 -> null
      expect(
        resolveSessionDropZone(
          const Offset(200, 100),
          size,
          isAllowed: (z) => z != SessionDrop.tabs,
        ),
        isNull,
      );
    });
  });

  group('SessionLayout.isAdjacentInDirection', () {
    test('上下双窗格 V(COM9, COM10) 仅紧邻同向边缘为 true', () {
      final com9 = SessionGroup(['com9']);
      final com10 = SessionGroup(['com10']);
      final layout = SessionSplit(com9, com10, horizontal: false);

      expect(
        layout.isAdjacentInDirection(com9, com10, SessionDrop.top),
        isTrue,
      );
      expect(
        layout.isAdjacentInDirection(com10, com9, SessionDrop.bottom),
        isTrue,
      );
      for (final d in [
        SessionDrop.left,
        SessionDrop.right,
        SessionDrop.bottom,
        SessionDrop.tabs,
      ]) {
        expect(layout.isAdjacentInDirection(com9, com10, d), isFalse);
      }
      for (final d in [
        SessionDrop.left,
        SessionDrop.right,
        SessionDrop.top,
        SessionDrop.tabs,
      ]) {
        expect(layout.isAdjacentInDirection(com10, com9, d), isFalse);
      }
    });

    test('左右双窗格 H(COM9, COM10) 仅紧邻同向边缘为 true', () {
      final com9 = SessionGroup(['com9']);
      final com10 = SessionGroup(['com10']);
      final layout = SessionSplit(com9, com10, horizontal: true);

      expect(
        layout.isAdjacentInDirection(com9, com10, SessionDrop.left),
        isTrue,
      );
      expect(
        layout.isAdjacentInDirection(com10, com9, SessionDrop.right),
        isTrue,
      );
      expect(
        layout.isAdjacentInDirection(com9, com10, SessionDrop.right),
        isFalse,
      );
      expect(
        layout.isAdjacentInDirection(com9, com10, SessionDrop.top),
        isFalse,
      );
      expect(
        layout.isAdjacentInDirection(com10, com9, SessionDrop.left),
        isFalse,
      );
    });

    test('三窗格同向链中相邻窗格为 true，跨窗格为 false', () {
      final g1 = SessionGroup(['com9']);
      final g2 = SessionGroup(['com10']);
      final g3 = SessionGroup(['com7']);
      final rightNested = SessionSplit(
        g1,
        SessionSplit(g2, g3, horizontal: true),
        horizontal: true,
      );
      expect(
        rightNested.isAdjacentInDirection(g1, g2, SessionDrop.left),
        isTrue,
      );
      expect(
        rightNested.isAdjacentInDirection(g2, g1, SessionDrop.right),
        isTrue,
      );
      expect(
        rightNested.isAdjacentInDirection(g2, g3, SessionDrop.left),
        isTrue,
      );
      expect(
        rightNested.isAdjacentInDirection(g1, g3, SessionDrop.left),
        isFalse,
      );

      final leftNested = SessionSplit(
        SessionSplit(g1, g2, horizontal: true),
        g3,
        horizontal: true,
      );
      expect(
        leftNested.isAdjacentInDirection(g2, g3, SessionDrop.left),
        isTrue,
      );
      expect(
        leftNested.isAdjacentInDirection(g3, g2, SessionDrop.right),
        isTrue,
      );
      expect(
        leftNested.isAdjacentInDirection(g1, g3, SessionDrop.left),
        isFalse,
      );
    });

    test('三窗格 L 型布局异向相邻为 false，同向相邻为 true', () {
      final com9 = SessionGroup(['com9']);
      final com10 = SessionGroup(['com10']);
      final com7 = SessionGroup(['com7']);
      final lShape = SessionSplit(
        com9,
        SessionSplit(com10, com7, horizontal: false),
        horizontal: true,
      );
      expect(
        lShape.isAdjacentInDirection(com9, com10, SessionDrop.left),
        isFalse,
      );
      expect(
        lShape.isAdjacentInDirection(com9, com7, SessionDrop.left),
        isFalse,
      );
      expect(
        lShape.isAdjacentInDirection(com10, com7, SessionDrop.top),
        isTrue,
      );
      expect(
        lShape.isAdjacentInDirection(com7, com10, SessionDrop.bottom),
        isTrue,
      );
    });
  });

  group('resolveSessionDropPreviewRect', () {
    const pane = Size(400, 300);

    test('五种落点精确对应整组半区或全区并留出 4px 内缩', () {
      expect(
        resolveSessionDropPreviewRect(SessionDrop.tabs, pane),
        const Rect.fromLTRB(4, 4, 396, 296),
      );
      expect(
        resolveSessionDropPreviewRect(SessionDrop.left, pane),
        const Rect.fromLTRB(4, 4, 196, 296),
      );
      expect(
        resolveSessionDropPreviewRect(SessionDrop.right, pane),
        const Rect.fromLTRB(204, 4, 396, 296),
      );
      expect(
        resolveSessionDropPreviewRect(SessionDrop.top, pane),
        const Rect.fromLTRB(4, 4, 396, 146),
      );
      expect(
        resolveSessionDropPreviewRect(SessionDrop.bottom, pane),
        const Rect.fromLTRB(4, 154, 396, 296),
      );
    });

    test('零尺寸返回 Rect.zero，极小窗格保护宽高恒为正', () {
      expect(
        resolveSessionDropPreviewRect(SessionDrop.left, Size.zero),
        Rect.zero,
      );
      for (final drop in SessionDrop.values) {
        final rect = resolveSessionDropPreviewRect(drop, const Size(12, 10));
        expect(rect.width, greaterThan(0));
        expect(rect.height, greaterThan(0));
      }
    });
  });

  group('CommunicationSessionWorkspace 拖拽预测框与落点一致性', () {
    late Directory root;
    late CommunicationRuntime runtime;
    late CommunicationSessions sessions;

    Future<void> mountWorkspace(
      WidgetTester tester, {
      bool withCom7 = false,
    }) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('workspace-drop-test-'),
      ))!;
      runtime = CommunicationRuntime(
        transportFactory: (_) async => RecordingTransport()..finish(),
      );
      sessions = CommunicationSessions(
        runtime: runtime,
        defaults: DisplayConfig.new,
        historyRoot: () async => root,
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        var cleaned = false;
        final cleanup = runtime.dispose().then((_) async {
          sessions.dispose();
          if (await root.exists()) await root.delete(recursive: true);
          cleaned = true;
        });
        for (var retry = 0; retry < 80 && !cleaned; retry++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
        await cleanup;
      });
      await tester.runAsync(() async {
        await sessions.ready;
        add(runtime, 'com9');
        add(runtime, 'com10');
        await sessions.connect('com9', sessions.layout.groups.first);
        await sessions.connect('com10', sessions.layout.groups.first);
        if (withCom7) {
          add(runtime, 'com7');
          await sessions.connect('com7', sessions.layout.groups.first);
        }
      });

      await tester.pumpWidget(
        FluentApp(
          mountToastHost: false,
          home: CommunicationSessionWorkspace(
            sessions: sessions,
            content: (context, session, connection) => ColoredBox(
              key: ValueKey('pane-body-${session.id}'),
              color: context.fluentTokens.bgPanel,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('鼠标跨标签与关闭按钮时，每个提示浮层都有对应的语义父节点', (tester) async {
      await mountWorkspace(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      addTearDown(mouse.removePointer);
      for (final key in [
        'session-tab-com9',
        'session-close-com9',
        'session-tab-com10',
      ]) {
        await mouse.moveTo(tester.getCenter(find.byKey(ValueKey(key))));
        await tester.pump(const Duration(milliseconds: 550));
        await tester.pump(const Duration(milliseconds: 120));
        final parents = <Object>{};
        final children = <Object>{};
        bool visit(SemanticsNode node) {
          if (node.traversalParentIdentifier case final id?) parents.add(id);
          if (node.traversalChildIdentifier case final id?) children.add(id);
          node.visitChildren(visit);
          return true;
        }

        visit(
          tester
              .binding
              .renderViews
              .single
              .owner!
              .semanticsOwner!
              .rootSemanticsNode!,
        );
        expect(children, isNotEmpty, reason: '应显示悬停提示 $key');
        expect(children.difference(parents), isEmpty, reason: key);
      }
    }, semanticsEnabled: true);

    Rect groupBounds(WidgetTester tester, SessionGroup group) {
      return tester.getRect(
        find.byWidgetPredicate(
          (w) => w is FocusTraversalGroup && w.key == ObjectKey(group),
        ),
      );
    }

    void expectRectClose(Rect actual, Rect expected, {double tolerance = 2.0}) {
      expect((actual.left - expected.left).abs(), lessThanOrEqualTo(tolerance));
      expect((actual.top - expected.top).abs(), lessThanOrEqualTo(tolerance));
      expect(
        (actual.right - expected.right).abs(),
        lessThanOrEqualTo(tolerance),
      );
      expect(
        (actual.bottom - expected.bottom).abs(),
        lessThanOrEqualTo(tolerance),
      );
    }

    Finder previewFor(SessionDrop drop) =>
        find.byKey(ValueKey('session-drop-preview-${drop.name}'));

    Finder anyPreview() => find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith(
            'session-drop-preview-',
          ) &&
          (w.key! as ValueKey<String>).value != 'session-drop-preview-frame',
    );

    testWidgets('跨窗格拖拽悬停五个区域时预测框精准覆盖整组目标半区/全区', (tester) async {
      await mountWorkspace(tester);
      sessions.move('com10', sessions.layout.groups.first, SessionDrop.right);
      await tester.pumpAndSettle();

      final targetGroup = sessions.layout.groups.last;
      final targetPaneRect = groupBounds(tester, targetGroup);
      final targetBodyRect = tester.getRect(
        find.byKey(const ValueKey('pane-body-com10')),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('session-tab-com9'))),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();

      final probes = <(SessionDrop, Offset)>[
        // H(com9, com10) 下 com9 拖向 com10 左边缘属冗余拆分，平滑回退为合并到标签页
        (
          SessionDrop.tabs,
          Offset(
            targetBodyRect.left + targetBodyRect.width * 0.1,
            targetBodyRect.center.dy,
          ),
        ),
        (
          SessionDrop.right,
          Offset(
            targetBodyRect.right - targetBodyRect.width * 0.1,
            targetBodyRect.center.dy,
          ),
        ),
        (
          SessionDrop.top,
          Offset(
            targetBodyRect.center.dx,
            targetBodyRect.top + targetBodyRect.height * 0.1,
          ),
        ),
        (
          SessionDrop.bottom,
          Offset(
            targetBodyRect.center.dx,
            targetBodyRect.bottom - targetBodyRect.height * 0.1,
          ),
        ),
        (SessionDrop.tabs, targetBodyRect.center),
        (
          SessionDrop.tabs,
          Offset(
            targetPaneRect.left + targetPaneRect.width * 0.7,
            targetPaneRect.top + 16,
          ),
        ),
      ];

      for (final (expectedDrop, pointer) in probes) {
        await gesture.moveTo(pointer);
        await tester.pumpAndSettle();

        expect(previewFor(expectedDrop), findsOneWidget);
        final localPreview = resolveSessionDropPreviewRect(
          expectedDrop,
          Size(targetPaneRect.width - 2, targetPaneRect.height - 2),
        );
        final expectedGlobal = localPreview.shift(
          targetPaneRect.topLeft + const Offset(1, 1),
        );
        expectRectClose(
          tester.getRect(previewFor(expectedDrop)),
          expectedGlobal,
        );
      }

      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(anyPreview(), findsNothing);
    });

    testWidgets('上下双窗格中紧邻冗余边缘平滑回退为合并，左上角吸附到左侧', (tester) async {
      await mountWorkspace(tester);
      sessions.move('com10', sessions.layout.groups.first, SessionDrop.bottom);
      await tester.pumpAndSettle();

      final com9Group = sessions.layout.groups.firstWhere(
        (g) => g.tabs.contains('com9'),
      );
      final com10Group = sessions.layout.groups.firstWhere(
        (g) => g.tabs.contains('com10'),
      );
      final com10Body = tester.getRect(
        find.byKey(const ValueKey('pane-body-com10')),
      );
      final com9Body = tester.getRect(
        find.byKey(const ValueKey('pane-body-com9')),
      );

      // COM9 -> COM10 上边缘中段：不再出现「拆分到上方」，而是平滑回退为「合并到标签页」
      final dragDown = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('session-tab-com9'))),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await dragDown.moveTo(
        Offset(com10Body.center.dx, com10Body.top + com10Body.height * 0.08),
      );
      await tester.pumpAndSettle();
      expect(previewFor(SessionDrop.top), findsNothing);
      expect(previewFor(SessionDrop.tabs), findsOneWidget);

      // COM9 -> COM10 左上角：top 被屏蔽后顺滑吸附到 left
      await dragDown.moveTo(
        Offset(
          com10Body.left + com10Body.width * 0.10,
          com10Body.top + com10Body.height * 0.05,
        ),
      );
      await tester.pumpAndSettle();
      expect(previewFor(SessionDrop.left), findsOneWidget);
      await dragDown.cancel();
      await tester.pumpAndSettle();

      // 反向 COM10 -> COM9 下边缘中段：平滑回退为合并到标签页
      final dragUp = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('session-tab-com10'))),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await dragUp.moveTo(
        Offset(com9Body.center.dx, com9Body.bottom - com9Body.height * 0.08),
      );
      await tester.pumpAndSettle();
      expect(previewFor(SessionDrop.bottom), findsNothing);
      expect(previewFor(SessionDrop.tabs), findsOneWidget);
      await dragUp.cancel();
      await tester.pumpAndSettle();

      // 冗余 move() 不改变自定义分屏比例
      sessions.resize(sessions.layout as SessionSplit, 0.35);
      sessions.move('com9', com10Group, SessionDrop.top);
      sessions.move('com10', com9Group, SessionDrop.bottom);
      expect((sessions.layout as SessionSplit).ratio, 0.35);
    });

    testWidgets('跨窗格分别在左/右/上/下/标签栏松手后布局与预测方向一致', (tester) async {
      await mountWorkspace(tester);

      for (final drop in SessionDrop.values) {
        // left 方向在上下布局下测试（避免左右布局中紧邻冗余）；其余在左右布局下测试
        final baseDrop = drop == SessionDrop.left
            ? SessionDrop.bottom
            : SessionDrop.right;
        if (sessions.layout.groups.length == 2) {
          sessions.merge(sessions.layout.groups.last);
          await tester.pumpAndSettle();
        }
        sessions.move('com10', sessions.layout.groups.first, baseDrop);
        await tester.pumpAndSettle();
        final targetGroup = sessions.layout.groups.firstWhere(
          (g) => g.tabs.contains('com10'),
        );
        final targetPaneRect = groupBounds(tester, targetGroup);
        final targetBodyRect = tester.getRect(
          find.byKey(const ValueKey('pane-body-com10')),
        );
        final pointer = switch (drop) {
          SessionDrop.left => Offset(
            targetBodyRect.left + targetBodyRect.width * 0.1,
            targetBodyRect.center.dy,
          ),
          SessionDrop.right => Offset(
            targetBodyRect.right - targetBodyRect.width * 0.1,
            targetBodyRect.center.dy,
          ),
          SessionDrop.top => Offset(
            targetBodyRect.center.dx,
            targetBodyRect.top + targetBodyRect.height * 0.1,
          ),
          SessionDrop.bottom => Offset(
            targetBodyRect.center.dx,
            targetBodyRect.bottom - targetBodyRect.height * 0.1,
          ),
          SessionDrop.tabs => Offset(
            targetPaneRect.left + targetPaneRect.width * 0.7,
            targetPaneRect.top + 16,
          ),
        };

        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('session-tab-com9'))),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump();
        await gesture.moveTo(pointer);
        await tester.pumpAndSettle();
        expect(previewFor(drop), findsOneWidget);
        await gesture.up();
        await tester.pumpAndSettle();

        if (drop == SessionDrop.tabs) {
          expect(sessions.layout, isA<SessionGroup>());
          expect(
            sessions.layout.groups.single.tabs,
            containsAll(['com9', 'com10']),
          );
        } else {
          final split = sessions.layout as SessionSplit;
          expect(
            split.horizontal,
            drop == SessionDrop.left || drop == SessionDrop.right,
          );
          final before = drop == SessionDrop.left || drop == SessionDrop.top;
          expect(split.first.groups.single.tabs, [before ? 'com9' : 'com10']);
          expect(split.second.groups.single.tabs, [before ? 'com10' : 'com9']);
        }
      }
    });

    testWidgets('多标签源组与 L 型异向相邻布局不误拦有效拆分', (tester) async {
      await mountWorkspace(tester, withCom7: true);
      // 构造 V(Group([com9, com7]), Group([com10]))
      sessions.move('com10', sessions.layout.groups.first, SessionDrop.bottom);
      await tester.pumpAndSettle();
      final com10Body = tester.getRect(
        find.byKey(const ValueKey('pane-body-com10')),
      );
      final multiDrag = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('session-tab-com9'))),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await multiDrag.moveTo(
        Offset(com10Body.center.dx, com10Body.top + com10Body.height * 0.08),
      );
      await tester.pumpAndSettle();
      expect(previewFor(SessionDrop.top), findsOneWidget);
      await multiDrag.up();
      await tester.pumpAndSettle();
      expect(sessions.layout.groups.length, 3);

      // 复位并构造 L 型：H(com9, V(com10, com7))
      while (sessions.layout.groups.length > 1) {
        sessions.merge(sessions.layout.groups.last);
      }
      sessions.move('com10', sessions.layout.groups.first, SessionDrop.right);
      final rightGroup = sessions.layout.groups.firstWhere(
        (g) => g.tabs.contains('com10'),
      );
      sessions.move('com7', rightGroup, SessionDrop.bottom);
      await tester.pumpAndSettle();

      final lCom10Body = tester.getRect(
        find.byKey(const ValueKey('pane-body-com10')),
      );
      final lDrag = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('session-tab-com9'))),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await lDrag.moveTo(
        Offset(lCom10Body.left + lCom10Body.width * 0.08, lCom10Body.center.dy),
      );
      await tester.pumpAndSettle();
      expect(previewFor(SessionDrop.left), findsOneWidget);
      await lDrag.up();
      await tester.pumpAndSettle();

      final rootSplit = sessions.layout as SessionSplit;
      expect(rootSplit.horizontal, isFalse);
      expect(rootSplit.first, isA<SessionSplit>());
      expect((rootSplit.first as SessionSplit).horizontal, isTrue);
      expect(rootSplit.second.groups.single.tabs, ['com7']);
    });

    testWidgets('单标签组拖到自身屏蔽预测框且不改变布局', (tester) async {
      await mountWorkspace(tester);
      sessions.move('com10', sessions.layout.groups.first, SessionDrop.right);
      await tester.pumpAndSettle();

      final selfGroup = sessions.layout.groups.firstWhere(
        (g) => g.tabs.contains('com9'),
      );
      final selfRect = groupBounds(tester, selfGroup);
      final selfBody = tester.getRect(
        find.byKey(const ValueKey('pane-body-com9')),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('session-tab-com9'))),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();

      for (final point in [
        Offset(selfBody.left + 12, selfBody.center.dy),
        Offset(selfBody.right - 12, selfBody.center.dy),
        Offset(selfBody.center.dx, selfBody.top + 12),
        selfBody.center,
        Offset(selfRect.left + selfRect.width * 0.7, selfRect.top + 16),
      ]) {
        await gesture.moveTo(point);
        await tester.pumpAndSettle();
        expect(anyPreview(), findsNothing);
      }

      await gesture.up();
      await tester.pumpAndSettle();
      expect(sessions.layout, isA<SessionSplit>());
      expect(sessions.layout.groups.length, 2);
    });

    testWidgets('标签只读，预览后目标被合并时松手不丢失会话也不通知', (tester) async {
      await mountWorkspace(tester);
      final group = sessions.layout.groups.single;
      expect(() => group.tabs.add('invalid'), throwsUnsupportedError);
      var changes = 0;
      void changed() => changes++;
      sessions.addListener(changed);
      sessions.move('com9', group, SessionDrop.right);
      expect(changes, 1);
      final target = sessions.layout.groupOf('com9')!;
      expect(sessions.canDrop('com10', target, SessionDrop.tabs), isTrue);
      final split = sessions.layout as SessionSplit;
      sessions.merge(target);
      expect(changes, 2);
      final before = sessions.layout.toJson();
      sessions.move('com10', target, SessionDrop.tabs);
      sessions.resize(split, 0.2);
      expect(changes, 2);
      expect(sessions.layout.toJson(), before);
      expect(
        sessions.layout.groups.single.tabs,
        unorderedEquals(['com9', 'com10']),
      );
      sessions.removeListener(changed);
    });

    testWidgets('同组标签移动只激活，过期目标不改变布局', (tester) async {
      await mountWorkspace(tester);
      final group = sessions.layout.groups.single;
      final tabs = group.tabs.toList();
      expect(sessions.canDrop('com9', group, SessionDrop.tabs), isFalse);
      expect(sessions.canDrop('com9', group, SessionDrop.right), isTrue);
      sessions.move('com9', group, SessionDrop.tabs);
      expect(group.active, 'com9');
      expect(group.tabs, tabs);
      sessions.move('com9', SessionGroup(['other']), SessionDrop.right);
      expect(sessions.layout.groups.single, same(group));
      expect(group.tabs, tabs);
    });

    testWidgets('多标签组拖到自身中心和标签栏无预测框，拖到右边缘可拆分', (tester) async {
      await mountWorkspace(tester);
      final onlyGroup = sessions.layout.groups.single;
      final paneRect = groupBounds(tester, onlyGroup);
      final bodyRect = tester.getRect(
        find.byKey(const ValueKey('pane-body-com10')),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('session-tab-com9'))),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();

      // 自身标签栏：无预测框
      await gesture.moveTo(
        Offset(paneRect.left + paneRect.width * 0.75, paneRect.top + 16),
      );
      await tester.pumpAndSettle();
      expect(anyPreview(), findsNothing);

      // 自身中心：无预测框
      await gesture.moveTo(bodyRect.center);
      await tester.pumpAndSettle();
      expect(anyPreview(), findsNothing);

      // 自身右边缘：出现右半区预测框
      await gesture.moveTo(
        Offset(bodyRect.right - bodyRect.width * 0.1, bodyRect.center.dy),
      );
      await tester.pumpAndSettle();
      expect(previewFor(SessionDrop.right), findsOneWidget);

      await gesture.up();
      await tester.pumpAndSettle();

      final split = sessions.layout as SessionSplit;
      expect(split.horizontal, isTrue);
      expect(split.first.groups.single.tabs, ['com10']);
      expect(split.second.groups.single.tabs, ['com9']);
    });
  });
}
