import 'dart:async';
import 'dart:typed_data';

import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom_core/features/communication/application/communication_transport.dart';
import 'package:clovecom/features/communication/application/debug_session_controller.dart';
import 'package:clovecom_core/features/communication/application/network/interface_scan.dart';
import 'package:clovecom/features/communication/application/session_send_controller.dart';
import 'package:clovecom_core/features/communication/domain/interface_params.dart';
import 'package:clovecom_core/features/communication/domain/serial_port_model.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTransport implements CommunicationTransport {
  final _incoming = StreamController<TransportInput>.broadcast();
  final _states = StreamController<CommunicationTransportState>.broadcast();
  final List<Uint8List> writes = [];

  @override
  CommunicationTransportState get state =>
      const CommunicationTransportState(writable: true);

  @override
  Stream<TransportInput> get incoming => _incoming.stream;

  @override
  Stream<CommunicationTransportState> get states => _states.stream;

  void emitRx(List<int> bytes) {
    _incoming.add(TransportInput(Uint8List.fromList(bytes)));
  }

  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) async {
    writes.add(Uint8List.fromList(bytes));
    return SerialWriteResult.success(bytes.length);
  }

  @override
  Future<void> close() async {
    await _incoming.close();
    await _states.close();
  }
}

void main() {
  test('SessionSendController 保留发送历史、支持协议构帧直接发送与格式无损切换', () async {
    final transport = _FakeTransport();
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport,
      interfaceScanner: () async =>
          const InterfaceScanResult(serialPorts: [], nics: []),
    );
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    addTearDown(() async {
      sessions.dispose();
      await runtime.dispose();
    });
    await sessions.ready;

    runtime.addConnection(
      ConnectionDefinition.network(
        id: 's1',
        name: '会话 1',
        protocol: InterfaceProtocol.tcpClient,
        tcpClient: const TcpClientPrefs(
          remoteHost: '127.0.0.1',
          remotePort: 9100,
        ),
      ),
    );
    final group = sessions.layout.groups.first;
    await sessions.connect('s1', group);
    final session = sessions['s1']!;
    final conn = runtime.connection('s1');
    final sendCtrl = SessionSendController.of(session);

    // 文本 -> HEX 无损互转
    sendCtrl.setDraft('AB');
    expect(sendCtrl.toggleSendFormat(), '41 42');
    expect(session.display.sendHex, isTrue);
    expect(sendCtrl.previewWire().bytes, 2);
    expect(sendCtrl.toggleSendFormat(), 'AB');
    expect(session.display.sendHex, isFalse);

    // 发送并记录历史
    final first = await sendCtrl.send(conn);
    expect(first.succeeded, isTrue);
    expect(sendCtrl.history, hasLength(1));
    expect(sendCtrl.history.first.draft, 'AB');

    // 模拟切换至终端模式再切回，挂接在会话上的控制器实例与历史不变
    session.display.mode = SessionViewMode.terminal;
    session.display.mode = SessionViewMode.debug;
    expect(SessionSendController.of(session), same(sendCtrl));
    expect(sendCtrl.history, hasLength(1));

    // 协议构帧「直接发送」：写入 HEX 草稿并立即发出字节
    final hex = sendCtrl.applyProtocolFrame(Uint8List.fromList([0xAA, 0x01, 0x55]));
    expect(hex, 'AA 01 55');
    final direct = await sendCtrl.send(conn);
    expect(direct.succeeded, isTrue);
    expect(transport.writes.last, [0xAA, 0x01, 0x55]);
    expect(sendCtrl.history, hasLength(2));
    expect(sendCtrl.history.first.hex, isTrue);
  });

  test('DebugSessionController 持有历史窗口、跟随态与行投影且跨模式切换保留上下文', () async {
    final transport = _FakeTransport();
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => transport,
      interfaceScanner: () async =>
          const InterfaceScanResult(serialPorts: [], nics: []),
    );
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    addTearDown(() async {
      sessions.dispose();
      await runtime.dispose();
    });
    await sessions.ready;

    runtime.addConnection(
      ConnectionDefinition.network(
        id: 'd1',
        name: '调试 1',
        protocol: InterfaceProtocol.tcpClient,
        tcpClient: const TcpClientPrefs(
          remoteHost: '127.0.0.1',
          remotePort: 9101,
        ),
      ),
    );
    final group = sessions.layout.groups.first;
    await sessions.connect('d1', group);
    final session = sessions['d1']!;
    final debug = DebugSessionController.of(session);

    transport.emitRx([0x48, 0x69]);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    debug.enterLiveFollow();
    debug.syncProjection(hexAsciiStride: 16);
    expect(debug.following, isTrue);
    expect(debug.projection.length, greaterThanOrEqualTo(1));

    debug.enterBrowseMode();
    debug.pause();
    session.display.mode = SessionViewMode.terminal;
    session.display.mode = SessionViewMode.debug;

    final restored = DebugSessionController.of(session);
    expect(restored, same(debug));
    expect(restored.following, isFalse);
    expect(restored.paused, isTrue);
    expect(restored.projection.length, greaterThanOrEqualTo(1));
  });

  test('SessionSendController.startTransferTaskValidated 统一校验路径与协议就绪状态', () async {
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => _FakeTransport(),
      interfaceScanner: () async =>
          const InterfaceScanResult(serialPorts: [], nics: []),
    );
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    addTearDown(() async {
      sessions.dispose();
      await runtime.dispose();
    });
    await sessions.ready;

    runtime.addConnection(
      ConnectionDefinition.network(
        id: 'c1',
        name: 'TCP',
        protocol: InterfaceProtocol.tcpClient,
        tcpClient: const TcpClientPrefs(
          remoteHost: '127.0.0.1',
          remotePort: 9102,
        ),
      ),
    );
    await sessions.connect('c1', sessions.layout.groups.first);
    final send = SessionSendController.of(sessions['c1']!);

    final noLib = await send.startTransferTaskValidated();
    expect(noLib.succeeded, isFalse);
    expect(noLib.errorMessage, contains('协议库'));
  });
}
