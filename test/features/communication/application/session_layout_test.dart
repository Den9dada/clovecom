import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/application/session_layout.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:clovecom_core/shared/transport/connection_definition.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SessionLayout 递归最小尺寸与 1:1 比例几何求解', () {
    test('三窗格同向嵌套拆分 H(A, H(B, C)) 正确汇总子树最小宽度并防止父分割条压碎子窗格', () {
      final a = SessionGroup(['a']);
      final b = SessionGroup(['b']);
      final c = SessionGroup(['c']);
      final rightSub = SessionSplit(b, c, horizontal: true, ratio: 0.5);
      final root = SessionSplit(a, rightSub, horizontal: true, ratio: 0.5);

      const minW = SessionLayout.minPaneWidth; // 360
      const div = SessionLayout.dividerThickness; // 6
      expect(rightSub.minExtent(horizontal: true), minW * 2 + div);
      expect(root.minExtent(horizontal: true), minW * 3 + div * 2);
      // 垂直方向是并联，仍取单窗格最小高度
      expect(root.minExtent(horizontal: false), SessionLayout.minPaneHeight);

      // 总可用宽度 1400px（已扣父分隔条）：左子树至少 360px，右子树至少 726px
      final bounds = root.ratioBoundsFor(1400);
      expect(bounds.minRatio, closeTo(360 / 1400, 1e-6));
      expect(bounds.maxRatio, closeTo(1 - 726 / 1400, 1e-6));

      // 极端向右拖动 +900px 也不得击穿右子树 726px 下限
      final clamped = root.applyResizeDelta(1400, 900, currentRatio: 0.4);
      expect(clamped, closeTo(bounds.maxRatio, 1e-6));
      expect(1400 * (1 - clamped), greaterThanOrEqualTo(726 - 1e-6));

      // 中间安全区 1:1 紧跟像素位移
      final moved = root.applyResizeDelta(1400, 140, currentRatio: 0.3);
      expect(moved, closeTo(0.4, 1e-6));
    });

    test('主窗口窄于整棵树总最小宽度时按子树权重柔性降级而不死锁', () {
      final root = SessionSplit(
        SessionGroup(['a']),
        SessionSplit(
          SessionGroup(['b']),
          SessionGroup(['c']),
          horizontal: true,
        ),
        horizontal: true,
      );
      // 可用仅 600px < 1086px
      final bounds = root.ratioBoundsFor(600);
      expect(bounds.minRatio, greaterThanOrEqualTo(0.1));
      expect(bounds.maxRatio, lessThanOrEqualTo(0.9));
      expect(bounds.minRatio, lessThan(bounds.maxRatio));
      // 理想权重约为 360 / (360 + 726) ≈ 0.331
      final clamped = root.clampedRatioFor(600, candidate: 0.9);
      expect(clamped, closeTo(bounds.maxRatio, 1e-6));
    });

    test('SessionLayout.fromJson 拒绝畸形输入并钳位越界比例', () {
      expect(
        () => SessionLayout.fromJson({
          'tabs': [123],
        }),
        throwsFormatException,
      );
      expect(
        () => SessionLayout.fromJson({
          'first': {
            'tabs': ['a'],
          },
        }),
        throwsFormatException,
      );
      expect(
        () => SessionLayout.fromJson({
          'tabs': ['a'],
        }, 65),
        throwsFormatException,
      );

      final parsed =
          SessionLayout.fromJson({
                'horizontal': true,
                'ratio': 99.0,
                'first': {
                  'tabs': ['a'],
                  'active': 'a',
                },
                'second': {
                  'tabs': ['b'],
                  'active': 'b',
                },
              })!
              as SessionSplit;
      expect(parsed.ratio, 0.9);
    });

    test('SessionWorkspaceLayout 持久化侧边栏权重并兼容旧配置', () {
      final legacy = SessionWorkspaceLayout.fromJson({
        'sidebarWidth': 280,
        'sidebarExpanded': true,
      });
      expect(legacy.sidebarWidth, 280);
      expect(legacy.sidebarWeights, isEmpty);

      final withWeights = legacy.copyWith(sidebarWeights: [0.35, 0.65]);
      final restored = SessionWorkspaceLayout.fromJson(withWeights.toJson());
      expect(restored.sidebarWeights, [0.35, 0.65]);
    });
  });

  group('CommunicationSessions 焦点同步强不变量', () {
    test('open / move / merge / close / cycleInActiveGroup 全程保持 activeSession 与 activeGroup 同步', () async {
      final runtime = CommunicationRuntime();
      final sessions = CommunicationSessions(
        runtime: runtime,
        defaults: DisplayConfig.new,
      );
      addTearDown(() async {
        sessions.dispose();
        await runtime.dispose();
      });

      for (final id in ['a', 'b', 'c']) {
        runtime.addConnection(
          ConnectionDefinition.forSerial(
            id: id,
            name: id.toUpperCase(),
            params: SerialInterfaceParams(serialPort: 'COM_$id'),
          ),
        );
      }

      final g0 = sessions.layout.groups.first;
      sessions.open('a', g0);
      final opened = sessions['a'];
      await sessions.ready;
      expect(sessions['a'], same(opened));
      expect(sessions.activeSession?.id, 'a');
      expect(sessions.activeGroup, same(g0));

      sessions.open('b', g0);
      expect(sessions.activeSession?.id, 'b');

      // Ctrl+Tab 在当前聚焦组内循环切换
      expect(sessions.cycleInActiveGroup(), isTrue);
      expect(sessions.activeSession?.id, 'a');
      expect(sessions.cycleInActiveGroup(reverse: true), isTrue);
      expect(sessions.activeSession?.id, 'b');

      // 拆分 b 到右侧新组：焦点必须立即跟随到 b 所在的新组
      sessions.move('b', g0, SessionDrop.right);
      expect(sessions.layout.groups.length, 2);
      expect(sessions.activeSession?.id, 'b');
      expect(sessions.activeGroup?.tabs, ['b']);

      // 合并右侧组回左侧组：焦点保持在 b 且回到合并后的唯一组
      final rightGroup = sessions.activeGroup!;
      sessions.merge(rightGroup);
      expect(sessions.layout.groups.length, 1);
      expect(sessions.activeSession?.id, 'b');
      expect(sessions.activeGroup?.tabs, ['a', 'b']);

      // 关闭当前活跃标签 b：焦点回退到剩余的 a
      await sessions.close('b');
      expect(sessions.activeSession?.id, 'a');
    });
  });
}
