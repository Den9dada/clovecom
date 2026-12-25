import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 锁定 FluentToast 提示弹窗不变量：归一化异常前缀、同文去重、空消息丢弃。
void main() {
  Future<void> mountHost(WidgetTester tester) async {
    await tester.pumpWidget(
      const FluentApp(home: SizedBox.shrink()),
    );
  }

  testWidgets('剥离 Bad state/FormatException 前缀并修剪空白', (tester) async {
    await mountHost(tester);
    showFluentToast('Bad state: 串口读取失败或设备已移除');
    await tester.pump();
    expect(find.text('串口读取失败或设备已移除'), findsOneWidget);
    expect(find.textContaining('Bad state:'), findsNothing);
  });

  testWidgets('同文同语义去重，重复错误不堆叠', (tester) async {
    await mountHost(tester);
    showFluentToast('设备已拔出');
    showFluentToast('设备已拔出');
    await tester.pump();
    expect(find.text('设备已拔出'), findsOneWidget);
  });

  testWidgets('不同语义视为不同提示，可并存', (tester) async {
    await mountHost(tester);
    showFluentToast('同一文本', kind: FluentToastKind.error);
    showFluentToast('同一文本', kind: FluentToastKind.warning);
    await tester.pump();
    expect(find.text('同一文本'), findsNWidgets(2));
  });

  testWidgets('空白或仅前缀的消息丢弃，不产生卡片', (tester) async {
    await mountHost(tester);
    showFluentToast('   ');
    showFluentToast('Bad state: ');
    await tester.pump();
    expect(find.byIcon(FluentAppIcons.error), findsNothing);
  });
}