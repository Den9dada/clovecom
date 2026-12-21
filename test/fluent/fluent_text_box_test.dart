import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child) => FluentApp(
    home: Align(alignment: Alignment.topLeft, child: child),
  );

  testWidgets('支持输入、onChanged、onSubmitted 与占位符切换', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    String? latest;
    String? submitted;

    await tester.pumpWidget(
      wrap(
        FluentTextBox(
          controller: controller,
          placeholder: '输入指令',
          onChanged: (v) => latest = v,
          onSubmitted: (v) => submitted = v,
        ),
      ),
    );

    expect(find.text('输入指令'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'AT+RST');
    await tester.pump();
    expect(latest, 'AT+RST');
    expect(find.text('输入指令'), findsNothing);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(submitted, 'AT+RST');
  });

  testWidgets('支持 label、errorText 与 inputFormatters', (tester) async {
    await tester.pumpWidget(
      wrap(
        FluentTextBox(
          label: '波特率',
          errorText: '数值超出范围',
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
      ),
    );
    expect(find.text('波特率'), findsOneWidget);
    expect(find.text('数值超出范围'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), '11abc5200');
    await tester.pump();
    final editable = tester.widget<EditableText>(find.byType(EditableText));
    expect(editable.controller.text, '115200');
  });

  testWidgets('disabled 与 readOnly 阻止输入修改', (tester) async {
    final disabledCtrl = TextEditingController(text: 'locked');
    final readOnlyCtrl = TextEditingController(text: 'readonly');
    addTearDown(disabledCtrl.dispose);
    addTearDown(readOnlyCtrl.dispose);

    await tester.pumpWidget(
      wrap(
        Column(
          children: [
            FluentTextBox(controller: disabledCtrl, enabled: false),
            FluentTextBox(controller: readOnlyCtrl, readOnly: true),
          ],
        ),
      ),
    );

    final editables = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .toList();
    expect(editables[0].readOnly, isTrue);
    expect(editables[1].readOnly, isTrue);
  });

  testWidgets('支持右键弹出 Fluent 上下文菜单并点击全选', (tester) async {
    final controller = TextEditingController(text: 'hello world');
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      wrap(FluentTextBox(controller: controller)),
    );

    final boxCenter = tester.getCenter(find.byType(FluentTextBox));
    await tester.tapAt(boxCenter, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();

    expect(find.text('全选'), findsOneWidget);
    await tester.tap(find.text('全选'));
    await tester.pumpAndSettle();
    expect(controller.selection.start, 0);
    expect(controller.selection.end, 'hello world'.length);
  });

  testWidgets('支持多行编辑', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      wrap(FluentTextBox(controller: controller, maxLines: 4, expand: true)),
    );
    await tester.enterText(find.byType(EditableText), 'line1\nline2');
    await tester.pump();
    expect(controller.text, 'line1\nline2');
  });
}
