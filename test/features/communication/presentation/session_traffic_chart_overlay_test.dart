import 'dart:async';

import 'package:clovecom_core/shared/transport/recording.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/presentation/session/session_pane_shell.dart';
import 'package:clovecom/features/communication/presentation/session/session_traffic_chart_overlay.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom_core/shared/transport/connection_definition.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/communication_transports.dart' show RecordingTransport;

// 保留真实会话接收队列，同时为缩放场景提供跨分钟的报文时间。
class _TimedRuntime extends CommunicationRuntime {
  final input = StreamController<RawPacket>.broadcast(sync: true);
  @override
  Stream<RawPacket> get packets => input.stream;
}

Widget _wrapFluent(Widget child) => FluentApp(
  home: Overlay(initialEntries: [OverlayEntry(builder: (context) => child)]),
);

class _TrafficShellHarness extends StatefulWidget {
  const _TrafficShellHarness({required this.session, required this.connection});

  final OpenCommunicationSession session;
  final ConnectionSnapshot connection;

  @override
  State<_TrafficShellHarness> createState() => _TrafficShellHarnessState();
}

class _TrafficShellHarnessState extends State<_TrafficShellHarness> {
  bool _trafficChartOpen = false;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 720,
      height: 460,
      child: SessionPaneShell(
        session: widget.session,
        connection: widget.connection,
        saveDisplay: () {},
        trafficChartOpen: _trafficChartOpen,
        onToggleTrafficChart: () =>
            setState(() => _trafficChartOpen = !_trafficChartOpen),
        bodyBuilder: (context, commands, onZoomDelta, onSwitchToDebug) {
          return Stack(
            fit: StackFit.expand,
            children: [
              const Center(child: Text('DATA_VIEW_BODY')),
              if (_trafficChartOpen)
                Positioned.fill(
                  child: SessionTrafficChartOverlay(
                    session: widget.session,
                    sessionLabel: widget.connection.name,
                    onClose: () => setState(() => _trafficChartOpen = false),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

void main() {
  testWidgets('点击右上角收发统计打开流量图表，二次点击收回，清空统计同步归零', (tester) async {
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
    final def = ConnectionDefinition.forSerial(
      id: 'traffic-test-1',
      name: 'COM3',
      params: SerialInterfaceParams(serialPort: 'COM3'),
    );
    runtime.addConnection(def);
    await sessions.connect(def.id, sessions.layout.groups.first);
    final openSession = sessions[def.id]!;
    final snapshot = runtime.connection(def.id);

    await tester.pumpWidget(
      _wrapFluent(
        Center(
          child: _TrafficShellHarness(
            session: openSession,
            connection: snapshot,
          ),
        ),
      ),
    );
    await tester.pump();

    final trigger = find.byKey(
      ValueKey('session-statistics-trigger-${def.id}'),
    );
    final overlay = find.byKey(ValueKey('session-traffic-overlay-${def.id}'));
    expect(trigger, findsOneWidget);
    expect(overlay, findsNothing);

    // 点击右上角收发统计进入流量统计图表（空态）
    await tester.tap(trigger);
    await tester.pump();
    expect(overlay, findsOneWidget);
    expect(find.text('暂无流量数据'), findsOneWidget);

    // 注入实时流量数据后图表立刻切换为绘制态
    transport.input.add(TransportInput(Uint8List(2048)));
    await tester.pump();
    await openSession.write(Uint8List(1024));
    expect(openSession.sentBytes, 1024);
    expect(openSession.trafficStats.totalTxPackets, 1);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('暂无流量数据'), findsNothing);
    expect(find.text('2.0 KB'), findsOneWidget);
    expect(find.text('1.0 KB'), findsOneWidget);

    // 清空统计（与清空历史同源）后图表立即恢复空态
    openSession.resetStatistics();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('暂无流量数据'), findsOneWidget);

    // 再次点击右上角收发统计触发区收回浮层
    await tester.tap(trigger);
    await tester.pump();
    expect(overlay, findsNothing);

    // 再次打开后按 Esc 关闭
    await tester.tap(trigger);
    await tester.pump();
    expect(overlay, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(overlay, findsNothing);
  });

  testWidgets('滚轮缩放保留自定义跨度，定时刷新后不弹回预设窗口', (tester) async {
    final runtime = _TimedRuntime();
    addTearDown(runtime.input.close);
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    addTearDown(() async {
      sessions.dispose();
      await runtime.dispose();
    });

    await sessions.ready;
    final def = ConnectionDefinition.forSerial(
      id: 'traffic-zoom-1',
      name: 'COM4',
      params: SerialInterfaceParams(serialPort: 'COM4'),
    );
    runtime.addConnection(def);
    sessions.open(def.id, sessions.layout.groups.first);
    final openSession = sessions[def.id]!;
    final snapshot = runtime.connection(def.id);

    final now = DateTime.now();
    // 写入 180 秒跨度的数据
    void receive(int size, DateTime time) => runtime.input.add(
      RawPacket(connectionId: def.id, receivedAt: time, bytes: Uint8List(size)),
    );
    receive(100, now.subtract(const Duration(seconds: 180)));
    receive(200, now);
    await tester.pump(const Duration(milliseconds: 50));

    await tester.pumpWidget(
      _wrapFluent(
        Center(
          child: _TrafficShellHarness(
            session: openSession,
            connection: snapshot,
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(
      find.byKey(ValueKey('session-statistics-trigger-${def.id}')),
    );
    await tester.pump();

    final overlayBox = tester.getRect(
      find.byKey(ValueKey('session-traffic-overlay-${def.id}')),
    );
    // 在图表右侧向下滚轮放大（靠近最新时间）
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    final rightPoint = Offset(overlayBox.right - 40, overlayBox.center.dy + 40);
    await tester.sendEventToBinding(pointer.hover(rightPoint));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -120)));
    await tester.pump();

    // 经过多个 500ms 定时刷新周期，仍应停留在自定义缩放态（预设 5m 芯片保持未选中，不弹回预设）
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('5m'), findsOneWidget);
    // 点击 1m 预设后恢复预设跟随态
    await tester.tap(find.text('1m'));
    await tester.pump();
    expect(
      find.byKey(ValueKey('traffic-follow-latest-${def.id}')),
      findsNothing,
    );

    // 关闭「自动缩放」二值按键后，新增更高峰值数据不改变纵轴量程；重新开启后恢复自动缩放
    final autoScaleBtn = find.byKey(ValueKey('traffic-auto-scale-${def.id}'));
    bool isAutoScaleOn() => tester
        .widget<Semantics>(
          find
              .descendant(of: autoScaleBtn, matching: find.byType(Semantics))
              .first,
        )
        .properties
        .toggled!;

    expect(autoScaleBtn, findsOneWidget);
    expect(isAutoScaleOn(), isTrue);

    await tester.tap(autoScaleBtn);
    await tester.pump();
    expect(isAutoScaleOn(), isFalse);

    receive(100000, now.add(const Duration(seconds: 1)));
    await tester.pump(const Duration(milliseconds: 600));
    expect(isAutoScaleOn(), isFalse);

    await tester.tap(autoScaleBtn);
    await tester.pump();
    expect(isAutoScaleOn(), isTrue);

    // 按住 Ctrl + 滚轮缩放纵轴：自动关闭「自动缩放」且不改变会话字号
    final fontBefore = openSession.display.fontSize;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(isAutoScaleOn(), isFalse);
    expect(openSession.display.fontSize, fontBefore);
  });
}
