import 'package:clovecom/features/communication/application/session_traffic_stats.dart';
import 'package:clovecom/features/communication/application/traffic_chart_viewport_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TrafficChartViewportController', () {
    test('稳定秒裁剪排除当前未完成秒，且支持锚点缩放与拖拽平移', () {
      var nowSec = 1000;
      final stats = SessionTrafficStats();
      for (var s = 900; s <= 1000; s++) {
        stats.recordRx(
          1024,
          DateTime.fromMillisecondsSinceEpoch(s * 1000),
        );
      }

      final ctrl = TrafficChartViewportController(
        clock: () => DateTime.fromMillisecondsSinceEpoch(nowSec * 1000),
      );
      ctrl.sync(stats, force: true);

      // 最新完整结算秒应为 999（排除正在累加的 1000）
      expect(ctrl.latestSettledSec(stats), 999);
      expect(ctrl.viewEndSec, 999.0);
      expect(ctrl.viewStartSec, 900.0);
      expect(ctrl.followLatest, isTrue);

      // 滚轮放大后自动锁定观察窗口（不再强制跟底）
      final zoomed = ctrl.zoomX(
        -240,
        anchorRatio: 0.5,
        stats: stats,
      );
      expect(zoomed, isTrue);
      expect(ctrl.followLatest, isFalse);
      expect(ctrl.viewEndSec - ctrl.viewStartSec, lessThan(99.0));

      // 向左拖拽平移时间窗
      final prevStart = ctrl.viewStartSec;
      final panned = ctrl.panByPixels(60, stats);
      expect(panned, isTrue);
      expect(ctrl.viewStartSec, lessThan(prevStart));

      // 纵轴手动缩放关闭 autoScaleY
      expect(ctrl.zoomY(-120), isTrue);
      expect(ctrl.autoScaleY, isFalse);

      // 回到最新恢复跟底
      ctrl.returnToLatest(stats);
      expect(ctrl.followLatest, isTrue);
      expect(ctrl.viewEndSec, 999.0);
    });
  });
}
