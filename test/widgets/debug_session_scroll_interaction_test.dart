import 'dart:convert';
import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom_core/features/communication/application/communication_transport.dart';
import 'package:clovecom_core/features/communication/domain/serial_port_model.dart'
    show DisplayConfig;
import 'package:clovecom/features/communication/presentation/communication_session_data_view.dart';
import 'package:clovecom/features/communication/presentation/session/session_hex_ascii_row.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:clovecom/shared/workbench/workspace_surface.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/communication_transports.dart' show add, RecordingTransport;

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

/// 等待磁盘读写的真实完成信号，不额外推进布局帧。
Future<void> _waitForData(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 200 && !ready(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.idle();
  }
  expect(ready(), isTrue);
}

int _countVisibleDataRowsInViewport(WidgetTester tester, Rect viewport) {
  var visible = 0;
  final rowFinder = find.byWidgetPredicate(
    (widget) => widget.key is ValueKey<(int, int)>,
  );
  for (final element in rowFinder.evaluate()) {
    final ro = element.renderObject;
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) continue;
    final rect = ro.localToGlobal(Offset.zero) & ro.size;
    if (rect.overlaps(viewport) && rect.height > 0 && rect.width > 0) {
      visible++;
    }
  }
  return visible;
}

Future<({
  CommunicationRuntime runtime,
  CommunicationSessions sessions,
  OpenCommunicationSession openSession,
})> _createSession(
  WidgetTester tester, {
  required String id,
  required RecordingTransport transport,
  Directory? historyRoot,
}) async {
  final root =
      historyRoot ??
      await tester.runAsync(
        () => Directory.systemTemp.createTemp('clovecom-debug-scroll-'),
      );
  final runtime = CommunicationRuntime(
    transportFactory: (_) async => transport,
  );
  add(runtime, id);
  final sessions = CommunicationSessions(
    runtime: runtime,
    defaults: DisplayConfig.new,
    historyRoot: () async => root!,
  );
  addTearDown(() async {
    var cleaned = false;
    final cleanup = runtime.dispose().then((_) async {
      sessions.dispose();
      if (historyRoot == null && root != null && await root.exists()) {
        await root.delete(recursive: true);
      }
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
    await sessions.connect(id, sessions.layout.groups.first);
  });
  return (
    runtime: runtime,
    sessions: sessions,
    openSession: sessions.activeSession!,
  );
}

void main() {
  for(final count in [140,900]) {
    for(final follow in [true,false]) {
      testWidgets('无障碍操作到达滚动条末端后按开关恢复跟底（$count 条，自动跟随 $follow）',(tester) async {
        final transport=RecordingTransport()..finish();
        final fixture = await _createSession(tester,id:'accessible',transport:transport);
        final session=fixture.openSession;
        void receive(int n)=>transport.input.add(TransportInput(utf8.encode('LINE_$n\n')));
        for(var i=1;i<=count;i++){receive(i);}
        await tester.pump(const Duration(milliseconds:100));
        await _waitForData(tester,()=>session.history.publishedSequence==count);
        await tester.pumpWidget(FluentApp(home:CommunicationSessionDataView(
          session:session,layoutMenu:const [],saveDisplay:(){},
        )));
        await tester.pumpAndSettle();
        final list=find.byKey(const PageStorageKey('data-accessible'));
        await _sendWheel(tester,tester.getCenter(list),const Offset(0,-94));
        await tester.pumpAndSettle();
        final ctrl=session.debugController!;
        expect(ctrl.following,isFalse);
        session.display.follow=follow;
        final node=tester.getSemantics(find.bySemanticsLabel('会话历史滚动条'));
        expect(node.getSemanticsData().increasedValue, '100%');
        node.owner!.performAction(node.id, SemanticsAction.increase);
        await tester.pumpAndSettle();
        expect(ctrl.following,follow);
        receive(count+1);
        await tester.pump(const Duration(milliseconds:100));
        await tester.pumpAndSettle();
        final latest=find.byKey(ValueKey((count+1,0)));
        if(!follow){
          expect(ctrl.following,isFalse);
          await tester.tap(find.text('回到最新'));
          await tester.pumpAndSettle();
        }
        expect(ctrl.following,isTrue);
        expect(tester.getBottomLeft(latest).dy, closeTo(tester.getRect(list).bottom,1));
      },variant:TargetPlatformVariant.only(TargetPlatform.windows));
    }
  }

  testWidgets('拖至末端取消手势时恢复原阅读位置，后续新数据不触发跟底',(tester) async {
    final transport=RecordingTransport()..finish();
    final fixture=await _createSession(tester,id:'cancel-drag',transport:transport);
    for(var n=1;n<=180;n++){
      transport.input.add(TransportInput(utf8.encode('DATA $n\n')));
    }
    await tester.pump(const Duration(milliseconds:100));
    await _waitForData(tester,()=>fixture.openSession.history.publishedSequence==180);
    final session=fixture.openSession;
    await tester.pumpWidget(FluentApp(home:CommunicationSessionDataView(
      session:session,layoutMenu:const [],saveDisplay:(){},
    )));
    await tester.pumpAndSettle();
    final list=find.byKey(const PageStorageKey('data-cancel-drag'));
    await _sendWheel(tester,tester.getCenter(list),const Offset(0,-700));
    await tester.pumpAndSettle();
    final anchor=session.historyAnchor!;
    final row=find.byKey(ValueKey((anchor.sequence,anchor.byteOffset)));
    final y=tester.getTopLeft(row).dy;
    final thumb=find.byKey(const ValueKey('session-history-thumb-cancel-drag'));
    final track=find.byKey(const ValueKey('session-history-scrollbar-cancel-drag'));
    final gesture=await tester.startGesture(tester.getCenter(thumb),kind:PointerDeviceKind.mouse);
    await gesture.moveTo(tester.getBottomRight(track)+const Offset(-4,45));
    await tester.pumpAndSettle();
    expect(session.debugController!.draggingHistory,isTrue);
    await gesture.cancel();
    await tester.pumpAndSettle();
    transport.input.add(TransportInput(utf8.encode('DATA 181\n')));
    await tester.pumpAndSettle();
    expect(session.debugController!.draggingHistory,isFalse);
    expect(session.debugController!.following,isFalse);
    expect(tester.getTopLeft(row).dy, closeTo(y,1));
  }, variant:TargetPlatformVariant.only(TargetPlatform.windows));
  for (final count in [160, 1000]) {
    testWidgets('单次滚轮在首帧同步更新正文和滑块，避免空转一帧（$count 条）', (tester) async {
      final transport = RecordingTransport()..finish();
      final fixture = await _createSession(
        tester,
        id: 'tick',
        transport: transport,
      );
      final session = fixture.openSession;
      for (var i = 0; i < count; i++) {
        transport.input.add(TransportInput(utf8.encode('sample-$i')));
      }
      await tester.pump(const Duration(milliseconds: 100));
      await _waitForData(
        tester,
        () => session.history.publishedSequence == count,
      );
      final metrics = <ScrollMetrics>[];
      await tester.pumpWidget(
        FluentApp(
          home: NotificationListener<ScrollMetricsNotification>(
            onNotification: (event) {
              if (event.depth == 0) metrics.add(event.metrics);
              return false;
            },
            child: CommunicationSessionDataView(
              session: session,
              saveDisplay: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final list = find.byKey(const PageStorageKey('data-tick'));
      final center = tester.getCenter(list);
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;
      void checkMetrics() {
        expect(metrics.last.pixels, position.pixels);
        final nodes = find.semantics.byPredicate(
          (n) => n.scrollPosition != null,
        );
        expect(
          nodes.evaluate().map(
            (n) => (n.scrollPosition, n.scrollExtentMin, n.scrollExtentMax),
          ),
          contains((
            position.pixels,
            position.minScrollExtent,
            position.maxScrollExtent,
          )),
        );
      }

      final thumb = find.byKey(const ValueKey('session-history-thumb-tick'));
      final track = find.byKey(
        const ValueKey('session-history-scrollbar-tick'),
      );
      // 滑块长度会随可见行高平滑调整，比较滑块在可移动范围内的位置。
      double progress() {
        final bounds = tester.getRect(track);
        final handle = tester.getRect(thumb);
        return (handle.top - bounds.top) / (bounds.height - handle.height);
      }

      await _sendWheel(tester, center, const Offset(0, -224));
      await tester.pumpAndSettle();
      final initial = progress();
      final first = session.historyAnchor!.sequence;
      await _sendWheel(tester, center, const Offset(0, -56));
      expect(session.historyAnchor!.sequence, lessThan(first));
      final moved = progress();
      expect(moved, lessThan(initial));
      checkMetrics();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pumpAndSettle();
      expect(progress(), closeTo(moved, 1e-6));
      await _sendWheel(tester, center, const Offset(0, 56));
      expect(session.historyAnchor!.sequence, first);
      expect(progress(), closeTo(initial, 1e-6));
      checkMetrics();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.binding.setSurfaceSize(const Size(950, 460));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpAndSettle();
      expect(metrics.last.viewportDimension, position.viewportDimension);
      checkMetrics();
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  }

  testWidgets('切换工作区底色时保留会话历史视口和滚动位置', (tester) async {
    final transport = RecordingTransport()..finish();
    final fixture = await _createSession(
      tester,
      id: 'surface',
      transport: transport,
    );
    final session = fixture.openSession;
    for (var i = 0; i < 120; i++) {
      transport.input.add(TransportInput(utf8.encode('record $i\r\n')));
    }
    final theme = FluentThemeData.fallbackLight;
    final color = ValueNotifier(theme.tokens.bgPanel);
    addTearDown(color.dispose);
    await tester.pumpWidget(
      FluentApp(
        theme: theme,
        home: ValueListenableBuilder(
          valueListenable: color,
          child: CommunicationSessionDataView(
            session: session,
            saveDisplay: () {},
          ),
          builder: (_, value, child) =>
              WorkspaceSurface(color: value, child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final list = find.byKey(const PageStorageKey('data-surface'));
    final fill = find.byKey(const ValueKey('session-terminal-bg-surface'));
    expect(tester.widget<ColoredBox>(fill).color.a, 0);
    await _sendWheel(tester, tester.getCenter(list), const Offset(0, -240));
    await tester.pumpAndSettle();
    final anchor = session.historyAnchor;
    expect(anchor, isNotNull);
    final element = tester.element(list);
    color.value = FluentThemeData.fallbackDark.tokens.bgPanel;
    await tester.pumpAndSettle();
    expect(
      tester.widget<ColoredBox>(fill).color,
      theme.terminalScheme.background,
    );
    expect(tester.element(list), same(element));
    expect(session.historyAnchor, anchor);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('RTT 触底后继续接收，末行贴底且恢复跟随', (tester) async {
    final transport = RecordingTransport()..finish();
    final fixture = await _createSession(
      tester,
      id: 'rtt-tail',
      transport: transport,
    );
    final session = fixture.openSession;
    await tester.binding.setSurfaceSize(const Size(900, 494));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var seq = 0;
    void receive(int count) {
      for (var i = 0; i < count; i++) {
        seq++;
        transport.input.add(
          TransportInput(
            utf8.encode(
              '[RTT-TX] seq=$seq tick=${seq * 1000} ms rx_bytes=0 rx_lines=0\r\n',
            ),
          ),
        );
      }
    }

    receive(569);
    await tester.pump(const Duration(milliseconds: 100));
    await _waitForData(tester, () => session.history.publishedSequence == 569);
    await tester.pumpWidget(
      FluentApp(
        home: CommunicationSessionDataView(
          session: session,
          layoutMenu: const [],
          saveDisplay: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final list = find.byKey(const PageStorageKey('data-rtt-tail'));
    final bounds = tester.getRect(list);
    final last = find.byKey(const ValueKey((570, 0)));
    await _sendWheel(tester, bounds.center, const Offset(0, -76));
    await tester.pumpAndSettle();
    receive(1);
    await tester.pump(const Duration(milliseconds: 100));
    await _waitForData(tester, () => session.history.publishedSequence == 570);
    // 最近的记录已落盘，也仍在内存中。向下补齐不应再等磁盘读页。
    await _sendWheel(tester, bounds.center, const Offset(0, 38));
    await tester.pumpAndSettle();
    expect(session.debugController!.windowRecords.last.sequence, 570);
    await tester.binding.setSurfaceSize(const Size(1300, 800));
    await tester.pumpAndSettle();
    void expectAtBottom(Finder row) {
      expect(
        tester.getBottomLeft(row).dy,
        closeTo(tester.getRect(list).bottom, 1),
      );
    }

    // 重排应消除空白，但只有主动向下滚动才恢复跟底。
    expectAtBottom(last);
    expect(find.text('回到最新'), findsOneWidget);
    await _sendWheel(tester, bounds.center, const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(find.text('回到最新'), findsNothing);
    receive(1);
    await tester.pumpAndSettle();
    expectAtBottom(find.byKey(const ValueKey((571, 0))));
    expect(find.text('回到最新'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('调试视窗从末行下方空白向上拖动能选到末行', (tester) async {
    final transport = RecordingTransport()..finish();
    final fixture = await _createSession(
      tester,
      id: 'below',
      transport: transport,
    );
    for (final line in ['first', 'middle', 'last']) {
      transport.input.add(TransportInput(utf8.encode(line)));
    }
    await tester.pumpWidget(
      FluentApp(
        home: CommunicationSessionDataView(
          session: fixture.openSession,
          layoutMenu: const [],
          saveDisplay: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final list = find.byKey(const PageStorageKey('data-below'));
    final selection = tester
        .element(find.descendant(of: list, matching: find.byType(Viewport)))
        .findAncestorWidgetOfExactType<SelectionContainer>()!
        .delegate!;
    final start = tester.getCenter(list);
    expect(start.dy, greaterThan(tester.getBottomLeft(find.text('last')).dy));
    final drag = await tester.startGesture(
      start,
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(0, -48));
    await tester.pump();
    await drag.moveTo(
      tester.getRect(find.text('middle')).centerLeft + const Offset(1, 0),
    );
    await drag.up();
    await tester.pumpAndSettle();
    expect(selection.getSelectedContent()?.plainText, 'middlelast');
    expect(find.text('回到最新'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('调试视窗从行尾空白或行号栏起拖可选中文字但不滚动，滚轮仍可浏览历史', (tester) async {
    final transport = RecordingTransport()..finish();
    final fixture = await _createSession(
      tester,
      id: 'blank',
      transport: transport,
    );
    final session = fixture.openSession;
    session.display.lineNumbers = true;
    for (var i = 0; i < 100; i++) {
      transport.input.add(TransportInput(utf8.encode('log-$i')));
    }
    await tester.pumpWidget(
      FluentApp(
        home: CommunicationSessionDataView(
          session: session,
          layoutMenu: const [],
          saveDisplay: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final list = find.byKey(const PageStorageKey('data-blank'));
    final bounds = tester.getRect(list);
    final position = tester.widget<CustomScrollView>(list).controller!.position;
    final blank = bounds.centerRight - const Offset(36, 0);
    final gutter = bounds.centerLeft + const Offset(4, 0);
    final selection = tester
        .element(find.descendant(of: list, matching: find.byType(Viewport)))
        .findAncestorWidgetOfExactType<SelectionContainer>()!
        .delegate!;
    final upper = tester.getRect(find.text('log-91'));
    final lower = tester.getRect(find.text('log-93'));
    for (final fromRight in [true, false]) {
      final before = position.pixels;
      final start = fromRight
          ? Offset(blank.dx, lower.center.dy)
          : Offset(gutter.dx, upper.center.dy);
      final end = fromRight
          ? upper.centerLeft + const Offset(2, 0)
          : lower.centerLeft + const Offset(30, 0);
      final drag = await tester.startGesture(
        start,
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(Offset.lerp(start, end, 0.5)!);
      await tester.pump();
      await drag.moveTo(end);
      await drag.up();
      await tester.pumpAndSettle();
      final selected = selection.getSelectedContent()?.plainText;
      expect(selected, contains('log-92'));
      expect(selected, contains(fromRight ? 'log-93' : 'log-91'));
      expect(selected, isNot(contains('log-94')));
      expect(position.pixels, closeTo(before, 0.01));
    }

    Future<void> dragBlank(Offset start) async {
      final before = position.pixels;
      final drag = await tester.startGesture(
        start,
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(0, 55));
      await drag.moveBy(const Offset(0, 95));
      await tester.pump();
      expect(position.pixels, closeTo(before, 0.01));
      await drag.moveTo(Offset(start.dx, bounds.top - 80));
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump(const Duration(milliseconds: 40));
      }
      await drag.up();
      await tester.pumpAndSettle();
      expect(position.pixels, closeTo(before, 0.01));
    }

    await dragBlank(blank);
    expect(find.text('回到最新'), findsNothing);
    await _sendWheel(tester, blank, const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(position.extentAfter, greaterThan(0));
    await dragBlank(blank);
    await dragBlank(gutter);
    expect(find.text('回到最新'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('HEX 与 ASCII 跨续行正反拖选，末行不足整行时复制准确', (tester) async {
    final transport = RecordingTransport()..finish();
    final fixture = await _createSession(
      tester,
      id: 'hex',
      transport: transport,
    );
    fixture.openSession.display.hexAscii = true;
    final bytes = List.generate(35, (i) => 65 + i);
    transport.input.add(TransportInput(bytes));
    await tester.pumpWidget(
      FluentApp(
        home: CommunicationSessionDataView(
          session: fixture.openSession,
          layoutMenu: const [],
          saveDisplay: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final rows = find.byType(SessionHexAsciiRow);
    final first = tester.widget<SessionHexAsciiRow>(rows.first);
    final last = tester.widget<SessionHexAsciiRow>(rows.last);
    final lastIndex = rows.evaluate().length - 1;
    expect(last.row.start, greaterThan(0));
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = call.arguments['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    for (final ascii in [false, true]) {
      Offset point(Finder row, int column) {
        final cells = find.descendant(
          of: row,
          matching: find.byType(GestureDetector),
        );
        final box = tester.getRect(cells.at(ascii ? 1 : 0));
        return box.centerLeft +
            Offset(
              first.charWidth * (ascii ? column + 1.5 : column * 3 + 1),
              0,
            );
      }

      final start = point(rows.first, 1);
      final end = point(rows.at(lastIndex), 0);
      final drag = await tester.startGesture(
        ascii ? end : start,
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveTo(Offset.lerp(start, end, .5)!);
      await tester.pump();
      await drag.moveTo(ascii ? start : end);
      await tester.pump();
      if (!ascii) {
        // 拖选期间收到下一条报文，经过它时不能修改原报文的范围。
        transport.input.add(TransportInput([0x41, 0x42]));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 80));
        await tester.pumpAndSettle();
        expect(rows, findsNWidgets(lastIndex + 2));
        await drag.moveTo(point(rows.last, 1));
      }
      await drag.up();
      await tester.pump();
      final selected = first.selectionListenable.value!;
      expect(selected.anchorByte, ascii ? last.row.start : 1);
      expect(selected.focusByte, ascii ? 1 : last.row.start);
      for (final row in [rows.first, rows.at(lastIndex)]) {
        final texts = tester.widgetList<Text>(
          find.descendant(of: row, matching: find.byType(Text)),
        );
        final highlighted = texts.where((text) {
          final span = text.textSpan;
          return span is TextSpan &&
              span.children!.any(
                (part) => part.style?.backgroundColor == first.selectionColor,
              );
        });
        expect(highlighted, hasLength(2));
      }
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      final expected = bytes.sublist(1, last.row.start + 1);
      expect(
        copied,
        ascii
            ? String.fromCharCodes(expected)
            : expected.map((b) => b.toRadixString(16).toUpperCase()).join(' '),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(first.selectionListenable.value, isNull);
    }
    await tester.pumpAndSettle();
  });

  testWidgets('场景A：非跟底态切换分帧合并行数后不应出现整屏空白且可继续滚轮滚动', (tester) async {
    tester.view.physicalSize = const Size(900, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = RecordingTransport()..finish();
    final fixture = await _createSession(
      tester,
      id: 's1',
      transport: transport,
    );
    final openSession = fixture.openSession;

    // 注入 120 条短 RX 包（无换行符，开启按换行断行后会合并为 1 行）
    for (var i = 0; i < 120; i++) {
      transport.input.add(TransportInput(utf8.encode('pkt$i ')));
    }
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

    final viewFinder = find.byType(CommunicationSessionDataView);
    final viewportRect = tester.getRect(viewFinder);
    final center = viewportRect.center;

    // 向上滚动脱离跟底，先切换自动换行触发 _recenter 设置 _center，再切到按换行断行（120 条合并为 1 条）
    await _sendWheel(tester, center, const Offset(0, -180));
    await tester.pumpAndSettle();
    await tester.tapAt(
      center,
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('视图选项'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自动换行'));
    await tester.pumpAndSettle();

    await tester.tapAt(
      center,
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('分包方式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(SessionFramingMode.newline.label));
    await tester.pumpAndSettle();

    final visibleAfterFraming = _countVisibleDataRowsInViewport(
      tester,
      viewportRect,
    );
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: viewFinder, matching: find.byType(Scrollable)).first,
    );
    expect(
      visibleAfterFraming,
      greaterThan(0),
      reason:
          '切换分帧合并行数后视口变成空白 (pixels=${scrollable.position.pixels}, '
          'min=${scrollable.position.minScrollExtent}, '
          'max=${scrollable.position.maxScrollExtent})',
    );
    // 进一步断言：合并后的唯一一行必须真实落在视口可见区域内（不能挂在 y < 0 的视口上方）
    final rowFinder = find.byWidgetPredicate(
      (widget) => widget.key is ValueKey<(int, int)>,
    );
    expect(rowFinder, findsWidgets);
    final rowRect = tester.getRect(rowFinder.first);
    expect(
      rowRect.bottom,
      greaterThan(viewportRect.top + 1),
      reason: '合并后的行被挤到视口上方不可见区 (rowRect=$rowRect, viewport=$viewportRect)',
    );
  });

  testWidgets('场景B：不换行模式下带横向分量的斜向滚轮不应被行内横向滚动条吞掉导致无法上下滚动', (tester) async {
    tester.view.physicalSize = const Size(900, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = RecordingTransport()..finish();
    final fixture = await _createSession(
      tester,
      id: 's2',
      transport: transport,
    );
    final openSession = fixture.openSession;
    openSession.display.wrap = false;

    for (var i = 0; i < 80; i++) {
      transport.input.add(
        TransportInput(utf8.encode('line-$i ${'X' * 160}')),
      );
    }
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

    final viewFinder = find.byType(CommunicationSessionDataView);
    final viewportRect = tester.getRect(viewFinder);
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: viewFinder, matching: find.byType(Scrollable)).first,
    );
    final before = scrollable.position.pixels;

    await _sendWheel(
      tester,
      Offset(viewportRect.center.dx, viewportRect.center.dy),
      const Offset(2, -120),
    );
    await tester.pumpAndSettle();

    expect(
      scrollable.position.pixels,
      lessThan(before),
      reason: '不换行模式下带微小横向分量的滚轮事件被横向滚动吞掉，垂直方向未滚动',
    );
  });

  testWidgets('跨页裁剪完成于两帧之间时，合并的滚轮位移仍完整保留', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final transport = RecordingTransport()..finish();
    final fixture = await _createSession(
      tester,
      id: 'trim',
      transport: transport,
    );
    final session = fixture.openSession;
    for (var i = 0; i < 1000; i++) {
      transport.input.add(TransportInput(utf8.encode('sample-$i')));
    }
    await tester.pump(const Duration(milliseconds: 100));
    await _waitForData(tester, () => session.history.publishedSequence >= 1000);
    await tester.pumpWidget(
      FluentApp(
        home: CommunicationSessionDataView(
          session: session,
          saveDisplay: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final list = find.byKey(const PageStorageKey('data-trim'));
    final center = tester.getCenter(list);
    final position = tester
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        )
        .position;
    final debug = session.debugController!;
    void wheel(double dy) {
      tester.binding.handlePointerEvent(
        PointerScrollEvent(position: center, scrollDelta: Offset(0, dy)),
      );
    }

    Future<void> waitForPage(int first) =>
        _waitForData(tester, () => debug.windowRecords.first.sequence < first);

    // 初始窗口 400 条，先向前预读两页。第三次预读将越过 800 条的上限。
    final threshold = position.viewportDimension * 3;
    for (var page = 0; page < 2; page++) {
      final first = debug.windowRecords.first.sequence;
      wheel(threshold - 80 - position.extentBefore);
      await tester.pump();
      await waitForPage(first);
      await tester.pumpAndSettle();
    }
    wheel(threshold + 32 - position.extentBefore);
    await tester.pumpAndSettle();
    final first = debug.windowRecords.first.sequence;
    final anchor = session.historyAnchor!;
    final row = find.byKey(ValueKey((anchor.sequence, anchor.byteOffset)));
    final top = tester.getTopLeft(row).dy;
    wheel(-56);
    wheel(-40);
    await waitForPage(first);
    wheel(-24);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(row).dy, closeTo(top + 120, 0.1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('场景C：跨页历史向上滚轮翻页并裁剪窗口尾部后不应出现空白且可继续上下滚动', (tester) async {
    tester.view.physicalSize = const Size(900, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = RecordingTransport()..finish();
    final fixture = await _createSession(
      tester,
      id: 's3',
      transport: transport,
    );
    final openSession = fixture.openSession;

    // 写入 1000 条记录（超过单窗口 800 条上限，触发磁盘分页和尾部裁剪）
    for (var i = 0; i < 1000; i++) {
      transport.input.add(
        TransportInput(utf8.encode('record-${i.toString().padLeft(4, '0')}')),
      );
    }
    await tester.runAsync(() => openSession.history.flush());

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

    final viewFinder = find.byType(CommunicationSessionDataView);
    final viewportRect = tester.getRect(viewFinder);
    final center = viewportRect.center;

    // 同一帧冲过当前窗口再折返，不应在读页完成后被旧的滚轮余量拉回顶部。
    for (final dy in [-50000.0, 160.0]) {
      tester.binding.handlePointerEvent(
        PointerScrollEvent(position: center, scrollDelta: Offset(0, dy)),
      );
    }
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    expect(position.extentBefore, greaterThan(100));
    expect(
      _countVisibleDataRowsInViewport(tester, viewportRect),
      greaterThan(0),
    );
    await _sendWheel(tester, center, const Offset(0, 50000));
    await tester.pumpAndSettle();

    // 连续大步向上滚动穿越窗口边界，触发 _loadPage(older: true) 和尾部裁剪
    for (var step = 0; step < 30; step++) {
      await _sendWheel(tester, center, const Offset(0, -600));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(
      _countVisibleDataRowsInViewport(tester, viewportRect),
      greaterThan(0),
      reason: '连续向上翻页后视口出现空白',
    );

    // 滚动条跳转到接近末尾但未到 100% 的位置（使 target 落在倒数第 3~5 条，验证不应底部大片空白）
    // 1000 条记录，点击 98%（减去 thumb/2 偏移后 fraction 约为 0.996 左右但 < 1.0，或点在 0.94..0.96）
    final scrollbar = find.byKey(const ValueKey('session-history-scrollbar-s3'));
    final sbRect = tester.getRect(scrollbar);
    // thumb = 28px, travel = 400 - 28 = 372px；onTapUp 时 _dragOffset = 14px
    // 要让 fraction = 0.995（即 target = 995，后面仅剩 5 条 < 视口可显示的 18 条）:
    // y = 14 + 372 * 0.995 = 384.14
    await tester.tapAt(Offset(sbRect.center.dx, sbRect.top + 384.0));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();

    expect(
      _countVisibleDataRowsInViewport(tester, viewportRect),
      greaterThanOrEqualTo(10),
      reason: '滚动条跳转到接近底部位置后视口出现大片空白（只有极少行可见）',
    );
  });

  testWidgets('场景D：HEX+ASCII 模式下滚动到最后一条长包续行后切回文本模式不应整屏空白', (tester) async {
    tester.view.physicalSize = const Size(900, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = RecordingTransport()..finish();
    final fixture = await _createSession(
      tester,
      id: 's4',
      transport: transport,
    );
    final openSession = fixture.openSession;
    openSession.display.hexAscii = true;

    // 注入 30 条 256 字节报文（每条在 HEX+ASCII 下拆成 16 行，共 480 行）
    for (var i = 0; i < 30; i++) {
      transport.input.add(
        TransportInput(List<int>.filled(256, 0x41 + (i % 26))),
      );
    }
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

    final viewFinder = find.byType(CommunicationSessionDataView);
    final viewportRect = tester.getRect(viewFinder);
    final center = viewportRect.center;

    // 稍微向上滚一点，让视口顶部落在最后一条长包的续行（byteOffset > 0）上
    await _sendWheel(tester, center, const Offset(0, -100));
    await tester.pumpAndSettle();

    // 切换一次自动换行触发 _recenter，把 _center 锚定在 (30, byteOffset > 0)
    await tester.tapAt(
      center,
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('视图选项'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自动换行'));
    await tester.pumpAndSettle();

    // 再通过右键菜单从 HEX+ASCII 切回文本格式（最后一条变为单行 (30, 0)）
    await tester.tapAt(
      center,
      buttons: kSecondaryMouseButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('显示格式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('文本'));
    await tester.pumpAndSettle();

    expect(
      _countVisibleDataRowsInViewport(tester, viewportRect),
      greaterThan(0),
      reason: '从 HEX+ASCII 长包续行切回文本模式后视口变成整屏空白',
    );
  });

  testWidgets('场景E：点击滚动条轨道带微小抖动时应立即跳转，且拖拽到底部松手前不应中途重置回跟底', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = RecordingTransport()..finish();
    final fixture = await _createSession(
      tester,
      id: 's5',
      transport: transport,
    );
    final openSession = fixture.openSession;

    for (var i = 0; i < 120; i++) {
      transport.input.add(TransportInput(utf8.encode('row-$i')));
    }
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

    final viewFinder = find.byType(CommunicationSessionDataView);
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: viewFinder, matching: find.byType(Scrollable)).first,
    );
    final scrollbar = find.byKey(const ValueKey('session-history-scrollbar-s5'));
    final sbRect = tester.getRect(scrollbar);

    // 1. 在轨道顶部（滑块外部）按下并带 2px 抖动抬起（模拟 Win10 鼠标点击抖动）：必须跳转到顶部附近。
    final beforeClick = scrollable.position.pixels;
    final gesture = await tester.startGesture(
      Offset(sbRect.center.dx, sbRect.top + 12),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await gesture.moveBy(const Offset(0, 2));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(
      scrollable.position.pixels,
      lessThan(beforeClick - 100),
      reason: '点击滚动条轨道带微小抖动时被 dragStart 吞掉，未发生跳转',
    );

    // 2. 连续拖拽滑块到底部（不松手）：拖拽中途不应提前触发 _returnToLatest 切回跟底态。
    final drag = await tester.startGesture(
      Offset(sbRect.center.dx, sbRect.top + 20),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await drag.moveTo(Offset(sbRect.center.dx, sbRect.bottom - 2));
    await tester.pumpAndSettle();
    expect(
      find.text('回到最新'),
      findsOneWidget,
      reason: '拖拽滚动条到底部但尚未松手时不应提前切回实时跟底并重置视口',
    );
    // 不松手，再往上拖回中部
    await drag.moveTo(Offset(sbRect.center.dx, sbRect.top + sbRect.height * 0.4));
    await tester.pumpAndSettle();
    final midPixels = scrollable.position.pixels;
    await drag.up();
    await tester.pumpAndSettle();

    expect(
      midPixels,
      lessThan(scrollable.position.maxScrollExtent - 50),
      reason: '拖拽滚动条到底部未松手时即被跟底重置，往回拖失效',
    );
    expect(
      _countVisibleDataRowsInViewport(tester, tester.getRect(viewFinder)),
      greaterThan(0),
    );
  });

  testWidgets('场景F：不换行模式下 Shift+滚轮横向滚动不应误触发纵向退出跟底', (tester) async {
    tester.view.physicalSize = const Size(900, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final transport = RecordingTransport()..finish();
    final fixture = await _createSession(
      tester,
      id: 's6',
      transport: transport,
    );
    final openSession = fixture.openSession;
    openSession.display.wrap = false;

    for (var i = 0; i < 80; i++) {
      transport.input.add(
        TransportInput(utf8.encode('line-$i ${'X' * 200}')),
      );
    }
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

    final viewFinder = find.byType(CommunicationSessionDataView);
    final viewportRect = tester.getRect(viewFinder);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    try {
      await _sendWheel(
        tester,
        viewportRect.center,
        const Offset(0, -120),
      );
      await tester.pumpAndSettle();
    } finally {
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    }

    expect(
      find.text('回到最新'),
      findsNothing,
      reason: '按住 Shift+滚轮做横向滚动时，_scrollAtEdge 误判为纵向触边并退出了跟底态',
    );
  });

  testWidgets(
    '场景G (Windows)：不换行模式多条长行独立横向滚动、无共享控制器报错，Shift+滚轮驱动行内横向滚动',
    (tester) async {
      tester.view.physicalSize = const Size(900, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final transport = RecordingTransport()..finish();
      final fixture = await _createSession(
        tester,
        id: 's7',
        transport: transport,
      );
      final openSession = fixture.openSession;
      openSession.display.wrap = false;

      for (var i = 0; i < 60; i++) {
        transport.input.add(
          TransportInput(utf8.encode('win-row-$i ${'A' * 240}')),
        );
      }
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

      // Windows 桌面端多条不换行长行渲染不应抛出 ScrollController 重复附着异常
      expect(tester.takeException(), isNull);

      final viewFinder = find.byType(CommunicationSessionDataView);
      final viewportRect = tester.getRect(viewFinder);
      final horizontalScrollables = find.descendant(
        of: viewFinder,
        matching: find.byWidgetPredicate(
          (w) => w is SingleChildScrollView && w.scrollDirection == Axis.horizontal,
        ),
      );
      expect(horizontalScrollables, findsWidgets);

      final targetRowFinder = horizontalScrollables.first;
      final targetRowCenter = tester.getCenter(targetRowFinder);
      final hScrollable = tester.state<ScrollableState>(
        find.descendant(of: targetRowFinder, matching: find.byType(Scrollable)),
      );
      expect(hScrollable.position.maxScrollExtent, greaterThan(0));
      expect(hScrollable.position.pixels, 0);

      // Shift + 滚轮向下（Windows 上 dy > 0, dx == 0）应驱动该行向右横向滚动
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      try {
        await _sendWheel(tester, targetRowCenter, const Offset(0, 120));
        await tester.pumpAndSettle();
      } finally {
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      }

      expect(
        hScrollable.position.pixels,
        greaterThan(0),
        reason: 'Windows 不换行模式下 Shift+滚轮未驱动行内横向滚动',
      );
      expect(
        find.text('回到最新'),
        findsNothing,
        reason: 'Shift+滚轮横向滚动不应误触发外层纵向滚动退出跟底',
      );

      // 释放 Shift 后普通滚轮向上，应正常纵向滚动并退出跟底
      final vScrollable = tester.state<ScrollableState>(
        find.descendant(of: viewFinder, matching: find.byType(Scrollable)).first,
      );
      final beforeV = vScrollable.position.pixels;
      await _sendWheel(tester, viewportRect.center, const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(vScrollable.position.pixels, lessThan(beforeV));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    '场景H (Windows)：右键按住释放与二次右键均能稳定唤出菜单，悬停滚动条滚轮可正常滚动',
    (tester) async {
      tester.view.physicalSize = const Size(900, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final transport = RecordingTransport()..finish();
      final fixture = await _createSession(
        tester,
        id: 's8',
        transport: transport,
      );
      final openSession = fixture.openSession;

      for (var i = 0; i < 80; i++) {
        transport.input.add(TransportInput(utf8.encode('menu-row-$i payload')));
      }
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

      final viewFinder = find.byType(CommunicationSessionDataView);
      final viewportRect = tester.getRect(viewFinder);
      final firstPos = Offset(viewportRect.left + 200, viewportRect.top + 120);
      final secondPos = Offset(viewportRect.left + 320, viewportRect.top + 180);

      // 1. 模拟真实人类右键点击（按下 -> 停留 100ms -> 松开），不应被 SelectableRegion 抢焦点关闭
      final r1 = await tester.startGesture(
        firstPos,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 100));
      await r1.up();
      await tester.pumpAndSettle();

      expect(
        find.text('显示格式'),
        findsOneWidget,
        reason: 'Windows 下按住右键 100ms 后松开，右键菜单未能唤出或被立即关闭',
      );

      // 2. 菜单已打开时在另一位置再次右键，应关闭旧菜单并在新位置稳定重新打开
      final r2 = await tester.startGesture(
        secondPos,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 80));
      await r2.up();
      await tester.pumpAndSettle();

      expect(
        find.text('显示格式'),
        findsOneWidget,
        reason: '右键菜单已打开时在另一位置再次右键，菜单未能重新唤出',
      );

      // 左键空白处关闭菜单
      await tester.tapAt(firstPos, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(find.text('显示格式'), findsNothing);

      // 取消、超出容差和同帧再次按下均不应弹出旧菜单。
      Future<TestGesture> rightDown() => tester.startGesture(
        firstPos,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await (await rightDown()).cancel();
      await tester.pumpAndSettle();
      expect(find.text('显示格式'), findsNothing);
      final far = await rightDown();
      await far.moveBy(const Offset(13, 0));
      await far.up();
      await tester.pumpAndSettle();
      expect(find.text('显示格式'), findsNothing);
      await (await rightDown()).up();
      final next = await rightDown();
      await tester.pumpAndSettle();
      expect(find.text('显示格式'), findsNothing);
      await next.moveBy(const Offset(12, 0));
      await next.up();
      await tester.pumpAndSettle();
      expect(find.text('显示格式'), findsOneWidget);
      await tester.tapAt(firstPos, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();

      // 3. 悬停在滚动条上滚动滚轮，应能正常向上滚动数据区
      final scrollbar = find.byKey(const ValueKey('session-history-scrollbar-s8'));
      final sbCenter = tester.getCenter(scrollbar);
      final vScrollable = tester.state<ScrollableState>(
        find.descendant(of: viewFinder, matching: find.byType(Scrollable)).first,
      );
      final beforeScroll = vScrollable.position.pixels;
      await _sendWheel(tester, sbCenter, const Offset(0, -150));
      await tester.pumpAndSettle();

      expect(
        vScrollable.position.pixels,
        lessThan(beforeScroll),
        reason: '鼠标悬停在滚动条区域时滚轮无法滚动会话内容',
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    '场景I：持续接收大数据量进入全历史模式时，滚轮向上不应出现滚动条突然向上闪跳后弹回',
    (tester) async {
      final transport = RecordingTransport();
      final env = await _createSession(tester, id: 's9', transport: transport);

      // 注入 900 条记录以超过单窗口 800 条上限，进入 local == false 全历史滚动条模式
      for (var i = 1; i <= 900; i++) {
        transport.input.add(TransportInput(utf8.encode('LIVE_RX_LINE_$i\n')));
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );

      await tester.pumpWidget(
        FluentApp(
          title: 'test',
          home: SizedBox(
            width: 800,
            height: 400,
            child: CommunicationSessionDataView(
              session: env.openSession,
              saveDisplay: () {},
              layoutMenu: const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 模拟此前曾回看过早期历史（残留旧 historyAnchor），再回到最新跟底
      env.openSession.historyAnchor = (sequence: 20, byteOffset: 0, offset: 0);
      await tester.pump();

      final trackFinder = find.byKey(
        const ValueKey('session-history-scrollbar-s9'),
      );
      final thumbFinder = find.byKey(
        const ValueKey('session-history-thumb-s9'),
      );
      final viewFinder = find.byKey(const PageStorageKey('data-s9'));
      final trackRect = tester.getRect(trackFinder);
      final beforeThumb = tester.getRect(thumbFinder);

      // 跟底状态下，持续涌入新包时滑块底边恒紧贴轨道底边，绝不向上闪烁
      for (var k = 0; k < 5; k++) {
        transport.input.add(TransportInput(utf8.encode('BURST_$k\n')));
        await tester.pump(const Duration(milliseconds: 16));
        final duringRx = tester.getRect(thumbFinder);
        expect(
          (trackRect.bottom - duringRx.bottom).abs(),
          lessThan(2.0),
          reason: '持续收包跟底时滑块向上闪离底部',
        );
      }

      // 向上轻轻滚动一格（-40px），记录离开跟底第一帧与稳定后的滑块位置
      await _sendWheel(tester, tester.getCenter(viewFinder), const Offset(0, -40));
      final firstFrameThumb = tester.getRect(thumbFinder);
      await tester.pumpAndSettle();
      final settledThumb = tester.getRect(thumbFinder);

      // 离开跟底第一帧绝不能向上闪跳一大截（如闪到半腰 100px+ 再弹回）
      final firstFrameJump = (beforeThumb.top - firstFrameThumb.top).abs();
      final reboundDelta = (settledThumb.top - firstFrameThumb.top).abs();
      expect(
        firstFrameJump,
        lessThan(40.0),
        reason:
            '向上轻滚一格首帧滑块向上闪跳过大：before=${beforeThumb.top}, first=${firstFrameThumb.top}, settled=${settledThumb.top}',
      );
      expect(
        reboundDelta,
        lessThan(20.0),
        reason:
            '离开跟底后滑块先向上闪跳再弹回：first=${firstFrameThumb.top}, settled=${settledThumb.top}',
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    '场景J：变高长短报文混合下，鼠标拖拽调试模式滚动条滑块必须 1:1 紧跟指针且高度锁定不闪飞',
    (tester) async {
      final transport = RecordingTransport();
      final env = await _createSession(tester, id: 's10', transport: transport);

      // 构造 120 条高度差异极大的混合报文（短 1 行 vs 长 8 行），放大 SliverList 估算漂移
      for (var i = 1; i <= 120; i++) {
        final text = (i % 6 == 0)
            ? List.generate(8, (line) => 'LONG_PKT_${i}_L$line').join('\n')
            : 'SHORT_PKT_$i';
        transport.input.add(TransportInput(utf8.encode('$text\n')));
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );

      await tester.pumpWidget(
        FluentApp(
          title: 'test',
          home: SizedBox(
            width: 800,
            height: 400,
            child: CommunicationSessionDataView(
              session: env.openSession,
              saveDisplay: () {},
              layoutMenu: const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final trackFinder = find.byKey(
        const ValueKey('session-history-scrollbar-s10'),
      );
      final thumbFinder = find.byKey(
        const ValueKey('session-history-thumb-s10'),
      );
      final trackRect = tester.getRect(trackFinder);
      final initialThumb = tester.getRect(thumbFinder);

      // 按住滑块中心开始向上拖拽
      final drag = await tester.startGesture(
        initialThumb.center,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      final lockedHeight = tester.getRect(thumbFinder).height;

      // 连续拖动经过 70% -> 40% -> 15% -> 55% 位置，校验每一步滑块中心紧跟指针且高度恒定
      for (final ratio in [0.70, 0.40, 0.15, 0.55]) {
        final targetY = trackRect.top + lockedHeight / 2 +
            (trackRect.height - lockedHeight) * ratio;
        await drag.moveTo(Offset(trackRect.center.dx, targetY));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        final curThumb = tester.getRect(thumbFinder);
        expect(
          curThumb.height,
          closeTo(lockedHeight, 0.5),
          reason: '拖拽过程中滑块高度发生跳变',
        );
        expect(
          (curThumb.center.dy - targetY).abs(),
          lessThan(2.5),
          reason:
              '拖拽到 ratio=$ratio 时滑块未 1:1 紧跟鼠标：expected=$targetY, actual=${curThumb.center.dy}',
        );
      }

      await drag.up();
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
