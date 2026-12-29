import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom_core/features/communication/application/communication_transport.dart';
import 'package:clovecom/features/communication/presentation/session/session_context_menu.dart';
import 'package:clovecom/features/communication/presentation/session/session_pane_shell.dart';
import 'package:clovecom/features/communication/presentation/session/session_search_bar.dart';
import 'package:clovecom/features/communication/presentation/session/session_toolbar.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/communication_transports.dart' show add, RecordingTransport;

void main() {
  testWidgets('隐藏会话暂停速率统计，显示后恢复并保留总字节数', (tester) async {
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
    await sessions.ready;
    add(runtime, 's1');
    await sessions.connect('s1', sessions.layout.groups.first);
    final session = sessions['s1']!;
    final toolbar = SessionToolbar(
      session: session,
      connection: runtime.connection('s1'),
      onToggleConnection: null,
      onModeChanged: (_) {},
    );

    Future<void> showToolbar({required bool active}) => tester.pumpWidget(
      FluentApp(
        home: TickerMode(enabled: active, child: toolbar),
      ),
    );

    await showToolbar(active: true);
    await showToolbar(active: false);
    transport.input.add(TransportInput(Uint8List.fromList([0x41, 0x42])));
    await tester.pump(const Duration(seconds: 1));
    expect(session.receivedBytes, 2);
    expect(find.textContaining('RX 2 B'), findsNothing);

    await showToolbar(active: true);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('RX 2 B'), findsOneWidget);
    expect(find.textContaining('B/s'), findsNothing);

    transport.input.add(TransportInput(Uint8List.fromList([0x43])));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('RX 3 B (1 B/s)'), findsOneWidget);

    final before = session.latest.length;
    transport.input.add(TransportInput(Uint8List(5)));
    await tester.pump();
    expect(sessions.pendingInputBytes, greaterThan(0));
    session.resetStatistics();
    await tester.pump(const Duration(milliseconds: 50));
    expect(session.latest, hasLength(before + 1));
    expect(session.trafficStats.hasData, isFalse);
    expect(session.receivedBytes, 0);
    expect(session.receivedPackets, 0);
    expect(session.sentBytes, 0);
    expect(session.sentPackets, 0);
    expect(find.text('RX 0 B · TX 0 B'), findsOneWidget);
    transport.input.add(TransportInput(Uint8List(7)));
    await tester.pump(const Duration(milliseconds: 50));
    expect(session.receivedBytes, 7);
    expect(session.trafficStats.totalRxBytes, 7);
    expect(session.receivedPackets, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('SessionPaneShell 渲染精简工具栏并统一处理双模式快捷键与滚轮缩放', (tester) async {
    final transport = RecordingTransport()..finish();
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport,
    );
    add(runtime, 's1');
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    await sessions.ready;
    await sessions.connect('s1', sessions.layout.groups.first);
    final session = sessions['s1']!;
    addTearDown(() async {
      sessions.dispose();
      await runtime.dispose();
    });

    var saveCount = 0;
    var searchToggled = 0;
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      FluentApp(
        home: SessionPaneShell(
          session: session,
          connection: runtime.connection('s1'),
          saveDisplay: () => saveCount++,
          bodyBuilder: (context, commands, onZoom, _) {
            return ListenableBuilder(
              listenable: commands,
              builder: (context, _) {
                searchToggled = commands.searchTrigger;
                return Focus(
                  focusNode: focusNode,
                  autofocus: true,
                  child: SizedBox.expand(
                    child: Center(
                      child: Text(
                        'mode=${session.display.mode.name},size=${session.display.fontSize.round()}',
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
    await tester.pump();

    // 精简工具栏仅含连接按钮、模式切换、统计文本，不含暂停/回到最新/告警文本
    expect(find.byKey(const ValueKey('session-toolbar-s1')), findsOneWidget);
    expect(find.byKey(const ValueKey('session-link-s1')), findsOneWidget);
    expect(find.byKey(const ValueKey('session-statistics-s1')), findsOneWidget);
    expect(find.text('已暂停'), findsNothing);
    expect(find.text('回到最新'), findsNothing);

    // 接收字节并触发统计刷新（首包前沿立即刷新，连续突发包按 100ms 节流合并后准确更新）
    transport.input.add(TransportInput(Uint8List.fromList([0x41, 0x42, 0x43])));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.textContaining('RX 3 B'), findsOneWidget);

    for (var i = 0; i < 10; i++) {
      transport.input.add(TransportInput(Uint8List.fromList([0x44, 0x45])));
    }
    await tester.pump(const Duration(milliseconds: 160));
    expect(find.textContaining('RX 23 B'), findsOneWidget);

    // Ctrl+Shift+M 切换模式
    focusNode.requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(session.display.mode, SessionViewMode.terminal);
    expect(saveCount, 1);

    // Ctrl+Shift+F 触发查找通道
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(searchToggled, 1);

    // Ctrl+= 放大字号、Ctrl+0 重置字号
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.equal);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(session.display.fontSize, 14.0);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(session.display.fontSize, 13.0);

    // Ctrl+滚轮缩放
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    tester.binding.handlePointerEvent(
      PointerScrollEvent(
        position: tester.getCenter(find.byType(SessionPaneShell)),
        scrollDelta: const Offset(0, -120),
      ),
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(session.display.fontSize, 14.0);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
  });

  testWidgets('buildSessionContextMenu 统一分组且不含固件升级入口', (tester) async {
    final transport = RecordingTransport()..finish();
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport,
    );
    add(runtime, 's2');
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    await sessions.ready;
    await sessions.connect('s2', sessions.layout.groups.first);
    final session = sessions['s2']!;
    addTearDown(() async {
      sessions.dispose();
      await runtime.dispose();
    });

    var zoomDelta = 0.0;
    await tester.pumpWidget(
      FluentApp(
        home: FluentMenuButton<void>(
          entries: buildSessionContextMenu(
            session: session,
            clipboardAndSearchItems: [sessionMenuCommand('复制', () {})],
            modeSpecificItems: [sessionMenuCommand('模式项', () {})],
            includeDirectionMarks: true,
            onMutateGutter: (fn) => fn(),
            onZoomDelta: (d) => zoomDelta = d,
            terminalExportItems: [sessionMenuCommand('导出终端纯文本 (.txt)', () {})],
            onExportRawHistory: (_) {},
            clearItems: [sessionMenuCommand('清空会话历史', () {})],
            onRecoverHistory: () {},
            layoutMenu: [sessionMenuCommand('合并会话组', () {})],
          ),
          child: const ColoredBox(
            key: ValueKey('menu-trigger'),
            color: Color(0x00000000),
            child: SizedBox(width: 200, height: 200),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('menu-trigger')));
    await tester.pumpAndSettle();

    expect(find.text('复制'), findsOneWidget);
    expect(find.text('模式项'), findsOneWidget);
    expect(find.text('左边距栏'), findsOneWidget);
    expect(find.text('字号缩放'), findsOneWidget);
    expect(find.text('文件传输'), findsNothing);
    expect(find.text('导出'), findsOneWidget);
    expect(find.text('清空会话历史'), findsOneWidget);
    expect(find.text('会话组布局'), findsOneWidget);
    expect(find.text('固件升级'), findsNothing);

    await tester.tap(find.text('字号缩放'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放大字号'));
    await tester.pumpAndSettle();
    expect(zoomDelta, 1.0);
  });

  testWidgets('SessionSearchBar 响应输入、导航与关闭回调', (tester) async {
    final controller = TextEditingController();
    final focusNode = FocusNode();
    addTearDown(() {
      controller.dispose();
      focusNode.dispose();
    });
    var changed = '';
    var prev = 0;
    var next = 0;
    var closed = 0;

    await tester.pumpWidget(
      FluentApp(
        home: SessionSearchBar(
          controller: controller,
          focusNode: focusNode,
          hintText: '查找...',
          counterText: '1/3',
          onChanged: (v) => changed = v,
          onSubmitted: (_) => next++,
          onPrevious: () => prev++,
          onNext: () => next++,
          onClose: () => closed++,
        ),
      ),
    );

    await tester.enterText(find.byType(FluentTextBox), 'AT+OK');
    expect(changed, 'AT+OK');
    expect(find.text('1/3'), findsOneWidget);

    await tester.tap(
      find.byWidgetPredicate((w) => w is FluentTooltip && w.message == '上一处'),
    );
    await tester.tap(
      find.byWidgetPredicate((w) => w is FluentTooltip && w.message == '下一处'),
    );
    await tester.tap(
      find.byWidgetPredicate((w) => w is FluentTooltip && w.message == '关闭查找'),
    );
    expect(prev, 1);
    expect(next, 1);
    expect(closed, 1);
  });
}
