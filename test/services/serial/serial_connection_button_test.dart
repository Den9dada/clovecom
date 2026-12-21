import 'package:clovecom/features/communication/presentation/serial_port_view.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/material_ui_finders.dart';

void main() {
  testWidgets('空工作台提示通过会话列表打开会话', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const FluentApp(
        home: SerialPortView(),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('打开串口'), findsNothing);
    expect(find.text('通信连接订阅'), findsNothing);
    expect(find.text('双击右侧会话列表中的会话以打开'), findsOneWidget);
    expect(findMaterialTooltip('打开连接会话'), findsNothing);
    expect(find.byKey(const ValueKey('right-sidebar-gear-top')), findsOneWidget);
    expect(findMaterialTooltip('折叠会话列表'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
