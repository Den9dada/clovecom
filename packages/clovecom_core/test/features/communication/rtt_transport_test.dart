import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clovecom_core/clovecom_core.dart';
import 'package:clovecom_core/features/communication/application/rtt/jlink_rtt_transport.dart';
import 'package:clovecom_core/features/communication/application/rtt/rtt_tcp_bridge_server.dart';
import 'package:clovecom_core/features/communication/application/rtt/rtt_virtual_terminal_parser.dart';
import 'package:clovecom_core/features/communication/application/rtt/win32_job_object.dart';
import 'package:test/test.dart';

void main() {
  test('RTT 控制块定位模式与驱动后端相容，恢复时保留原始选项', () {
    for (final backend in RttBackendKind.values) {
      for (final mode in RttControlBlockMode.values) {
        final params = RttInterfaceParams(
          backend: backend,
          targetDevice: 'STM32F407VG',
          releaseProbeOnBlur: backend == RttBackendKind.probeRs,
          controlBlockMode: mode,
          controlBlockAddress: '0x20000000',
          controlBlockRangeSize: '0x20000',
          elfPath: 'app.elf',
          firmwarePath: 'build/firmware.hex',
        );
        final restored = RttInterfaceParams.fromJson(params.toJson());
        expect(restored.controlBlockMode, mode);
        expect(restored.elfPath, 'app.elf');
        expect(restored.firmwarePath, 'build/firmware.hex');
        expect(restored.releaseProbeOnBlur, backend == RttBackendKind.probeRs);
        expect(restored.validate(), isNull, reason: '$backend / $mode');
      }
    }
  });

  group('RttVirtualTerminalParser', () {
    test('strips 0xFF terminal switches and filters by terminal id', () {
      final parser = RttVirtualTerminalParser(enabled: true, filterTerminal: 1);
      final input = Uint8List.fromList([
        ...ascii.encode('boot'),
        0xFF, 0x31, // switch to T1
        ...ascii.encode('net-ok'),
        0xFF, 0x41, // switch to T10 ('A')
        ...ascii.encode('ten'),
        0xFF, 0x31, // back to T1
        ...ascii.encode('!'),
      ]);

      final out = parser.process(input);
      expect(ascii.decode(out), 'net-ok!');
      expect(parser.activeTerminal, 1);

      // 多选过滤：同时接收 T0 和 T10，忽略 T1
      parser.reset();
      parser.filterTerminals = {0, 10};
      final multiOut = parser.process(input);
      expect(ascii.decode(multiOut), 'bootten');
    });

    test('handles 0xFF split across consecutive chunks', () {
      final parser = RttVirtualTerminalParser(enabled: true, filterTerminal: 2);
      final part1 = Uint8List.fromList([...ascii.encode('skip'), 0xFF]);
      final part2 = Uint8List.fromList([0x32, ...ascii.encode('imu')]);

      expect(parser.process(part1), isEmpty);
      expect(ascii.decode(parser.process(part2)), 'imu');
      expect(parser.activeTerminal, 2);
    });

    test('passes bytes through untouched when disabled (binary channel)', () {
      final parser = RttVirtualTerminalParser(enabled: false);
      final raw = Uint8List.fromList([0xFF, 0x31, 0xAA, 0x55]);
      expect(parser.process(raw), orderedEquals(raw));
    });
  });

  group('scanRttEnvironment', () {
    test('prefers override path when file exists', () {
      final scan = scanRttEnvironment(
        overrideDllPath: r'D:\Tools\JLink_V796h\JLink_x64.dll',
        fileExists: (p) => p == r'D:\Tools\JLink_V796h\JLink_x64.dll',
      );
      expect(scan.hasJlinkDll, isTrue);
      expect(scan.jlinkVersionHint, 'V796h');
      expect(scan.recommendedBackend, RttBackendKind.jlinkDll);
    });

    test('falls back to tcpServer recommendation when DLL missing', () {
      final scan = scanRttEnvironment(
        fileExists: (_) => false,
        readRegistry: (_, _, _) => null,
        listDirectories: (_) => const [],
        overrideProbeRsExe: '',
      );
      expect(scan.hasJlinkDll, isFalse);
      expect(scan.hasProbeRs, isFalse);
      expect(scan.recommendedBackend, RttBackendKind.tcpServer);
      expect(scan.warning, isNotNull);
    });

    test('resolves built probe-rs Sidecar and enumerates probes via JSON', () async {
      final scan = await scanRttEnvironmentAsync();
      expect(scan.hasProbeRs, isTrue);
      expect(scan.probeRsExePath, endsWith('clovecom_rtt_probe.exe'));
      expect(scan.probes, isA<List<RttProbeDevice>>());
    });

    test('creates and closes Win32ProcessJob cleanly on Windows', () {
      if (!Platform.isWindows) return;
      final job = Win32ProcessJob.createKillOnClose();
      expect(job, isNotNull);
      job!.close();
    });
  });

  group('InterfaceRegistry rtt driver & TCP backend', () {
    test('encodes, decodes, validates, and locks probe resource', () {
      final def = ConnectionDefinition.forRtt(
        id: 'rtt-1',
        name: 'STM32 RTT',
        params: const RttInterfaceParams(
          backend: RttBackendKind.jlinkDll,
          probeSerial: '80102491',
          targetDevice: 'STM32F407VG',
          speedKhz: 4000,
          controlBlockMode: RttControlBlockMode.exact,
          controlBlockAddress: '0x20001240',
        ),
      );

      final encoded = InterfaceRegistry.standard.encode(def);
      final decoded = InterfaceRegistry.standard.decode(encoded);
      expect(decoded.isRtt, isTrue);
      expect(decoded.driverId, 'rtt');
      expect(decoded.rtt!.targetDevice, 'STM32F407VG');
      expect(decoded.rtt!.controlBlockAddress, '0x20001240');

      final driver = InterfaceRegistry.standard.driver('rtt');
      expect(driver.validate(decoded), isNull);
      final resource = driver.physicalResource(decoded);
      expect(resource, isNotNull);
      expect(resource!.namespace, 'rtt_probe');
      expect(resource.key, 'jlinkDll:80102491');

      // 验证 CLI/Daemon RPC 协议编解码与参数摘要
      final rpcJson = encodeDefinitionForDaemon(def);
      final rpcDecoded = decodeDefinitionFromDaemon(rpcJson);
      expect(rpcDecoded.isRtt, isTrue);
      expect(rpcDecoded.rtt!.targetDevice, 'STM32F407VG');
      expect(describeConnectionParams(rpcDecoded), contains('STM32F407VG'));
    });

    test('connects to mock TCP RTT Server, sends SetRTTAddr, and filters VT', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final serverReceived = <String>[];
      Socket? serverPeer;
      final peerConnected = Completer<Socket>();

      final sub = server.listen((socket) {
        serverPeer = socket;
        if (!peerConnected.isCompleted) peerConnected.complete(socket);
        socket.listen((data) {
          serverReceived.add(utf8.decode(data, allowMalformed: true));
        });
      });

      final def = ConnectionDefinition.forRtt(
        id: 'rtt-tcp-1',
        name: 'Local RTT TCP',
        params: RttInterfaceParams(
          backend: RttBackendKind.tcpServer,
          tcpHost: InternetAddress.loopbackIPv4.address,
          tcpPort: server.port,
          controlBlockMode: RttControlBlockMode.exact,
          controlBlockAddress: '0x20001240',
        ),
      );

      final transport = await InterfaceRegistry.standard.open(def);
      final peer = await peerConnected.future;
      final rxBuffer = StringBuffer();
      final rxCompleter = Completer<void>();
      final rxSub = transport.incoming.listen((input) {
        rxBuffer.write(utf8.decode(input.bytes));
        if (rxBuffer.toString().contains('hello-t2') &&
            !rxCompleter.isCompleted) {
          rxCompleter.complete();
        }
      });

      // 通过 RuntimeControlCommunicationTransport 仅过滤 T2
      final runtimeCtrl = transport as RuntimeControlCommunicationTransport;
      final rt = await runtimeCtrl.writeRuntime({'virtualTerminal': 2});
      expect(rt['virtualTerminal'], 2);

      // 服务器依次发 T0 与 T2 数据，应仅收到 T2
      peer.add(Uint8List.fromList([
        ...ascii.encode('ignore-t0'),
        0xFF, 0x32,
        ...ascii.encode('hello-t2'),
      ]));
      await peer.flush();
      await rxCompleter.future.timeout(const Duration(seconds: 3));
      expect(rxBuffer.toString(), 'hello-t2');

      // 下行写入
      final writeRes = await transport.write(
        Uint8List.fromList(ascii.encode('status\n')),
        2000,
      );
      expect(writeRes.succeeded, isTrue);
      expect(writeRes.acceptedBytes, 7);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final combined = serverReceived.join();
      expect(combined, contains('SetRTTAddr;0x20001240'));
      expect(combined, contains('status\n'));

      await rxSub.cancel();
      await transport.close();
      await serverPeer?.close();
      await sub.cancel();
      await server.close();
    });

    test('RttTcpBridgeServer broadcasts RX, forwards client TX, and filters SetRTTAddr', () async {
      final forwardedToTarget = <String>[];
      final bridge = RttTcpBridgeServer(
        port: 0,
        onClientWrite: (bytes) async {
          forwardedToTarget.add(utf8.decode(bytes));
        },
      );
      final port = await bridge.start();
      expect(bridge.isRunning, isTrue);
      expect(port, greaterThan(0));

      final def = ConnectionDefinition.forRtt(
        id: 'rtt-tcp-bridge-client',
        name: 'Bridge Client',
        params: RttInterfaceParams(
          backend: RttBackendKind.tcpServer,
          tcpHost: '127.0.0.1',
          tcpPort: port,
          controlBlockMode: RttControlBlockMode.range,
          controlBlockAddress: '0x20000000',
          controlBlockRangeSize: '0x10000',
        ),
      );
      final client = await InterfaceRegistry.standard.open(def);
      final received = Completer<String>();
      final sub = client.incoming.listen((input) {
        if (!received.isCompleted) {
          received.complete(utf8.decode(input.bytes));
        }
      });

      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(bridge.clientCount, 1);

      bridge.broadcast(Uint8List.fromList(utf8.encode('[RTT] from-probe\n')));
      expect(await received.future.timeout(const Duration(seconds: 2)), '[RTT] from-probe\n');

      final txRes = await client.write(
        Uint8List.fromList(utf8.encode('hello-mcu\n')),
        2000,
      );
      expect(txRes.succeeded, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      // SetRTTSearchRanges 应被 bridge 拦截，只有业务数据转发给芯片
      expect(forwardedToTarget.join(), 'hello-mcu\n');

      await sub.cancel();
      await client.close();
      await bridge.stop();
      expect(bridge.isRunning, isFalse);
    });

    test('RttSessionTransport deep module verifies VT, channels, bridge, actions via fake adapter', () async {
      final fake = _FakeRttBackendAdapter();
      final transport = RttSessionTransport(
        adapter: fake,
        params: const RttInterfaceParams(
          backend: RttBackendKind.probeRs,
          targetDevice: 'STM32F407VG',
        ),
      );

      // 1. 强类型快照与虚拟终端过滤
      final initial = transport.readSnapshot();
      expect(initial.backend, RttBackendKind.probeRs);
      expect(initial.upChannelCount, 3);
      expect(initial.halted, isFalse);

      await transport.applyPatch(
        const RttRuntimePatch(setVirtualTerminal: true, virtualTerminal: 1),
      );
      final received = <String>[];
      final receivedPeers = <String?>[];
      final sub = transport.incoming.listen((input) {
        received.add(utf8.decode(input.bytes));
        receivedPeers.add(input.peer);
      });
      fake.pushRx(Uint8List.fromList([
        ...ascii.encode('drop-t0'),
        0xFF, 0x31,
        ...ascii.encode('keep-t1'),
      ]));
      await Future<void>.delayed(Duration.zero);
      expect(received.join(), 'keep-t1');
      expect(transport.state.peer, isNull);
      expect(receivedPeers, everyElement(isNull));

      // 2. 目标控制与通道切换
      final haltedSnap = await transport.applyPatch(
        const RttRuntimePatch(action: RttRuntimeAction.halt),
      );
      expect(haltedSnap.halted, isTrue);
      expect(fake.actions, contains(RttRuntimeAction.halt));

      await expectLater(
        transport.applyPatch(const RttRuntimePatch(upChannel: 2, downChannel: 2)),
        throwsStateError,
      );
      expect(fake.lastUpChannel, 0);
      final chSnap = await transport.applyPatch(
        const RttRuntimePatch(upChannel: 2, downChannel: 1),
      );
      expect(chSnap.downChannel, 1);
      expect(chSnap.upChannel, 2);
      expect(fake.lastUpChannel, 2);

      // 3. 本地 RTT Server 共享启停
      final srvSnap = await transport.applyPatch(
        const RttRuntimePatch(action: RttRuntimeAction.startServer, serverPort: 0),
      );
      expect(srvSnap.serverRunning, isTrue);
      expect(srvSnap.serverPort, greaterThan(0));

      // 4. 内置固件烧录（验证控制块地址与通道数更新且清除 Halt 状态）
      expect(initial.supportsFlash, isTrue);
      final flashSnap = await transport.applyPatch(
        const RttRuntimePatch(
          action: RttRuntimeAction.flashFirmware,
          firmwarePath: 'build/app.elf',
        ),
      );
      expect(fake.lastFlashedPath, 'build/app.elf');
      expect(flashSnap.halted, isFalse);
      expect(flashSnap.controlBlockAddress, '0x20002000');
      expect(flashSnap.upChannelCount, 4);

      // 5. 幂等关闭
      await sub.cancel();
      await transport.close();
      await transport.close();
      expect(fake.closed, isTrue);
      expect(transport.readSnapshot().serverRunning, isFalse);
    });

    test('RttInterfaceParams.commonSpeedsKhz 覆盖常见 SWD/JTAG 速率且全部合法', () {
      expect(RttInterfaceParams.commonSpeedsKhz, containsAll([100, 500, 1000, 4000, 10000, 20000, 50000]));
      for (final speed in RttInterfaceParams.commonSpeedsKhz) {
        final params = RttInterfaceParams(
          backend: RttBackendKind.jlinkDll,
          targetDevice: 'STM32F407VG',
          speedKhz: speed,
        );
        expect(params.validate(), isNull, reason: 'speed=$speed should be valid');
      }
      expect(RttInterfaceParams.formatSpeedLabel(500), '500 kHz');
      expect(RttInterfaceParams.formatSpeedLabel(4000), '4 MHz');
      expect(RttInterfaceParams.formatSpeedLabel(50000), '50 MHz');
    });

    test('后端上报探针或目标断开后，RttSessionTransport 立即进入关闭错误态并拒绝写入', () async {
      final fake = _FakeRttBackendAdapter();
      final transport = RttSessionTransport(
        adapter: fake,
        params: const RttInterfaceParams(
          backend: RttBackendKind.jlinkDll,
          targetDevice: 'STM32F407VG',
        ),
      );
      final disconnectState = Completer<CommunicationTransportState>();
      final sub = transport.states.listen((state) {
        if (state.closed && !disconnectState.isCompleted) {
          disconnectState.complete(state);
        }
      });

      fake.pushError('J-Link 探针已断开（USB 已拔出）', usbDisconnected: true);
      final state = await disconnectState.future.timeout(const Duration(seconds: 2));
      expect(state.closed, isTrue);
      expect(state.writable, isFalse);
      expect(state.disconnectKind, TransportDisconnectKind.usbRemoved);
      expect(state.error, contains('已断开'));

      final writeRes = await transport.write(Uint8List.fromList([1, 2, 3]), 500);
      expect(writeRes.succeeded, isFalse);

      await sub.cancel();
      await transport.close();
    });

    test('烧录或复位引发的目标瞬时中断上报 transientTarget（默认自动续接）', () async {
      final fake = _FakeRttBackendAdapter();
      final transport = RttSessionTransport(
        adapter: fake,
        params: const RttInterfaceParams(
          backend: RttBackendKind.jlinkDll,
          targetDevice: 'STM32F407VG',
        ),
      );
      final disconnectState = Completer<CommunicationTransportState>();
      final sub = transport.states.listen((state) {
        if (state.closed && !disconnectState.isCompleted) {
          disconnectState.complete(state);
        }
      });

      fake.pushError('J-Link 与目标芯片连接已断开', usbDisconnected: false);
      final state = await disconnectState.future.timeout(const Duration(seconds: 2));
      expect(state.closed, isTrue);
      expect(state.disconnectKind, TransportDisconnectKind.transientTarget);

      await sub.cancel();
      await transport.close();
    });

    test('三种 RTT 后端均支持断开后自动重连（烧录后快速 2 秒内续接）', () {
      final driver = InterfaceRegistry.standard.driver('rtt');
      for (final backend in RttBackendKind.values) {
        final onDef = ConnectionDefinition.forRtt(
          id: 'rtt-${backend.name}-on',
          name: 'RTT',
          params: RttInterfaceParams(
            backend: backend,
            targetDevice: 'STM32F407VG',
            autoReconnect: true,
          ),
        );
        final offDef = ConnectionDefinition.forRtt(
          id: 'rtt-${backend.name}-off',
          name: 'RTT',
          params: RttInterfaceParams(
            backend: backend,
            targetDevice: 'STM32F407VG',
            autoReconnect: false,
          ),
        );
        expect(driver.autoReconnect(onDef), isTrue, reason: backend.name);
        expect(driver.autoReconnect(offDef), isFalse, reason: backend.name);
        expect(driver.reconnectMaxDelay(onDef), const Duration(seconds: 2));
      }
    });

    test('JlinkPostFlashRecovery 在 Flash Loader 交替暂停期间不抢连，稳定运行后两阶段渐进恢复', () {
      final recovery = JlinkPostFlashRecovery(initiallyAttached: true);
      int readNumUp() => 3;

      // 模拟外部烧录期间 Flash Loader 交替 Halt(1) / Run(0)（不足 3 拍）
      for (final halt in [1, 0, 0, 1, 0, 1, 0, 0, 1]) {
        expect(
          recovery.onIdleTick(
            haltState: halt,
            userRequestedHalt: false,
            readNumUpBuffers: readNumUp,
          ),
          JlinkHealthAction.none,
        );
      }

      // 烧录结束、应用连续稳定运行：前 2 拍静默等待，第 3 拍触发第 1 阶段原地重扫
      expect(
        recovery.onIdleTick(
          haltState: 0,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.none,
      );
      expect(
        recovery.onIdleTick(
          haltState: 0,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.none,
      );
      expect(
        recovery.onIdleTick(
          haltState: 0,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.rescanRtt,
      );

      // 若重扫后继续无数据 3 拍，即使本地缓存 numUp 仍为 3，也触发第 2 阶段完整重连
      expect(
        recovery.onIdleTick(
          haltState: 0,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.none,
      );
      expect(
        recovery.onIdleTick(
          haltState: 0,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.none,
      );
      expect(
        recovery.onIdleTick(
          haltState: 0,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.reconnectTarget,
      );
    });

    test('JlinkPostFlashRecovery 排除用户主动暂停，且支持单次瞬时 SWD 异常恢复与连续错误断开', () {
      final recovery = JlinkPostFlashRecovery(initiallyAttached: true);
      int readNumUp() => 1;

      // 用户在 CloveCOM 内手动点击暂停后恢复，不触发任何重扫/重连
      expect(
        recovery.onIdleTick(
          haltState: 1,
          userRequestedHalt: true,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.none,
      );
      for (var i = 0; i < 6; i++) {
        expect(
          recovery.onIdleTick(
            haltState: 0,
            userRequestedHalt: false,
            readNumUpBuffers: readNumUp,
          ),
          JlinkHealthAction.none,
        );
      }

      // 单次瞬时 haltState < 0 后恢复为 0，应记入烧录恢复并在 3 拍后原地重扫
      expect(
        recovery.onIdleTick(
          haltState: -1,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.none,
      );
      expect(
        recovery.onIdleTick(
          haltState: 0,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.none,
      );
      expect(
        recovery.onIdleTick(
          haltState: 0,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.none,
      );
      expect(
        recovery.onIdleTick(
          haltState: 0,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.none,
      );
      expect(
        recovery.onIdleTick(
          haltState: 0,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.rescanRtt,
      );

      // 一旦收到新数据，恢复状态清零；连续 2 次 haltState < 0 则主动断开让出探针
      recovery.onRxData();
      expect(
        recovery.onIdleTick(
          haltState: -1,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.none,
      );
      expect(
        recovery.onIdleTick(
          haltState: -1,
          userRequestedHalt: false,
          readNumUpBuffers: readNumUp,
        ),
        JlinkHealthAction.disconnectTarget,
      );
    });
  });
}

class _FakeRttBackendAdapter implements RttBackendAdapter {
  final _rx = StreamController<RttBackendInput>.broadcast(sync: true);
  final _err = StreamController<RttBackendFailure>.broadcast();
  final List<RttRuntimeAction> actions = [];
  String? lastFlashedPath;
  int lastUpChannel = 0;
  int? lastDownChannel = 0;
  Future<RttChannelSelection> Function(RttChannelSelection)? select;
  Future<RttChannelSelection> Function()? query;
  Completer<void>? writeGate;
  final writes = <int>[];
  bool closed = false;

  void pushRx(Uint8List bytes, {int? channel = 0}) => _rx.add((bytes: bytes, channel: channel));
  void pushError(String reason, {bool usbDisconnected = false}) =>
      _err.add(RttBackendFailure(reason, usbDisconnected: usbDisconnected));

  @override
  RttBackendKind get backend => RttBackendKind.probeRs;
  @override
  String get peer => 'fake-probe';
  @override
  String get detail => 'fake';
  @override
  String get controlBlockAddress => '0x20001000';
  @override
  RttChannels channels = const RttChannels(up: {0,1,2}, down: {0,1});
  @override
  bool get supportsTargetControl => true;
  @override
  bool get supportsChannelSwitch => true;
  @override
  bool get supportsServerShare => true;
  @override
  bool get supportsFlash => true;
  @override
  String? get endpoint => null;
  @override
  String? get targetDevice => 'STM32F407VG';
  @override
  Stream<RttBackendInput> get rawIncoming => _rx.stream;
  @override
  Stream<RttBackendFailure> get errors => _err.stream;
  @override
  Stream<String> get flashLogs => const Stream.empty();

  @override
  Future<SerialWriteResult> writeChannel(
    int downChannel,
    Uint8List bytes,
    int timeoutMs,
  ) async {
    writes.add(downChannel);
    await writeGate?.future;
    return SerialWriteResult.success(bytes.length);
  }

  @override
  Future<RttChannelSelection> setChannels(RttChannelSelection requested) async {
    if (select != null) return select!(requested);
    lastUpChannel = requested.up;
    lastDownChannel = requested.down;
    return requested;
  }

  @override
  Future<RttChannelSelection> readChannels() async =>
      query != null ? await query!() : (up: lastUpChannel, down: lastDownChannel);

  @override
  Future<RttBackendActionResult> performAction(RttRuntimeAction action) async {
    actions.add(action);
    return RttBackendActionResult(
      halted: action == RttRuntimeAction.halt
          ? true
          : (action == RttRuntimeAction.go ? false : null),
    );
  }

  @override
  Future<RttBackendActionResult> flashFirmware({
    required String firmwarePath,
    String? baseAddress,
  }) async {
    lastFlashedPath = firmwarePath;
    return const RttBackendActionResult(
      halted: false,
      controlBlockAddress: '0x20002000',
      channels: RttChannels(up: {0,1,2,3}, down: {0,1}),
    );
  }

  @override
  Future<void> close() async {
    closed = true;
    await _rx.close();
    await _err.close();
  }
}
