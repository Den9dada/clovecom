import 'package:clovecom/features/communication/presentation/baud_rate_input.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Finder _tooltip(String message) => find.byWidgetPredicate(
  (w) => w is FluentTooltip && w.message == message,
  description: 'FluentTooltip "$message"',
);

Finder _menuOption(String label) => find.descendant(
  of: find.byType(Overlay),
  matching: find.text(label),
);

void main() {
  testWidgets('自定义波特率立即同步，非法值不提交，预设仍可选择', (tester) async {
    var rate = 9600;
    await tester.pumpWidget(
      FluentApp(
        home: StatefulBuilder(
          builder: (context, setState) => Column(
            children: [
              SizedBox(
                width: 200,
                child: BaudRateInput(
                  value: rate,
                  onChanged: (value) => setState(() => rate = value),
                ),
              ),
              FluentButton(
                label: '失焦',
                onPressed: () => FocusScope.of(context).unfocus(),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(FluentTextBox), '250000');
    await tester.pump();
    expect(rate, 250000);
    await tester.enterText(find.byType(FluentTextBox), '0');
    await tester.pump();
    expect(rate, 250000);
    expect(find.text('请输入有效的正整数'), findsOneWidget);
    await tester.tap(find.text('失焦'));
    await tester.pumpAndSettle();
    expect(find.text('250000'), findsOneWidget);
    await tester.tap(_tooltip('常用波特率'));
    await tester.pumpAndSettle();
    final fieldRect = tester.getRect(find.byType(FluentTextBox));
    final menuRect = tester.getRect(_menuOption('1200'));
    expect(menuRect.left, inInclusiveRange(fieldRect.left, fieldRect.left + 20));
    expect(menuRect.top, greaterThanOrEqualTo(fieldRect.bottom));
    await tester.ensureVisible(_menuOption('115200'));
    await tester.pumpAndSettle();
    await tester.tap(_menuOption('115200'));
    await tester.pumpAndSettle();
    expect(rate, 115200);
    expect(find.text('115200'), findsOneWidget);
  });

  testWidgets('连接后禁用手动输入和预设选择', (tester) async {
    await tester.pumpWidget(
      const FluentApp(
        home: SizedBox(
          width: 200,
          child: BaudRateInput(value: 9600, onChanged: null),
        ),
      ),
    );
    expect(
      tester.widget<FluentTextBox>(find.byType(FluentTextBox)).enabled,
      isFalse,
    );
    await tester.tap(_tooltip('常用波特率'));
    await tester.pumpAndSettle();
    expect(_menuOption('1200'), findsNothing);
  });
}
