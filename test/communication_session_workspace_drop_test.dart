import 'dart:io';

import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/application/session_layout.dart';
import 'package:clovecom/features/communication/presentation/communication_session_workspace.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/communication_transports.dart' show add, RecordingTransport;

void main() {
  group('resolveSessionDropZone', () {
    const size = Size(400, 200);

    test('识别四边 25% 拆分区域与中心 50%x50% 合并区域', () {
      expect(resolveSessionDropZone(const Offset(40, 100), size), SessionDrop.left);
      expect(
        resolveSessionDropZone(const Offset(360, 100), size),
        SessionDrop.right,
      );
      expect(resolveSessionDropZone(const Offset(200, 20), size), SessionDrop.top);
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
      expect(resolveSessionDropZone(const Offset(20, 20), size), SessionDrop.left);
      // x=0.10, y=0.05 -> top 更近
      expect(resolveSessionDropZone(const Offset(40, 10), size), SessionDrop.top);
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
      expect(resolveSessionDropZone(const Offset(10, 10), const Size(0, 100)), isNull);
      expect(resolveSessionDropZone(const Offset(10, 10), const Size(100, -1)), isNull);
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
      expect(resolveSessionDropPreviewRect(SessionDrop.left, Size.zero), Rect.zero);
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

    Future<void> mountWorkspace(WidgetTester tester) async {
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
      });

      await tester.pumpWidget(
        FluentApp(
          mountToastHost: false,
          home: CommunicationSessionWorkspace(
            sessions: sessions,
            content: (context, session, connection, layoutMenu) => ColoredBox(
              key: ValueKey('pane-body-${session.id}'),
              color: context.fluentTokens.bgPanel,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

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
        (
          SessionDrop.left,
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

    testWidgets('跨窗格分别在左/右/上/下/标签栏松手后布局与预测方向一致', (tester) async {
      await mountWorkspace(tester);

      for (final drop in SessionDrop.values) {
        // 每次先复位为左右双窗格：com9 | com10
        if (sessions.layout.groups.length == 1) {
          sessions.move(
            'com10',
            sessions.layout.groups.first,
            SessionDrop.right,
          );
          await tester.pumpAndSettle();
        }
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
          expect(
            split.first.groups.single.tabs,
            [before ? 'com9' : 'com10'],
          );
          expect(
            split.second.groups.single.tabs,
            [before ? 'com10' : 'com9'],
          );
        }
      }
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
