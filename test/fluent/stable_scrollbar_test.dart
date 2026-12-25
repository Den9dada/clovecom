import 'package:clovecom/shared/fluent/fluent.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StableScrollbarThumbModel 滑块稳定性深模块', () {
    test('变高列表估算抖动时通过死区与低通阻尼消除忽长忽短', () {
      final model = StableScrollbarThumbModel();

      // 初始：轨道 400px，比例 0.5 -> 200px
      final initial = model.resolveThumbLength(
        trackLength: 400,
        rawRatio: 0.5,
      );
      expect(initial, 200.0);

      // 微小抖动（±1px，在 1.5px 死区内）完全抑制，纹丝不动
      expect(
        model.resolveThumbLength(trackLength: 400, rawRatio: 201.0 / 400.0),
        200.0,
      );
      expect(
        model.resolveThumbLength(trackLength: 400, rawRatio: 199.0 / 400.0),
        200.0,
      );

      // 滚过长报文导致估算比例骤降至 0.1（目标 40px）：单步变化受 maxStepPx=8px 限制，绝不瞬间暴跌
      final afterSpike = model.resolveThumbLength(
        trackLength: 400,
        rawRatio: 0.1,
      );
      expect(afterSpike, closeTo(192.0, 0.01));

      // 紧接着估算反弹回 0.5：仍平缓过渡，不剧烈抽搐
      final afterRebound = model.resolveThumbLength(
        trackLength: 400,
        rawRatio: 0.5,
      );
      expect(afterRebound, greaterThan(192.0));
      expect(afterRebound, lessThanOrEqualTo(200.0));
    });

    test('拖拽期间严格锁定滑块长度，释放后恢复平滑收敛', () {
      final model = StableScrollbarThumbModel();
      final start = model.resolveThumbLength(trackLength: 500, rawRatio: 0.25);
      expect(start, 125.0);

      model.beginDrag();
      // 模拟高频日志涌入导致比例暴跌 5 倍：拖拽期间滑块长度纹丝不动
      expect(
        model.resolveThumbLength(trackLength: 500, rawRatio: 0.05),
        125.0,
      );
      expect(
        model.resolveThumbLength(trackLength: 500, rawRatio: 0.8),
        125.0,
      );

      model.endDrag();
      final afterRelease = model.resolveThumbLength(
        trackLength: 500,
        rawRatio: 0.05,
      );
      expect(afterRelease, lessThan(125.0));
      expect(afterRelease, greaterThanOrEqualTo(117.0));
    });

    test('大数据量下保底 32px 最小滑块高度，窗口缩放时立即对齐', () {
      final model = StableScrollbarThumbModel();
      expect(
        model.resolveThumbLength(trackLength: 600, rawRatio: 0.0001),
        32.0,
      );

      // 窗口高度缩放至 300px：立即对齐无滞后
      expect(
        model.resolveThumbLength(trackLength: 300, rawRatio: 0.5),
        150.0,
      );
    });

    test('stabilizeMetrics 保持滚动进度百分比准确同时稳定等效 maxScrollExtent', () {
      final model = StableScrollbarThumbModel();
      final m1 = FixedScrollMetrics(
        minScrollExtent: 0,
        maxScrollExtent: 1000,
        pixels: 500,
        viewportDimension: 500,
        axisDirection: AxisDirection.down,
        devicePixelRatio: 1.0,
      );
      final s1 = model.stabilizeMetrics(m1);
      expect(s1.pixels / s1.maxScrollExtent, closeTo(0.5, 0.001));

      // 模拟 SliverList 突然把 maxScrollExtent 估算暴涨到 5000，进度 60%
      model.beginDrag();
      final m2 = FixedScrollMetrics(
        minScrollExtent: 0,
        maxScrollExtent: 5000,
        pixels: 3000,
        viewportDimension: 500,
        axisDirection: AxisDirection.down,
        devicePixelRatio: 1.0,
      );
      final s2 = model.stabilizeMetrics(m2);
      // 拖拽期间等效跨度锁定与 s1 一致，进度准确映射为 60%
      expect(s2.maxScrollExtent, closeTo(s1.maxScrollExtent, 0.01));
      expect(s2.pixels / s2.maxScrollExtent, closeTo(0.6, 0.001));
    });
  });

  testWidgets('FluentScrollbar 防双层重影且不篡改外层 ScrollMetricsNotification', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final observedMaxExtents = <double>[];

    await tester.pumpWidget(
      FluentApp(
        title: 'Scrollbar Test',
        home: NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) {
            observedMaxExtents.add(n.metrics.maxScrollExtent);
            return false;
          },
          child: FluentScrollbar(
            controller: controller,
            thumbVisibility: true,
            child: ListView.builder(
              controller: controller,
              itemCount: 80,
              itemBuilder: (_, i) => SizedBox(
                height: (i % 5 == 0) ? 140 : 28,
                child: Text('row-$i'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // FluentApp 默认启用 FluentScrollBehavior，外层显式 FluentScrollbar 必须屏蔽内层重复套壳
    expect(find.byType(FluentScrollbar), findsOneWidget);
    controller.jumpTo(400);
    await tester.pumpAndSettle();
    expect(observedMaxExtents, isNotEmpty);
    expect(observedMaxExtents.last, controller.position.maxScrollExtent);
  });
}
