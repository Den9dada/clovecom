import 'dart:typed_data';

import 'package:clovecom/features/protocol_editor/protocol_editor.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/lua/lua.dart';
import 'package:clovecom/features/communication/presentation/serial_port_view.dart';
import 'package:clovecom/shared/platform/core_listenable_bridge.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/communication_transports.dart' show add;
import 'support/ymodem_device.dart';
import 'support/session_list_actions.dart';

Future<void> _waitUntil(String label, bool Function() predicate) async {
  for (var i = 0; i < 200; i++) {
    if (predicate()) return;
    await Future<void>.delayed(const Duration(milliseconds: 15));
  }
  fail('等待超时：$label');
}

void main() {
  testWidgets('关闭文件会话只取消并销毁本会话任务', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final devices = {
      'a': YmodemDevice()..holdHeader = true,
      'b': YmodemDevice()..holdHeader = true,
    };
    final runtime = CommunicationRuntime(
      transportFactory: (d) async => devices[d.id]!,
    );
    final library = ProtocolLibrary();
    addTearDown(() => tester.runAsync(runtime.dispose));
    addTearDown(library.dispose);
    await tester.runAsync(() async {
      await library.initialize();
      for (final id in devices.keys) {
        add(runtime, id);
        await runtime.openConnection(id);
      }
    });
    final ymodemSend = library.savedInteractions.firstWhere(
      (p) => p.name == ymodemSendProtocolName,
    );
    await tester.runAsync(() => library.ensureInteractionValidated(ymodemSend));
    await tester.pumpWidget(
      CoreChangeNotifierProvider<ProtocolLibrary>.value(
        value: library,
        child: CoreChangeNotifierProvider<CommunicationRuntime>.value(
          value: runtime,
          child: const FluentApp(home: SerialPortView()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final id in devices.keys) {
      await openSessionFromList(tester, id);
    }
    final finished = <String>{};
    final operations = (await tester.runAsync(() async {
      final list = [
        for (final id in devices.keys)
          runtime.protocolTasks
              .run(
                connectionId: id,
                kind: ProtocolTaskKind.fileSend,
                library: library,
                protocolId: ymodemSend.id,
                loadInput: () async => Uint8List.fromList([1, 2, 3]),
                inputName: 'same.bin',
              )
              .whenComplete(() => finished.add(id)),
      ];
      await _waitUntil(
        'tasks-started',
        () =>
            runtime.protocolTasks.tasks.length == 2 &&
            runtime.protocolTasks.tasks.every((t) => t.logs.isNotEmpty),
      );
      return list;
    }))!;
    await tester.runAsync(() async {
      for (final device in devices.values) {
        device.reply([0x43]);
      }
      await _waitUntil(
        'header-written',
        () => devices.values.every((d) => d.writes.isNotEmpty),
      );
    });
    await tester.pump(const Duration(milliseconds: 50));
    expect(runtime.protocolTasks.tasks, hasLength(2));
    expect(
      runtime.protocolTasks.tasks.every(
        (t) => t.phase == ProtocolTaskPhase.running,
      ),
      isTrue,
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('session-close-a')));
    });
    for (var i = 0; i < 40 && runtime.protocolTasks.tasks.length > 1; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    await tester.pump();
    expect(runtime.protocolTasks.tasks.single.connectionId, 'b');
    expect(runtime.protocolTasks.tasks.single.phase, ProtocolTaskPhase.running);
    expect(runtime.connection('a').phase, ConnectionPhase.closed);
    await tester.runAsync(() async {
      devices['b']!
        ..holdHeader = false
        ..reply([6, 0x43]);
    });
    for (var i = 0; i < 300 && finished.length < operations.length; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
    }
    final pending = runtime.protocolTasks.tasks
        .map(
          (task) =>
              '${task.connectionId}: ${task.phase.name} ${task.reason ?? ''}',
        )
        .join('，');
    expect(
      finished,
      {'a', 'b'},
      reason:
          '任务状态 $pending，B 写入 ${devices['b']!.writes.map((bytes) => bytes.take(3).toList()).toList()}',
    );
    await tester.runAsync(() => Future.wait(operations));
    await tester.pump();
    expect(runtime.connection('a').completelyClosed, isTrue);
    expect(
      runtime.protocolTasks.tasks.single.phase,
      ProtocolTaskPhase.succeeded,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('扩展区各模式按内容调整最小高度避免滚动，空间不足时滚动条与内容保留间隔', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final runtime = CommunicationRuntime(
      transportFactory: (_) async => YmodemDevice(),
    );
    final library = ProtocolLibrary();
    addTearDown(() => tester.runAsync(runtime.dispose));
    addTearDown(library.dispose);
    await tester.runAsync(() async {
      await library.initialize();
      add(runtime, 'a');
    });

    await tester.pumpWidget(
      CoreChangeNotifierProvider<ProtocolLibrary>.value(
        value: library,
        child: CoreChangeNotifierProvider<CommunicationRuntime>.value(
          value: runtime,
          child: const FluentApp(home: SerialPortView()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openSessionFromList(tester, 'a');

    // 0. 数据发送模式最小高度不小于 88
    final sendPanelFinder = find.byKey(const ValueKey('session-send-panel'));
    expect(tester.getSize(sendPanelFinder).height, greaterThanOrEqualTo(88.0));

    // 打开发送区菜单 -> 发送模式 -> 文件传输
    await tester.tap(find.byKey(const ValueKey('session-send-menu-a')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('发送模式 (数据发送)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('文件传输'));
    await tester.pumpAndSettle();

    final scrollFinder = find.byKey(
      const ValueKey('session-file-transfer-panel-a'),
    );
    expect(scrollFinder, findsOneWidget);

    // 1. 常规窗口下：文件发送 / 文件接收 / 协议交互 三种子类型高度统一固定，均完整显示无需滚动
    double? fixedTransferHeight;
    for (final kind in ProtocolTaskKind.values) {
      await tester.tap(
        find.byKey(ValueKey('session-transfer-kind-${kind.name}-a')),
      );
      await tester.pumpAndSettle();
      final panelHeight = tester.getSize(sendPanelFinder).height;
      fixedTransferHeight ??= panelHeight;
      expect(panelHeight, fixedTransferHeight);
      expect(panelHeight, greaterThanOrEqualTo(204.0));
      final scroll = tester.widget<SingleChildScrollView>(scrollFinder);
      expect(scroll.controller!.position.maxScrollExtent, 0.0);
      expect(scroll.padding, EdgeInsets.zero);
    }

    // 2. 压缩窗口高度使协议交互扩展区不得不滚动时，滚动条与内容保留右侧间隔
    // 320px 下布局可优先保留完整的 204px 发送区，进一步收窄以实际触发滚动。
    tester.view.physicalSize = const Size(1200, 240);
    await tester.pumpAndSettle();
    expect(
      tester.getSize(sendPanelFinder).height,
      lessThan(fixedTransferHeight!),
    );
    final squeezed = tester.widget<SingleChildScrollView>(scrollFinder);
    expect(squeezed.controller!.position.maxScrollExtent, greaterThan(0));
    expect(squeezed.padding, const EdgeInsets.only(right: 14));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
