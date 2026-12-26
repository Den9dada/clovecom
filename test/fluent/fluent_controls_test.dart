import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child) => FluentApp(
    home: Center(child: child),
  );

  testWidgets('FluentButton 渲染各变体并在 busy 时拦截点击', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      wrap(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FluentButton(
              label: '主操作',
              variant: FluentButtonVariant.accent,
              onPressed: () => tapped++,
            ),
            FluentButton(
              label: '处理中',
              busy: true,
              onPressed: () => tapped++,
            ),
          ],
        ),
      ),
    );

    await tester.tap(find.text('主操作'));
    await tester.pump();
    expect(tapped, 1);

    await tester.tap(find.text('处理中'));
    await tester.pump();
    expect(tapped, 1);
    expect(find.byType(FluentProgressRing), findsOneWidget);
  });

  testWidgets('FluentCheckbox、FluentToggleSwitch、FluentRadioChoice 状态切换', (
    tester,
  ) async {
    bool? checked = false;
    var toggled = false;
    var radioIndex = 0;

    await tester.pumpWidget(
      wrap(
        StatefulBuilder(
          builder: (context, setState) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FluentCheckbox(
                value: checked,
                label: '启用校验',
                onChanged: (v) => setState(() => checked = v),
              ),
              FluentToggleSwitch(
                value: toggled,
                label: '自动重连',
                onChanged: (v) => setState(() => toggled = v),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FluentRadioChoice(
                    label: 'HEX',
                    selected: radioIndex == 0,
                    onTap: () => setState(() => radioIndex = 0),
                  ),
                  FluentRadioChoice(
                    label: 'ASCII',
                    selected: radioIndex == 1,
                    onTap: () => setState(() => radioIndex = 1),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('启用校验'));
    await tester.tap(find.text('自动重连'));
    await tester.tap(find.text('ASCII'));
    await tester.pumpAndSettle();

    expect(checked, isTrue);
    expect(toggled, isTrue);
    expect(radioIndex, 1);
  });

  testWidgets('FluentSlider 支持拖拽与键盘微调', (tester) async {
    double value = 0.5;
    await tester.pumpWidget(
      wrap(
        SizedBox(
          width: 220,
          child: StatefulBuilder(
            builder: (context, setState) => FluentSlider(
              value: value,
              onChanged: (v) => setState(() => value = v),
            ),
          ),
        ),
      ),
    );

    final rect = tester.getRect(find.byType(FluentSlider));
    await tester.tapAt(Offset(rect.left + rect.width * 0.9, rect.center.dy));
    await tester.pump();
    expect(value, greaterThan(0.75));

    final before = value;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(value, lessThan(before));
  });

  testWidgets('FluentDialog busy 阻止关闭且 FluentDialogAction 保留错误', (
    tester,
  ) async {
    final action = FluentDialogAction();
    addTearDown(action.dispose);

    final ok = await action.run(() async {
      throw StateError('端口被占用');
    });
    expect(ok, isFalse);
    expect(action.error, contains('端口被占用'));

    await tester.pumpWidget(
      wrap(
        Builder(
          builder: (context) => FluentButton(
            label: '打开对话框',
            onPressed: () => showFluentDialog<void>(
              context: context,
              builder: (_) => const FluentDialog(
                title: Text('导出确认'),
                busy: true,
                error: '写入失败',
                content: Text('正在导出...'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开对话框'));
    await tester.pumpAndSettle();
    expect(find.text('导出确认'), findsOneWidget);
    expect(find.text('写入失败'), findsOneWidget);

    final popScope = tester.widget<PopScope>(find.byType(PopScope));
    expect(popScope.canPop, isFalse);
  });

  testWidgets('FluentComboBox 打开并选择选项', (tester) async {
    int selected = 9600;
    await tester.pumpWidget(
      wrap(
        StatefulBuilder(
          builder: (context, setState) => FluentComboBox<int>(
            value: selected,
            items: const [
              FluentComboItem(value: 9600, label: '9600'),
              FluentComboItem(value: 115200, label: '115200'),
            ],
            onChanged: (v) => setState(() => selected = v),
          ),
        ),
      ),
    );

    await tester.tap(find.text('9600'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('115200'));
    await tester.pumpAndSettle();
    expect(selected, 115200);
  });

  testWidgets('FluentMenuButton 支持嵌套子菜单悬停展开与点击回调', (tester) async {
    String? picked;
    await tester.pumpWidget(
      wrap(
        FluentMenuButton<String>(
          entries: const [
            FluentMenuSubmenu(
              label: '明暗模式',
              children: [
                FluentMenuItem(value: 'dark', label: '深色'),
              ],
            ),
          ],
          onSelected: (v) => picked = v,
          child: const Text('外观'),
        ),
      ),
    );

    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(tester.getCenter(find.text('明暗模式')));
    await tester.pumpAndSettle();

    expect(find.text('深色'), findsOneWidget);
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(picked, 'dark');
  });

  testWidgets('FluentToastHost 去重、剥离前缀与单击关闭', (tester) async {
    await tester.pumpWidget(wrap(const SizedBox.shrink()));
    showFluentToast('Bad state: 连接已断开', kind: FluentToastKind.error);
    showFluentToast('连接已断开', kind: FluentToastKind.error);
    await tester.pump(const Duration(milliseconds: 220));

    expect(find.text('连接已断开'), findsOneWidget);

    await tester.tap(find.text('连接已断开'));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('连接已断开'), findsNothing);
  });

  testWidgets('FluentListItem、FluentSubTabBar、FluentExpander 与 FluentTooltip', (
    tester,
  ) async {
    var tabId = 'a';
    await tester.pumpWidget(
      wrap(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatefulBuilder(
              builder: (context, setState) => FluentSubTabBar(
                items: const [
                  FluentSubTabItem(id: 'a', label: '串口'),
                  FluentSubTabItem(id: 'b', label: '网络'),
                ],
                selectedId: tabId,
                onSelected: (id) => setState(() => tabId = id),
              ),
            ),
            FluentListItem(
              selected: true,
              onTap: () {},
              child: const Text('COM9'),
            ),
            const FluentExpander(
              header: Text('高级选项'),
              child: Text('折叠内容'),
            ),
            const FluentTooltip(
              message: '提示说明',
              child: Text('悬停目标'),
            ),
          ],
        ),
      ),
    );

    await tester.tap(find.text('网络'));
    await tester.pump();
    expect(tabId, 'b');

    await tester.tap(find.text('高级选项'));
    await tester.pumpAndSettle();
    expect(find.text('折叠内容'), findsOneWidget);
  });

  testWidgets('FluentMenuButton 自定义 child 具备悬停、按下与展开叠加样式', (tester) async {
    final tokens = FluentThemeData.fallbackLight.tokens;
    await tester.pumpWidget(
      wrap(
        const FluentMenuButton<String>(
          tooltip: '检测更新',
          entries: [FluentMenuItem(value: 'check', label: '立即检查')],
          child: SizedBox(width: 28, height: 28, child: Text('U')),
        ),
      ),
    );

    BoxDecoration overlayDecoration() {
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(FluentMenuButton<String>),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is DecoratedBox &&
                    w.position == DecorationPosition.foreground,
              ),
            )
            .first,
      );
      return box.decoration as BoxDecoration;
    }

    expect(overlayDecoration().color, const Color(0x00000000));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('U')));
    await tester.pump();
    expect(overlayDecoration().color, tokens.bgHover);

    final press = await tester.startGesture(
      tester.getCenter(find.text('U')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    expect(overlayDecoration().color, tokens.bgActive);

    await press.up();
    await tester.pumpAndSettle();
    expect(find.text('立即检查'), findsOneWidget);
    expect(overlayDecoration().color, tokens.bgActive);
  });

  testWidgets('FluentInteraction 在 canRequestFocus: false 时仍响应悬停与选中态反馈', (
    tester,
  ) async {
    final tokens = FluentThemeData.fallbackLight.tokens;
    await tester.pumpWidget(
      wrap(
        FluentInteraction(
          canRequestFocus: false,
          selected: true,
          onTap: () {},
          child: const SizedBox(width: 60, height: 28, child: Text('项')),
        ),
      ),
    );

    Color? surfaceColor() {
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(FluentInteraction),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      return switch (box.decoration) {
        FluentControlDecoration(:final color) => color,
        BoxDecoration(:final color) => color,
        _ => null,
      };
    }

    expect(surfaceColor(), tokens.accentSubtle);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('项')));
    await tester.pump();
    expect(surfaceColor(), isNot(equals(tokens.accentSubtle)));
  });

  testWidgets('FluentTogglePill 与 FluentComboBox 支持悬停和按下反馈', (tester) async {
    final tokens = FluentThemeData.fallbackLight.tokens;
    await tester.pumpWidget(
      wrap(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FluentTogglePill(
              label: 'HEX',
              selected: false,
              onTap: () {},
            ),
            const SizedBox(height: 8),
            FluentComboBox<int>(
              items: const [FluentComboItem(value: 1, label: '选项1')],
              value: 1,
              onChanged: (_) {},
            ),
          ],
        ),
      ),
    );

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);

    // FluentTogglePill hover -> pressed
    await mouse.moveTo(tester.getCenter(find.text('HEX')));
    await tester.pump();
    final pillHoverColor =
        (tester
                    .widget<Container>(
                      find
                          .descendant(
                            of: find.byType(FluentTogglePill),
                            matching: find.byType(Container),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration)
            .color;
    expect(pillHoverColor, tokens.bgHover);

    final pillPress = await tester.startGesture(
      tester.getCenter(find.text('HEX')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    final pillPressedColor =
        (tester
                    .widget<Container>(
                      find
                          .descendant(
                            of: find.byType(FluentTogglePill),
                            matching: find.byType(Container),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration)
            .color;
    expect(pillPressedColor, tokens.bgActive);
    await pillPress.up();
    await tester.pump();

    // FluentComboBox hover -> pressed
    await mouse.moveTo(tester.getCenter(find.text('选项1')));
    await tester.pump();
    final comboHoverColor =
        (tester
                    .widget<Container>(
                      find
                          .descendant(
                            of: find.byType(FluentComboBox<int>),
                            matching: find.byType(Container),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration)
            .color;
    expect(comboHoverColor, tokens.controlFillSecondary);

    final comboPress = await tester.startGesture(
      tester.getCenter(find.text('选项1')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    final comboPressedColor =
        (tester
                    .widget<Container>(
                      find
                          .descendant(
                            of: find.byType(FluentComboBox<int>),
                            matching: find.byType(Container),
                          )
                          .first,
                    )
                    .decoration
                as BoxDecoration)
            .color;
    expect(comboPressedColor, tokens.controlFillTertiary);
    await comboPress.up();
    await tester.pumpAndSettle();
  });

  testWidgets('FluentComboBox 与 FluentMenuButton 再次点击触发区应收回浮层而非重新弹出', (
    tester,
  ) async {
    int selected = 1;
    await tester.pumpWidget(
      wrap(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 180,
              child: FluentComboBox<int>(
                value: selected,
                items: const [
                  FluentComboItem(value: 1, label: '串口 COM1'),
                  FluentComboItem(value: 2, label: '串口 COM2'),
                ],
                onChanged: (v) => selected = v,
              ),
            ),
            const SizedBox(width: 16),
            FluentMenuButton<String>(
              entries: const [
                FluentMenuItem(value: 'a', label: '菜单项A'),
                FluentMenuItem(value: 'b', label: '菜单项B'),
              ],
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Text('更多操作'),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. FluentComboBox：首次点击弹出，再次点击原位置收回
    final comboCenter = tester.getCenter(find.byType(FluentComboBox<int>));
    await tester.tapAt(comboCenter);
    await tester.pumpAndSettle();
    expect(find.text('串口 COM2'), findsOneWidget);

    await tester.tapAt(comboCenter);
    await tester.pumpAndSettle();
    expect(find.text('串口 COM2'), findsNothing);

    // 2. FluentMenuButton：首次点击弹出，再次点击原位置收回
    final menuCenter = tester.getCenter(find.text('更多操作'));
    await tester.tapAt(menuCenter);
    await tester.pumpAndSettle();
    expect(find.text('菜单项A'), findsOneWidget);

    await tester.tapAt(menuCenter);
    await tester.pumpAndSettle();
    expect(find.text('菜单项A'), findsNothing);
  });

  testWidgets('FluentComboBox 宽度足够时对齐选择框，不足时自动适度拓宽完整显示内容', (
    tester,
  ) async {
    int wideVal = 1;
    int narrowVal = 1;
    await tester.pumpWidget(
      wrap(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 240,
              child: FluentComboBox<int>(
                key: const ValueKey('wide-combo'),
                expand: true,
                value: wideVal,
                items: const [
                  FluentComboItem(value: 1, label: '短项A'),
                  FluentComboItem(value: 2, label: '短项B'),
                ],
                onChanged: (v) => wideVal = v,
              ),
            ),
            const SizedBox(width: 24),
            SizedBox(
              width: 80,
              child: FluentComboBox<int>(
                key: const ValueKey('narrow-combo'),
                expand: true,
                value: narrowVal,
                items: const [
                  FluentComboItem(value: 1, label: '文本(T)'),
                  FluentComboItem(value: 2, label: '比较长的下拉选项名称完整展示'),
                ],
                onChanged: (v) => narrowVal = v,
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. 选择框 240px 足以容纳短选项 -> 下拉列表宽度严格对齐 240px
    final wideBox = tester.getRect(find.byKey(const ValueKey('wide-combo')));
    await tester.tapAt(wideBox.center);
    await tester.pumpAndSettle();
    final wideItemRect = tester.getRect(
      find.ancestor(
        of: find.text('短项B'),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    // 面板含左右各 4px padding（DecoratedBox 边框绘制不占布局宽），因此面板总宽 == wideBox.width
    expect(wideItemRect.width + 8, closeTo(wideBox.width, 0.5));
    await tester.tapAt(wideBox.center);
    await tester.pumpAndSettle();

    // 2. 选择框 80px 不足以容纳长选项 -> 下拉列表自动拓宽至大于 80px
    final narrowBox = tester.getRect(
      find.byKey(const ValueKey('narrow-combo')),
    );
    await tester.tapAt(narrowBox.center);
    await tester.pumpAndSettle();
    final narrowItemRect = tester.getRect(
      find.ancestor(
        of: find.text('比较长的下拉选项名称完整展示'),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    expect(narrowItemRect.width, greaterThan(narrowBox.width + 40));
  });

  testWidgets('FluentMenuEditableItem 支持就地编辑、校验错误提示且提交后不退出菜单', (
    tester,
  ) async {
    var gapMs = 20;
    await tester.pumpWidget(
      wrap(
        FluentMenuButton<void>(
          key: const ValueKey('editable-menu-trigger'),
          entriesBuilder: () => [
            FluentMenuItem<void>(
              label: '超时断帧 (${gapMs}ms)',
              closeOnActivate: false,
              onTap: () {},
            ),
            FluentMenuEditableItem<void>(
              key: const ValueKey('editable-row'),
              inputKey: const ValueKey('editable-input'),
              submitKey: const ValueKey('editable-submit'),
              label: '超时时间',
              value: '$gapMs',
              suffix: 'ms',
              onSubmit: (raw) {
                final parsed = int.tryParse(raw);
                if (parsed == null || parsed < 1 || parsed > 5000) {
                  return '请输入 1 ~ 5000 之间的整数';
                }
                gapMs = parsed;
                return null;
              },
            ),
          ],
          child: const Text('打开菜单'),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('editable-menu-trigger')));
    await tester.pumpAndSettle();
    expect(find.text('超时断帧 (20ms)'), findsOneWidget);

    // 1. 输入非法值，就地报错且不关闭菜单
    await tester.enterText(find.byKey(const ValueKey('editable-input')), '0');
    await tester.tap(find.byKey(const ValueKey('editable-submit')));
    await tester.pump();
    expect(find.text('请输入 1 ~ 5000 之间的整数'), findsOneWidget);
    expect(find.byKey(const ValueKey('editable-row')), findsOneWidget);
    expect(gapMs, 20);

    // 2. 输入合法值并提交，原地更新菜单项文本且菜单保持打开
    await tester.enterText(find.byKey(const ValueKey('editable-input')), '150');
    await tester.tap(find.byKey(const ValueKey('editable-submit')));
    await tester.pump();
    expect(gapMs, 150);
    expect(find.text('请输入 1 ~ 5000 之间的整数'), findsNothing);
    expect(find.text('超时断帧 (150ms)'), findsOneWidget);
    expect(find.byKey(const ValueKey('editable-row')), findsOneWidget);
  });
}
