import 'package:clovecom/shared/fluent/platform/windows_backdrop.dart';
import 'package:clovecom/shared/platform/windows_frame_binding.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('仅原生适配器明确报告软件渲染时启用限帧', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const channel = MethodChannel('clovecom/window_backdrop');
    final messenger = tester.binding.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final controller = WindowsBackdropController();
    addTearDown(controller.dispose);
    for (final value in [null, true, false, true, null]) {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'queryCapabilities');
        return {'softwareRendering': ?value};
      });
      await controller.initialize();
      expect(controller.softwareRendering, value == true);
    }
  });

  testWidgets('连续输入合并帧请求，末次刷新不丢，静止后立即响应', (tester) async {
    final clock = tester.binding.clock;
    final start = clock.now();
    var count = 0;
    final limiter = FrameRequestLimiter(
      () => clock.now().difference(start),
      () => count++,
    );
    limiter.request();
    expect(count, 1);
    for (var i = 0; i < 100; i++) {
      limiter.request();
    }
    await tester.pump(const Duration(milliseconds: 30));
    expect(count, 1);
    await tester.pump(const Duration(milliseconds: 5));
    expect(count, 2);
    await tester.pump(const Duration(seconds: 1));
    expect(count, 2);
    limiter.request();
    expect(count, 3);
  });

  testWidgets('持续一秒的高频帧请求不会让软件渲染满速绘制或持续推迟刷新', (tester) async {
    final clock = tester.binding.clock;
    final start = clock.now();
    var count = 0;
    final limiter = FrameRequestLimiter(
      () => clock.now().difference(start),
      () => count++,
    );
    for (var i = 0; i < 250; i++) {
      limiter.request();
      await tester.pump(const Duration(milliseconds: 4));
    }
    expect(count, inInclusiveRange(29, 31));
    await tester.pump(const Duration(milliseconds: 40));
    expect(count, inInclusiveRange(30, 32));
  });

  testWidgets('定时器小幅迟到时维持原节奏，长时间阻塞后不补帧', (tester) async {
    var now = const Duration(milliseconds: 5);
    final submitted = <Duration>[];
    final limiter = FrameRequestLimiter(() => now, () => submitted.add(now));
    limiter.request();
    limiter.request();
    // 第一轮定时器比原定的 38.334 ms 晚约 5 ms。
    now = const Duration(milliseconds: 43);
    await tester.pump(const Duration(milliseconds: 34));
    expect(submitted, hasLength(2));
    limiter.request();
    now = const Duration(milliseconds: 72);
    await tester.pump(const Duration(milliseconds: 29));
    expect(submitted, hasLength(3));

    // 下一轮被阻塞了几百毫秒，迟到的请求只提交一次。
    limiter.request();
    now = const Duration(milliseconds: 500);
    await tester.pump(const Duration(milliseconds: 428));
    limiter.request();
    expect(submitted, hasLength(4));
    now = const Duration(milliseconds: 531);
    await tester.pump(const Duration(milliseconds: 31));
    expect(submitted, hasLength(4));
    now = const Duration(milliseconds: 534);
    await tester.pump(const Duration(milliseconds: 3));
    expect(submitted, hasLength(5));
  });
}
