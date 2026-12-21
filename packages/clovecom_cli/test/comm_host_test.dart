import 'dart:async';
import 'dart:io';

import 'package:clovecom_cli/src/cli_context.dart';
import 'package:clovecom_cli/src/daemon/daemon_server.dart';
import 'package:clovecom_cli/src/output.dart';
import 'package:clovecom_cli/src/signal_guard.dart';
import 'package:clovecom_core/clovecom_core.dart';
import 'package:test/test.dart';

void main() {
  test('附着 GUI 时扫描仍只探测无头宿主，中断只关闭本命令的客户端', () async {
    final dir = await Directory.systemTemp.createTemp('comm-host-');
    addTearDown(() => dir.delete(recursive: true));
    final runtime = CommunicationRuntime();
    final library = ProtocolLibrary();
    addTearDown(runtime.dispose);
    addTearDown(library.dispose);
    final gui = CommRpcServer.forGui(
      dataDir: dir,
      runtime: runtime,
      protocolLibrary: library,
    );
    await gui.start();
    addTearDown(gui.shutdown);
    final signals = SignalGuard();
    addTearDown(signals.dispose);
    final ctx = CliContext(
      output: CliOutput(),
      signals: signals,
      dataDirOverride: dir.path,
      attachGui: true,
    );
    addTearDown(ctx.dispose);
    expect(await ctx.tryConnectExistingDaemon(), isNull);
    final daemon = ClovecomDaemonServer(dataDir: dir);
    await daemon.start();
    addTearDown(daemon.shutdown);
    final attached = (await ctx.tryConnectCommHost())!;
    final scanned = (await ctx.tryConnectExistingDaemon())!;
    expect((await attached.status('test')).mode, 'gui');
    expect((await scanned.status('test')).mode, 'daemon');
    await signals.cancel();
    await expectLater(attached.status('test'), throwsStateError);
    await expectLater(scanned.status('test'), throwsStateError);
    final next = CliContext(
      output: CliOutput(),
      signals: SignalGuard(),
      dataDirOverride: dir.path,
      attachGui: true,
    );
    addTearDown(next.signals.dispose);
    addTearDown(next.dispose);
    final reopened = (await next.tryConnectCommHost())!;
    expect((await reopened.status('test')).mode, 'gui');
    await next.dispose();
    await expectLater(reopened.status('test'), throwsStateError);
  });

  test('命令释放期间仍按逆序执行全部中断清理且只清理一次', () async {
    final signals = SignalGuard();
    final gate = Completer<void>();
    final calls = <int>[];
    signals.registerCleanup(() async {
      calls.add(1);
    });
    signals.registerCleanup(() async {
      await gate.future;
      calls.add(2);
    });
    final pending = signals.cancel();
    await signals.dispose();
    gate.complete();
    await pending;
    await signals.cancel();
    expect(calls, [2, 1]);
  });
}
