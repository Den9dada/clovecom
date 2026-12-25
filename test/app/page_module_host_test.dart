import 'package:clovecom/shared/workbench/page_module_host.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('未访问页模块冷启动时不构建，首次切入后构建并保持状态', (tester) async {
    final builds = <int, int>{};
    var active = 0;

    Widget buildHost(StateSetter setState) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: PageModuleHost(
          activeIndex: active,
          itemCount: 3,
          itemKeyBuilder: (i) => ValueKey('page-$i'),
          itemBuilder: (_, i) {
            builds[i] = (builds[i] ?? 0) + 1;
            return Text('page-$i');
          },
        ),
      );
    }

    late StateSetter hostSetState;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          hostSetState = setState;
          return buildHost(setState);
        },
      ),
    );

    // 仅第 0 页构建，第 1、2 页未访问为 0 构建
    expect(builds[0], 1);
    expect(builds[1], isNull);
    expect(builds[2], isNull);

    // 切到第 2 页：第 2 页首次构建，第 1 页仍未构建
    hostSetState(() => active = 2);
    await tester.pump();
    expect(builds[1], isNull);
    expect(builds[2], 1);

    // 切回第 0 页：第 2 页保持挂载状态（IndexedStack 置于 Offstage）
    hostSetState(() => active = 0);
    await tester.pump();
    expect(find.byKey(const ValueKey('page-2'), skipOffstage: false), findsOneWidget);
  });

  testWidgets('evictWhenIdle 策略在切出超过宽限期后卸载子树，切回时重建', (tester) async {
    var page1Mounts = 0;
    var page1Disposes = 0;
    var active = 0;

    late StateSetter hostSetState;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: StatefulBuilder(
          builder: (context, setState) {
            hostSetState = setState;
            return PageModuleHost(
              activeIndex: active,
              itemCount: 2,
              idleEvictDelay: const Duration(seconds: 5),
              retentionPolicyBuilder: (i) => i == 1
                  ? PageRetentionPolicy.evictWhenIdle
                  : PageRetentionPolicy.alwaysMounted,
              itemBuilder: (_, i) => i == 0
                  ? const Text('home')
                  : _LifecycleProbe(
                      onMount: () => page1Mounts++,
                      onDispose: () => page1Disposes++,
                    ),
            );
          },
        ),
      ),
    );

    expect(page1Mounts, 0);
    hostSetState(() => active = 1);
    await tester.pump();
    expect(page1Mounts, 1);
    expect(page1Disposes, 0);

    // 切回第 0 页，先 pump 一帧启动闲置计时器，3 秒时未超时不释放
    hostSetState(() => active = 0);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(page1Disposes, 0);

    // 再过 3 秒（累计 6 秒 > 5 秒宽限期）卸载释放
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(page1Disposes, 1);

    // 再次切回时按需重建
    hostSetState(() => active = 1);
    await tester.pump();
    expect(page1Mounts, 2);
  });
}

class _LifecycleProbe extends StatefulWidget {
  const _LifecycleProbe({required this.onMount, required this.onDispose});

  final VoidCallback onMount;
  final VoidCallback onDispose;

  @override
  State<_LifecycleProbe> createState() => _LifecycleProbeState();
}

class _LifecycleProbeState extends State<_LifecycleProbe> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Text('probe');
}
