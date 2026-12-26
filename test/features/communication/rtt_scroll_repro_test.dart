import 'dart:convert';
import 'dart:io';

import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/presentation/communication_session_data_view.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/application/communication_transport.dart';
import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/communication_transports.dart' show RecordingTransport;

Future<void> _sendWheel(
  WidgetTester tester,
  Offset position,
  Offset scrollDelta,
) async {
  tester.binding.handlePointerEvent(
    PointerScrollEvent(
      position: position,
      scrollDelta: scrollDelta,
      kind: PointerDeviceKind.mouse,
    ),
  );
  await tester.pump();
}

Future<({
  CommunicationRuntime runtime,
  CommunicationSessions sessions,
  OpenCommunicationSession openSession,
  RecordingTransport transport,
})> _setupRttView(
  WidgetTester tester, {
  SessionFramingMode framing = SessionFramingMode.raw,
  bool follow = true,
}) async {
  tester.view.physicalSize = const Size(900, 500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final root = await tester.runAsync(
    () => Directory.systemTemp.createTemp('clovecom-rtt-scroll-'),
  );
  final transport = RecordingTransport()..finish();
  final runtime = CommunicationRuntime(
    transportFactory: (_) async => transport,
  );
  final def = ConnectionDefinition.forRtt(
    id: 'rtt-scroll-1',
    name: 'RTT Scroll',
    params: const RttInterfaceParams(
      backend: RttBackendKind.tcpServer,
      tcpHost: '127.0.0.1',
      tcpPort: 19021,
    ),
  );
  runtime.addConnection(def);
  final sessions = CommunicationSessions(
    runtime: runtime,
    defaults: () => DisplayConfig(autoScroll: follow),
    historyRoot: () async => root!,
  );
  addTearDown(() async {
    var cleaned = false;
    final cleanup = runtime.dispose().then((_) async {
      sessions.dispose();
      if (root != null && await root.exists()) {
        await root.delete(recursive: true);
      }
      cleaned = true;
    });
    for (var i = 0; i < 60 && !cleaned; i++) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await cleanup;
  });

  await tester.runAsync(() async {
    await sessions.ready;
    await sessions.connect(def.id, sessions.layout.groups.first);
  });
  final openSession = sessions.activeSession!;
  openSession.display.framing = framing;

  await tester.pumpWidget(
    FluentApp(
      home: SizedBox.expand(
        child: CommunicationSessionDataView(
          session: openSession,
          layoutMenu: const [],
          saveDisplay: () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  return (
    runtime: runtime,
    sessions: sessions,
    openSession: openSession,
    transport: transport,
  );
}

void main() {
  testWidgets(
    'Multi-line RTT packets stay anchored at tail without flicker or jump on 回到最新',
    (tester) async {
      final fx = await _setupRttView(tester);

      // 前 6 包短日志 + 后 12 包多行日志（总包数仅 18，总高 > 3500px）
      for (var p = 0; p < 18; p++) {
        final lineCount = p < 6 ? 1 : 12;
        final block = List.generate(
          lineCount,
          (line) => '[pkt=$p line=$line] RTT multi-line log output payload',
        ).join('\n');
        fx.transport.input.add(TransportInput(utf8.encode('$block\n')));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pumpAndSettle();

      final scrollable = find.byType(Scrollable).first;
      final center = tester.getCenter(scrollable);

      for (var i = 0; i < 8; i++) {
        await _sendWheel(tester, center, const Offset(0, -240));
      }
      await tester.pumpAndSettle();
      expect(find.text('回到最新'), findsOneWidget);

      await tester.tap(find.text('回到最新'));
      for (var f = 0; f < 10; f++) {
        await tester.pump(const Duration(milliseconds: 16));
        final p = tester.state<ScrollableState>(scrollable).position;
        expect(p.maxScrollExtent, lessThanOrEqualTo(0.5));
        expect(p.extentAfter, lessThanOrEqualTo(1.0));
        expect(find.text('回到最新'), findsNothing);
      }
    },
  );

  testWidgets(
    'Clicking 回到最新 during active fling inertia stops bounce immediately',
    (tester) async {
      final fx = await _setupRttView(tester);
      for (var i = 0; i < 200; i++) {
        fx.transport.input.add(
          TransportInput(utf8.encode('[$i] RTT log line payload $i\n')),
        );
      }
      await tester.pumpAndSettle();

      final scrollable = find.byType(Scrollable).first;
      // 快速向上甩动触发 BallisticScrollActivity 惯性，不等动画结束就点击「回到最新」
      await tester.fling(scrollable, const Offset(0, 400), 2500);
      await tester.pump(const Duration(milliseconds: 32));
      expect(find.text('回到最新'), findsOneWidget);

      await tester.tap(find.text('回到最新'));
      for (var f = 0; f < 15; f++) {
        await tester.pump(const Duration(milliseconds: 16));
        final p = tester.state<ScrollableState>(scrollable).position;
        expect(p.extentAfter, lessThanOrEqualTo(1.0));
        expect(find.text('回到最新'), findsNothing);
      }
    },
  );

  testWidgets('关闭自动跟随后拖到底保持浏览，点击回到最新才恢复跟底', (tester) async {
    final fx = await _setupRttView(tester, follow: false);
    for (var i = 0; i < 120; i++) {
      fx.transport.input.add(TransportInput(utf8.encode('[$i] log line\n')));
    }
    await tester.pumpAndSettle();

    final scrollable = find.byType(Scrollable).first;
    final bar = find.byKey(
      ValueKey('session-history-scrollbar-${fx.openSession.id}'),
    );
    final rect = tester.getRect(bar);
    final drag = await tester.startGesture(
      rect.center,
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(0, 30));
    await tester.pump();
    await drag.moveTo(rect.bottomCenter + const Offset(0, 10));
    await tester.pumpAndSettle();
    await drag.up();
    await tester.pumpAndSettle();
    expect(find.text('回到最新'), findsOneWidget, reason: '关闭自动跟随后拖到底仍应处于历史浏览');
    expect(fx.openSession.display.follow, isFalse);
    fx.transport.input.add(TransportInput(utf8.encode('still browsing\n')));
    await tester.pumpAndSettle();
    expect(find.text('回到最新'), findsOneWidget);

    await tester.tap(find.text('回到最新'));
    await tester.pumpAndSettle();

    // 继续涌入新日志，应保持紧贴底部不回弹
    for (var i = 120; i < 140; i++) {
      fx.transport.input.add(TransportInput(utf8.encode('[$i] live line\n')));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();

    final p = tester.state<ScrollableState>(scrollable).position;
    expect(find.text('回到最新'), findsNothing);
    expect(p.extentAfter, lessThanOrEqualTo(1.0));
  });
}
