import 'dart:async';
import 'dart:typed_data';

import 'package:clovecom/features/communication/application/rtt_blur_release_coordinator.dart';
import 'package:clovecom_core/clovecom_core.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTransport implements CommunicationTransport {
  final _incoming = StreamController<TransportInput>.broadcast();
  final _states = StreamController<CommunicationTransportState>.broadcast();
  bool closed = false;

  @override
  CommunicationTransportState get state =>
      CommunicationTransportState(writable: !closed, closed: closed);

  @override
  Stream<TransportInput> get incoming => _incoming.stream;

  @override
  Stream<CommunicationTransportState> get states => _states.stream;

  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) async =>
      SerialWriteResult.success(bytes.length);

  @override
  Future<void> close() async {
    closed = true;
    await _incoming.close();
    await _states.close();
  }
}

void main() {
  test('RttBlurReleaseCoordinator 仅在失焦时释放勾选的 probe-rs 连接并在回焦后自动重连', () async {
    var openCount = 0;
    final runtime = CommunicationRuntime(
      transportFactory: (_) async {
        openCount++;
        return _FakeTransport();
      },
    );
    addTearDown(runtime.dispose);

    runtime.addConnection(
      ConnectionDefinition.forRtt(
        id: 'probers-on',
        name: 'probe-rs 失焦释放',
        params: const RttInterfaceParams(
          backend: RttBackendKind.probeRs,
          probeSerial: '0d28:0204:1001',
          targetDevice: 'GD32F330CB',
          releaseProbeOnBlur: true,
        ),
      ),
      persist: false,
    );
    runtime.addConnection(
      ConnectionDefinition.forRtt(
        id: 'probers-off',
        name: 'probe-rs 不释放',
        params: const RttInterfaceParams(
          backend: RttBackendKind.probeRs,
          probeSerial: '0d28:0204:1002',
          targetDevice: 'GD32F330CB',
          releaseProbeOnBlur: false,
        ),
      ),
      persist: false,
    );
    runtime.addConnection(
      ConnectionDefinition.forRtt(
        id: 'jlink-on',
        name: 'J-Link 不受失焦释放影响',
        params: const RttInterfaceParams(
          backend: RttBackendKind.jlinkDll,
          probeSerial: '80102491',
          targetDevice: 'GD32F330CB',
          releaseProbeOnBlur: true,
        ),
      ),
      persist: false,
    );

    await runtime.openConnection('probers-on');
    await runtime.openConnection('probers-off');
    await runtime.openConnection('jlink-on');
    expect(openCount, 3);

    final coordinator = RttBlurReleaseCoordinator();

    // 1. 抑制期间（如自身弹出烧录文件选择框）失焦不释放
    await RttBlurReleaseCoordinator.suppressDuring(() async {
      await coordinator.onWindowBlur(runtime);
    });
    expect(runtime.connection('probers-on').connected, isTrue);
    expect(coordinator.suspendedCount, 0);

    // 2. 正常失焦：仅释放 probers-on
    await coordinator.onWindowBlur(runtime);
    expect(runtime.connection('probers-on').completelyClosed, isTrue);
    expect(runtime.connection('probers-off').connected, isTrue);
    expect(runtime.connection('jlink-on').connected, isTrue);
    expect(coordinator.suspendedCount, 1);

    // 3. 窗口重新获得焦点：自动重连 probers-on
    await coordinator.onWindowFocus(runtime);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(runtime.connection('probers-on').connected, isTrue);
    expect(openCount, 4);
    expect(coordinator.suspendedCount, 0);
  });
}
