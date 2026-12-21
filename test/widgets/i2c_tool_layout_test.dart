import 'package:clovecom/features/ch34x/domain/i2c_register_map.dart';
import 'package:clovecom/features/ch34x/application/i2c_tool_viewmodel.dart';
import 'package:clovecom/features/ch34x/presentation/widgets/i2c_new_register_tab.dart';
import 'package:clovecom/features/ch34x/presentation/widgets/i2c_register_card.dart';
import 'package:clovecom/features/ch34x/presentation/widgets/i2c_register_list.dart';
import 'package:clovecom/features/ch34x/presentation/widgets/i2c_register_tab.dart';
import 'package:clovecom/features/ch34x/presentation/widgets/i2c_transform_tab.dart';
import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _RegisterViewModel extends I2cToolViewModel {
  @override
  final registerMap = I2cRegisterMap(
    filePath: '',
    chipConfig: const I2cChipConfig(moduleName: '布局测试'),
    registers: [
      I2cRegister(name: '寄存器甲', offset: 0x01),
      I2cRegister(name: '寄存器乙', offset: 0x02),
    ],
  );

  @override
  bool get hasMapLoaded => true;

  @override
  int? selectedRegisterIndex;

  @override
  void selectRegister(int index) {
    selectedRegisterIndex = index;
    notifyListeners();
  }
}

void main() {
  const narrow = Size(560, 320);

  Future<void> mount(
    WidgetTester tester,
    Widget tab, {
    I2cToolViewModel? viewModel,
    Size size = narrow,
  }) async {
    await tester.pumpWidget(
      FluentApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox.fromSize(
            size: size,
            child: viewModel == null
                ? tab
                : ChangeNotifierProvider.value(value: viewModel, child: tab),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('窄区选中寄存器后仍能切换列表中的其他寄存器', (tester) async {
    final vm = _RegisterViewModel();
    addTearDown(vm.dispose);
    await mount(tester, const I2cRegisterTab(), viewModel: vm);

    final list = find.byType(I2cRegisterList);
    final scroll = find.descendant(of: list, matching: find.byType(Scrollable));
    final first = find.descendant(of: list, matching: find.text('寄存器甲'));
    await tester.scrollUntilVisible(first, 56, scrollable: scroll);
    await tester.ensureVisible(first);
    await tester.pumpAndSettle();
    await tester.tap(first);
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      tester
          .widget<I2cRegisterCard>(find.byType(I2cRegisterCard))
          .register
          .name,
      '寄存器甲',
    );

    final second = find.descendant(of: list, matching: find.text('寄存器乙'));
    await tester.scrollUntilVisible(second, 36, scrollable: scroll);
    await tester.ensureVisible(second);
    await tester.pumpAndSettle();
    await tester.tap(second);
    await tester.pump(const Duration(milliseconds: 350));
    expect(
      tester
          .widget<I2cRegisterCard>(find.byType(I2cRegisterCard))
          .register
          .name,
      '寄存器乙',
    );
    expect(find.text('操作日志'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('新建寄存器在窄区可编辑，缩放后保留编辑内容', (tester) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const tab = I2cNewRegisterTab();
    await mount(tester, tab, size: const Size(480, 320));
    await tester.tap(find.text('添加寄存器'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('REG'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('寄存器编辑'), findsOneWidget);
    final editor = find.ancestor(
      of: find.text('寄存器编辑'),
      matching: find.byType(SingleChildScrollView),
    );
    final nameField = find
        .descendant(of: editor, matching: find.byType(FluentTextBox))
        .first;
    await tester.enterText(nameField, '正在编辑');
    await mount(tester, tab, size: const Size(1080, 640));
    expect(tester.widget<FluentTextBox>(nameField).controller?.text, '正在编辑');
    expect(tester.takeException(), isNull);
  });

  testWidgets('短窗收发页的分隔条可调整日志高度', (tester) async {
    final vm = I2cToolViewModel();
    addTearDown(vm.dispose);
    await mount(
      tester,
      const I2cTransformTab(),
      viewModel: vm,
      size: const Size(560, 270),
    );
    final log = find.ancestor(
      of: find.text('通信日志'),
      matching: find.byType(FluentCard),
    );
    final grip = find.byWidgetPredicate(
      (widget) =>
          widget is MouseRegion &&
          widget.cursor == SystemMouseCursors.resizeRow,
    );
    final height = tester.getSize(log).height;
    await tester.drag(grip, const Offset(0, 50));
    await tester.pumpAndSettle();
    expect(tester.getSize(log).height, lessThan(height));
    expect(tester.takeException(), isNull);
  });
}
