import 'dart:convert';
import 'dart:typed_data';

import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom_core/features/communication/application/communication_transport.dart';
import 'package:clovecom/features/communication/application/terminal/ghostty_key_mapper.dart';
import 'package:clovecom/features/communication/application/terminal/terminal_engine.dart';
import 'package:clovecom/features/communication/presentation/terminal/terminal_session_controller.dart';
import 'package:clovecom/shared/design_system/theme/terminal_color_schemes.dart';
import 'package:clovecom/shared/design_system/theme/winc_themes.dart';
import 'package:clovecom/features/communication/presentation/terminal/render_terminal.dart';
import 'package:clovecom/features/communication/presentation/terminal/terminal_session_view.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/communication_transports.dart' show add, RecordingTransport;

/// 纯内存终端引擎测试适配器（零 DLL 依赖）。
class FakeTerminalEngine implements TerminalEngine {
  FakeTerminalEngine({
    required this.cols,
    required this.rows,
    this.onRenderHoldChanged,
    this.onBell,
    this.onTitleChanged,
  }) : rowsData = List<TerminalRowSnapshot?>.filled(rows, null, growable: true);

  final void Function(bool held)? onRenderHoldChanged;
  final void Function()? onBell;
  final void Function(String title)? onTitleChanged;

  final List<Uint8List> writtenChunks = [];
  final List<bool> implicitCrFlags = [];
  final List<Uint8List> _pendingPtyWrites = [];

  int syncCount = 0;
  int colorSyncCount = 0;
  int clearPendingCount = 0;
  bool _disposed = false;
  bool _renderHeld = false;
  int _bellCount = 0;
  String _title = '';
  String _searchQuery = '';
  bool _hasSelection = false;
  TerminalColorsSnapshot? _colors;

  @override
  bool get disposed => _disposed;
  @override
  int cols;
  @override
  int rows;
  @override
  List<TerminalRowSnapshot?> rowsData;
  @override
  TerminalCursorSnapshot cursor = TerminalCursorSnapshot.hidden;
  @override
  TerminalScrollbarSnapshot scrollbar = TerminalScrollbarSnapshot.empty;
  @override
  TerminalColorsSnapshot? get colors => _colors;
  @override
  bool get renderHeld => _renderHeld;
  @override
  int get bellCount => _bellCount;
  @override
  String get title => _title;
  @override
  bool get hasSelection => _hasSelection;
  @override
  bool get isBracketedPasteMode => false;
  @override
  bool get isMouseTracking => false;
  @override
  TerminalMouseCursor get mouseShape => TerminalMouseCursor.text;
  @override
  String get searchQuery => _searchQuery;
  @override
  TerminalSelectionAutoscroll get selectionAutoscroll =>
      TerminalSelectionAutoscroll.none;

  void triggerRenderHold(bool held) {
    _renderHeld = held;
    onRenderHoldChanged?.call(held);
  }

  void triggerBell() {
    _bellCount++;
    onBell?.call();
  }

  void triggerTitle(String next) {
    _title = next;
    onTitleChanged?.call(next);
  }

  void enqueuePtyWrite(Uint8List bytes) => _pendingPtyWrites.add(bytes);

  @override
  void writeBytes(List<int> bytes, {bool implicitCrOnLf = false}) {
    writtenChunks.add(Uint8List.fromList(bytes));
    implicitCrFlags.add(implicitCrOnLf);
  }

  @override
  void writeString(String text, {bool implicitCrOnLf = false}) =>
      writeBytes(utf8.encode(text), implicitCrOnLf: implicitCrOnLf);

  @override
  List<Uint8List> takePendingPtyWrites() {
    final out = List<Uint8List>.from(_pendingPtyWrites);
    _pendingPtyWrites.clear();
    return out;
  }

  @override
  void clearPendingPtyWrites() {
    clearPendingCount++;
    _pendingPtyWrites.clear();
  }

  @override
  void resize(int cols, int rows, {int cellWidthPx = 0, int cellHeightPx = 0}) {
    this.cols = cols;
    this.rows = rows;
    rowsData = List<TerminalRowSnapshot?>.filled(rows, null, growable: true);
  }

  @override
  void setScrollbackMaxBytes(int maxBytes) {}

  @override
  void syncDefaultColors({
    required int foregroundRgb,
    required int backgroundRgb,
    int? cursorRgb,
    required List<int> ansi16Rgb,
  }) {
    colorSyncCount++;
    _colors = TerminalColorsSnapshot(
      backgroundRgb: backgroundRgb,
      foregroundRgb: foregroundRgb,
      cursorRgb: cursorRgb,
      paletteRgb: Int32List.fromList(ansi16Rgb),
      version: (_colors?.version ?? 0) + 1,
    );
  }

  @override
  TerminalSyncMetrics syncRenderState() {
    syncCount++;
    return const TerminalSyncMetrics(
      dirtyKind: TerminalDirtyKind.partial,
      dirtyRows: 1,
      syncMicroseconds: 10,
    );
  }

  final List<int> scrollDeltas = [];
  final List<int> scrollToRowOffsets = [];

  @override
  void scrollDelta(int lines) => scrollDeltas.add(lines);
  @override
  void scrollToTop() {}
  @override
  void scrollToBottom() {}
  @override
  void scrollToRow(int rowOffset) {
    scrollToRowOffsets.add(rowOffset);
    scrollbar = TerminalScrollbarSnapshot(
      total: scrollbar.total,
      offset: rowOffset.clamp(0, scrollbar.maxOffset),
      len: scrollbar.len,
    );
  }
  @override
  void clearScreen() {}
  @override
  void reset() {}

  @override
  Uint8List encodeKeyEvent(MappedGhosttyKeyEvent mapped) =>
      mapped.unshiftedCodepoint == 0 && mapped.utf8Text.isEmpty
      ? Uint8List.fromList([0x0D])
      : Uint8List(0);
  @override
  bool isPasteSafe(String text) => !text.contains('\n');
  @override
  Uint8List encodePaste(String text, {required bool bracketed}) =>
      Uint8List.fromList(utf8.encode(text));
  @override
  Uint8List encodeMouseEvent({
    required TerminalMouseAction action,
    TerminalMouseButton? button,
    required int mods,
    required double x,
    required double y,
    required bool anyButtonPressed,
  }) => Uint8List(0);
  @override
  void updateMouseGeometry({
    required int screenWidth,
    required int screenHeight,
    required int cellWidth,
    required int cellHeight,
    int paddingTop = 0,
    int paddingBottom = 0,
    int paddingLeft = 0,
    int paddingRight = 0,
  }) {}

  @override
  bool handleSelectionPress({
    required int col,
    required int row,
    required double x,
    required double y,
    required int timeNs,
  }) => false;
  @override
  bool handleSelectionDrag({
    required int col,
    required int row,
    required double x,
    required double y,
    required bool rectangle,
    required int cellWidth,
    required int paddingLeft,
    required int screenHeight,
  }) => false;
  @override
  void handleSelectionRelease({int? col, int? row}) {}
  @override
  bool handleSelectionAutoscrollTick({
    required int col,
    required int row,
    required double x,
    required double y,
    required bool rectangle,
    required int cellWidth,
    required int paddingLeft,
    required int screenHeight,
  }) => false;

  @override
  bool selectAll() {
    _hasSelection = true;
    return true;
  }

  @override
  void clearSelection() => _hasSelection = false;
  @override
  String formatSelectionPlain() => '';
  @override
  String formatTerminal(
    TerminalExportFormat format, {
    bool unwrap = true,
    bool trim = true,
  }) => '';

  @override
  void setSearchQuery(String query) => _searchQuery = query;
  @override
  TerminalSearchStatus stepSearch({int maxTicks = 16}) =>
      TerminalSearchStatus.complete;
  @override
  void runSearchToCompletion() {}
  @override
  TerminalSearchSnapshot readSearchSnapshot() => _searchQuery.isEmpty
      ? TerminalSearchSnapshot.empty
      : TerminalSearchSnapshot(
          query: _searchQuery,
          totalMatches: 2,
          selectedIndex: 0,
          viewportMatches: const [],
          complete: true,
        );
  @override
  bool selectNextMatch() => true;
  @override
  bool selectPrevMatch() => true;
  @override
  List<TerminalSearchMatch> searchViewport(String query) => const [];

  @override
  void dispose() => _disposed = true;
}

void main() {
  testWidgets('终端语义读取可见行，略过隐藏单元格和视口外行', (tester) async {
    final engine = FakeTerminalEngine(cols: 6, rows: 2);
    TerminalRowSnapshot row(int id, List<TerminalCell> cells) =>
        TerminalRowSnapshot(
          id0: id,
          id1: 0,
          cells: cells,
          hasWideOrComplex: true,
          version: 1,
        );
    TerminalCell cell(String text, {int wide = 0, int flags = 0}) =>
        TerminalCell(
          text: text,
          wide: wide,
          fg: const TerminalColor.none(),
          bg: const TerminalColor.none(),
          flags: flags,
        );
    engine.rowsData = [
      row(1, [
        cell('甲', wide: 1),
        cell('', wide: 2),
        cell('A'),
        cell('秘密', flags: TerminalStyleFlags.invisible),
      ]),
      row(2, [cell('视口外')]),
    ];

    Future<void> paint(int version) => tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 160,
            height: 12,
            child: RenderTerminal(
              engine: engine,
              scheme: defaultTerminalColorScheme,
              fontSize: 13,
              repaintVersion: version,
              hasFocus: false,
              showLineNumbers: false,
              showTimestamps: false,
              gutterPadding: false,
              padding: EdgeInsets.zero,
            ),
          ),
        ),
      ),
    );
    await paint(1);
    expect(find.semantics.byLabel('甲A'), findsOne);
    expect(find.semantics.byLabel(RegExp('秘密|视口外')), findsNothing);

    engine.rowsData[0] = row(3, [cell('新内容')]);
    await paint(2);
    expect(find.semantics.byLabel('新内容'), findsOne);
    expect(find.semantics.byLabel('甲A'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('TerminalSessionController 无 DLL 下完成 64KB 回放、收包与看门狗恢复', (
    tester,
  ) async {
    final transport = RecordingTransport()..finish();
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport,
    );
    add(runtime, 't1');
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    await sessions.ready;
    await sessions.connect('t1', sessions.layout.groups.first);
    final session = sessions['t1']!;
    addTearDown(() async {
      sessions.dispose();
      await runtime.dispose();
    });

    // 在创建终端控制器前先接收历史 RX 数据
    transport.input.add(TransportInput(Uint8List.fromList(utf8.encode('BOOT\n'))));
    await tester.pump(const Duration(milliseconds: 50));

    late FakeTerminalEngine fake;
    final controller = TerminalSessionController.of(
      session,
      engineFactory: ({
        required int cols,
        required int rows,
        void Function(bool held)? onRenderHoldChanged,
        void Function()? onBell,
        void Function(String title)? onTitleChanged,
      }) {
        return fake = FakeTerminalEngine(
          cols: cols,
          rows: rows,
          onRenderHoldChanged: onRenderHoldChanged,
          onBell: onBell,
          onTitleChanged: onTitleChanged,
        );
      },
    );

    // 验证热区回放 + 回放阶段清除了待发 PTY 应答 + 首屏已同步
    expect(fake.writtenChunks, isNotEmpty);
    expect(utf8.decode(fake.writtenChunks.first), 'BOOT\n');
    expect(fake.clearPendingCount, 1);
    expect(fake.syncCount, 1);

    // 订阅监听者后测试 RENDER_HOLD 挂起与 1s 看门狗自动解除
    var notifications = 0;
    controller.addListener(() => notifications++);
    fake.triggerRenderHold(true);
    transport.input.add(TransportInput(Uint8List.fromList(utf8.encode('LIVE'))));
    await tester.pump(const Duration(milliseconds: 100));
    expect(fake.syncCount, 1); // 挂起期间不触发同步

    // 推进超过 1000ms 看门狗超时，自动强制同步一次
    await tester.pump(const Duration(milliseconds: 1000));
    expect(fake.syncCount, greaterThan(1));
    expect(notifications, greaterThan(0));
  });

  testWidgets('TerminalSessionView 引擎初始化失败时优雅降级并可一键切回调试模式', (
    tester,
  ) async {
    final transport = RecordingTransport()..finish();
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport,
    );
    add(runtime, 't2');
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    await sessions.ready;
    await sessions.connect('t2', sessions.layout.groups.first);
    final session = sessions['t2']!;
    addTearDown(() async {
      sessions.dispose();
      await runtime.dispose();
    });

    var switchedToDebug = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TerminalSessionView(
            session: session,
            connection: runtime.connection('t2'),
            saveDisplay: () {},
            layoutMenu: const [],
            onSwitchToDebug: () => switchedToDebug = true,
            engineFactory: ({
              required int cols,
              required int rows,
              void Function(bool held)? onRenderHoldChanged,
              void Function()? onBell,
              void Function(String title)? onTitleChanged,
            }) => throw const TerminalUnavailableException('缺少 ghostty-vt.dll'),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('terminal-fallback-t2')), findsOneWidget);
    expect(find.text('终端引擎初始化失败'), findsOneWidget);
    expect(find.textContaining('缺少 ghostty-vt.dll'), findsOneWidget);

    await tester.tap(find.text('切换回调试模式'));
    await tester.pump();
    expect(switchedToDebug, isTrue);
  });

  testWidgets('TerminalSessionController 按 scheme.id 去重配色同步并应用 Enter 行尾序列', (
    tester,
  ) async {
    final transport = RecordingTransport()..finish();
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport,
    );
    add(runtime, 't3');
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    await sessions.ready;
    await sessions.connect('t3', sessions.layout.groups.first);
    final session = sessions['t3']!;
    addTearDown(() async {
      sessions.dispose();
      await runtime.dispose();
    });

    late FakeTerminalEngine fake;
    final controller = TerminalSessionController.of(
      session,
      engineFactory: ({
        required int cols,
        required int rows,
        void Function(bool held)? onRenderHoldChanged,
        void Function()? onBell,
        void Function(String title)? onTitleChanged,
      }) => fake = FakeTerminalEngine(cols: cols, rows: rows),
    );

    final light = defaultWincTheme(dark: false).toTerminalColorScheme();
    final dark = defaultWincTheme(dark: true).toTerminalColorScheme();
    controller.syncColorScheme(light);
    controller.syncColorScheme(light);
    expect(fake.colorSyncCount, 1);
    controller.syncColorScheme(dark);
    expect(fake.colorSyncCount, 2);

    const enterEvent = KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.enter,
      logicalKey: LogicalKeyboardKey.enter,
      timeStamp: Duration.zero,
    );
    expect(
      controller
          .encodeFlutterKeyEvent(
            enterEvent,
            enterSequence: TerminalEnterSequence.cr,
          )
          .bytes,
      orderedEquals([0x0D]),
    );
    expect(
      controller
          .encodeFlutterKeyEvent(
            enterEvent,
            enterSequence: TerminalEnterSequence.lf,
          )
          .bytes,
      orderedEquals([0x0A]),
    );
    expect(
      controller
          .encodeFlutterKeyEvent(
            enterEvent,
            enterSequence: TerminalEnterSequence.crlf,
          )
          .bytes,
      orderedEquals([0x0D, 0x0A]),
    );
  });

  testWidgets('TerminalSessionView 单格小步长滚轮（如 Win10 1行/格 20px）应立即响应滚动', (
    tester,
  ) async {
    final transport = RecordingTransport()..finish();
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport,
    );
    add(runtime, 't4');
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    await sessions.ready;
    await sessions.connect('t4', sessions.layout.groups.first);
    final session = sessions['t4']!;
    addTearDown(() async {
      sessions.dispose();
      await runtime.dispose();
    });

    late FakeTerminalEngine fake;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 400,
            child: TerminalSessionView(
              session: session,
              connection: runtime.connection('t4'),
              saveDisplay: () {},
              layoutMenu: const [],
              engineFactory: ({
                required int cols,
                required int rows,
                void Function(bool held)? onRenderHoldChanged,
                void Function()? onBell,
                void Function(String title)? onTitleChanged,
              }) {
                fake = FakeTerminalEngine(cols: cols, rows: rows)
                  ..scrollbar = const TerminalScrollbarSnapshot(
                    total: 200,
                    offset: 176,
                    len: 24,
                  );
                return fake;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final center = tester.getCenter(find.byType(TerminalSessionView));
    tester.binding.handlePointerEvent(
      PointerScrollEvent(
        position: center,
        scrollDelta: const Offset(0, -20),
        kind: PointerDeviceKind.mouse,
      ),
    );
    await tester.pump();

    expect(
      fake.scrollDeltas,
      isNotEmpty,
      reason: '单格 20px 小步长滚轮未触发终端滚动，导致 Win10/1行步长设置下首次滚轮无反应',
    );
    expect(fake.scrollDeltas.first, -1);
  });

  testWidgets(
    'TerminalSessionView (Windows) 支持右键按住释放/二次右键、触控板双指滚动及滚动条悬停滚轮',
    (tester) async {
      final transport = RecordingTransport()..finish();
      final runtime = CommunicationRuntime(
        transportFactory: (_) async => transport,
      );
      add(runtime, 't5');
      final sessions = CommunicationSessions(
        runtime: runtime,
        defaults: DisplayConfig.new,
      );
      await sessions.ready;
      await sessions.connect('t5', sessions.layout.groups.first);
      final session = sessions['t5']!;
      addTearDown(() async {
        sessions.dispose();
        await runtime.dispose();
      });

      late FakeTerminalEngine fake;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 800,
              height: 400,
              child: TerminalSessionView(
                session: session,
                connection: runtime.connection('t5'),
                saveDisplay: () {},
                layoutMenu: const [],
                engineFactory: ({
                  required int cols,
                  required int rows,
                  void Function(bool held)? onRenderHoldChanged,
                  void Function()? onBell,
                  void Function(String title)? onTitleChanged,
                }) {
                  fake = FakeTerminalEngine(cols: cols, rows: rows)
                    ..scrollbar = const TerminalScrollbarSnapshot(
                      total: 200,
                      offset: 176,
                      len: 24,
                    );
                  return fake;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final rect = tester.getRect(find.byType(TerminalSessionView));
      final p1 = Offset(rect.left + 160, rect.top + 120);
      final p2 = Offset(rect.left + 260, rect.top + 180);

      // 1. 按住右键 100ms 后释放，右键菜单应稳定弹出
      final r1 = await tester.startGesture(
        p1,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 100));
      await r1.up();
      await tester.pumpAndSettle();
      expect(find.text('终端开关'), findsOneWidget);

      // 2. 菜单已打开时在另一位置再次右键，应重新定位并保持打开
      final r2 = await tester.startGesture(
        p2,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 80));
      await r2.up();
      await tester.pumpAndSettle();
      expect(find.text('终端开关'), findsOneWidget);

      // 左键关闭菜单
      await tester.tapAt(p1, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(find.text('终端开关'), findsNothing);

      // 3. 触控板双指滑动（PointerPanZoomUpdateEvent）应能滚动终端历史
      fake.scrollDeltas.clear();
      tester.binding.handlePointerEvent(
        PointerPanZoomStartEvent(position: rect.center),
      );
      tester.binding.handlePointerEvent(
        PointerPanZoomUpdateEvent(
          position: rect.center,
          pan: const Offset(0, 64),
          panDelta: const Offset(0, 64),
        ),
      );
      tester.binding.handlePointerEvent(
        PointerPanZoomEndEvent(position: rect.center),
      );
      await tester.pump();
      expect(
        fake.scrollDeltas,
        isNotEmpty,
        reason: '终端视图未响应触控板双指滑动事件',
      );
      expect(fake.scrollDeltas.first, lessThan(0));

      // 4. 鼠标悬停在右侧终端滚动条上滚动滚轮应能驱动终端滚动
      fake.scrollDeltas.clear();
      final scrollbarPos = Offset(rect.right - 6, rect.center.dy);
      tester.binding.handlePointerEvent(
        PointerScrollEvent(
          position: scrollbarPos,
          scrollDelta: const Offset(0, -64),
          kind: PointerDeviceKind.mouse,
        ),
      );
      await tester.pump();
      expect(
        fake.scrollDeltas,
        isNotEmpty,
        reason: '鼠标悬停在终端滚动条区域时滚轮未触发终端滚动',
      );
      expect(fake.scrollDeltas.first, lessThan(0));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
