import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/presentation/communication_session_workspace.dart';
import 'package:clovecom/features/communication/presentation/connection_editor.dart';
import 'package:clovecom/features/communication/presentation/session/session_send_bar.dart';
import 'package:clovecom/features/communication/presentation/session/session_toolbar.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom_core/shared/transport/connection_definition.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/communication_transports.dart' show RecordingTransport;

Widget _wrapFluent(Widget child) => FluentApp(
  home: Overlay(
    initialEntries: [
      OverlayEntry(
        builder: (context) => child,
      ),
    ],
  ),
);

void main() {
  group('RTT UI integration', () {
    testWidgets('ConnectionEditor supports RTT tab and submits TCP RTT config', (
      tester,
    ) async {
      final runtime = CommunicationRuntime();
      addTearDown(runtime.dispose);
      ConnectionDefinition? submitted;

      await tester.pumpWidget(
        _wrapFluent(
          SizedBox(
            width: 600,
            height: 580,
            child: ConnectionEditor(
              runtime: runtime,
              onSubmit: (def) => submitted = def,
              builder: (submit, fields) => Column(
                children: [
                  Expanded(child: fields),
                  FluentButton(
                    key: const ValueKey('test-submit'),
                    label: '提交',
                    onPressed: submit,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // 切换到 RTT 选项卡
      await tester.tap(find.text('RTT'));
      await tester.pumpAndSettle();

      // 默认若无本机 DLL 或为 JLink，先切到本地 RTT Server (TCP)（通过下拉框）
      await tester.tap(find.byKey(const ValueKey('connection-rtt-backend')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('本地 RTT Server').last);
      await tester.pumpAndSettle();

      // 提交表单
      await tester.tap(find.byKey(const ValueKey('test-submit')));
      await tester.pumpAndSettle();

      expect(submitted, isNotNull);
      expect(submitted!.isRtt, isTrue);
      expect(submitted!.rtt!.backend, RttBackendKind.tcpServer);
      expect(submitted!.rtt!.tcpPort, 19021);
    });

    testWidgets(
      'SessionToolbar shows compact RTT flyout without overflow at 360px width',
      (tester) async {
        final runtime = CommunicationRuntime();
        final sessions = CommunicationSessions(
          runtime: runtime,
          defaults: DisplayConfig.new,
        );
        addTearDown(() async {
          sessions.dispose();
          await runtime.dispose();
        });

        final rttDef = ConnectionDefinition.forRtt(
          id: 'rtt-ui-1',
          name: 'STM32 RTT',
          params: const RttInterfaceParams(
            backend: RttBackendKind.tcpServer,
            tcpHost: '127.0.0.1',
            tcpPort: 19021,
          ),
        );
        runtime.addConnection(rttDef);
        sessions.open(rttDef.id, sessions.layout.groups.first);
        final openSession = sessions[rttDef.id]!;
        final snapshot = runtime.connection(rttDef.id);

        // 在 CloveCOM 最小分屏宽度 360px 下渲染 SessionToolbar
        await tester.pumpWidget(
          _wrapFluent(
            Center(
              child: SizedBox(
                width: 360,
                height: 360,
                child: Column(
                  children: [
                    SessionToolbar(
                      session: openSession,
                      connection: snapshot,
                      onToggleConnection: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        final trigger = find.byKey(const ValueKey('session-rtt-flyout-rtt-ui-1'));
        expect(trigger, findsOneWidget);

        // 点击胶囊弹出 FluentFlyout 浮层，验证 T0..T15 与 Reset/Halt/重扫 CB
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('rtt-flyout-rtt-ui-1')), findsOneWidget);
        expect(find.text('T0'), findsOneWidget);
        expect(find.text('T15'), findsOneWidget);
        expect(find.text('Reset'), findsOneWidget);
        expect(find.text('重扫 CB'), findsOneWidget);
      },
    );

    testWidgets(
      'Workspace tab bar supports right-click context menu on tab and empty area',
      (tester) async {
        final runtime = CommunicationRuntime();
        final sessions = CommunicationSessions(
          runtime: runtime,
          defaults: DisplayConfig.new,
        );
        addTearDown(() async {
          sessions.dispose();
          await runtime.dispose();
        });

        final rttDef = ConnectionDefinition.forRtt(
          id: 'rtt-tab-menu-1',
          name: 'STM32 RTT',
          params: const RttInterfaceParams(
            backend: RttBackendKind.tcpServer,
            tcpHost: '127.0.0.1',
            tcpPort: 19021,
          ),
        );
        runtime.addConnection(rttDef);
        sessions.open(rttDef.id, sessions.layout.groups.first);

        await tester.pumpWidget(
          FluentApp(
            home: SizedBox(
              width: 900,
              height: 500,
              child: CommunicationSessionWorkspace(
                sessions: sessions,
                content: (_, _, _, _) => const SizedBox.expand(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. 右键点击会话标签：显示与会话列表一致的 5 项菜单
        final tab = find.byKey(const ValueKey('session-tab-stripe-rtt-tab-menu-1'));
        expect(tab, findsOneWidget);
        await tester.tapAt(
          tester.getCenter(tab),
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await tester.pumpAndSettle();

        expect(find.text('新建会话'), findsOneWidget);
        expect(find.text('打开会话'), findsOneWidget);
        expect(find.text('复制会话'), findsOneWidget);
        expect(find.text('删除会话'), findsOneWidget);
        expect(find.text('会话配置'), findsOneWidget);

        // 点击「复制会话」验证逻辑生效
        await tester.tap(find.text('复制会话'));
        await tester.pumpAndSettle();
        expect(runtime.snapshot.connections.length, 2);

        // 验证标签页高度与 27px 标签栏一致
        expect(tester.getSize(tab).height, 27.0);
      },
    );

    testWidgets(
      'SessionSendBar supports Alt+Enter for newline and Enter to send',
      (tester) async {
        final transport = RecordingTransport()..finish();
        final runtime = CommunicationRuntime(
          transportFactory: (_) async => transport,
        );
        final sessions = CommunicationSessions(
          runtime: runtime,
          defaults: DisplayConfig.new,
        );
        addTearDown(() async {
          sessions.dispose();
          await runtime.dispose();
        });

        final rttDef = ConnectionDefinition.forRtt(
          id: 'rtt-send-key-1',
          name: 'RTT Send Key',
          params: const RttInterfaceParams(
            backend: RttBackendKind.tcpServer,
            tcpHost: '127.0.0.1',
            tcpPort: 19021,
          ),
        );
        runtime.addConnection(rttDef);
        await tester.runAsync(() async {
          await sessions.ready;
          await sessions.connect(rttDef.id, sessions.layout.groups.first);
        });
        final openSession = sessions[rttDef.id]!;
        final snapshot = runtime.connection(rttDef.id);

        await tester.pumpWidget(
          FluentApp(
            home: SizedBox(
              width: 600,
              height: 160,
              child: SessionSendBar(
                session: openSession,
                connection: snapshot,
                saveDisplay: () {},
                compact: false,
                visible: true,
                onToggleCollapse: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final inputFinder = find.byKey(
          const ValueKey('session-send-input-rtt-send-key-1'),
        );
        await tester.tap(inputFinder);
        await tester.pump();
        await tester.enterText(inputFinder, 'line1');
        await tester.pump();

        // Alt + Enter：换行不发送
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pump();
        expect(openSession.draft, 'line1\n');
        expect(transport.written, isEmpty);

        // 纯 Enter：立即发送
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(transport.written, isNotEmpty);
      },
    );
  });
}
