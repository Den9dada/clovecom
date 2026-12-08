import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:clovecom/features/communication/application/communication_runtime.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/application/quick_command_catalog.dart';
import 'package:clovecom/features/communication/application/quick_command_runner.dart';
import 'package:clovecom/features/communication/application/communication_transport.dart';
import 'package:clovecom/features/communication/application/network/interface_scan.dart';
import 'package:clovecom/features/communication/domain/interface_params.dart';
import 'package:clovecom/features/communication/domain/serial_port_model.dart';
import 'package:clovecom/features/lua/lua.dart';
import 'package:clovecom/features/protocol_editor/protocol_editor.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTransport implements CommunicationTransport {
  final _incoming = StreamController<TransportInput>.broadcast();
  final _states = StreamController<CommunicationTransportState>.broadcast();
  final List<Uint8List> writes = [];
  CommunicationTransportState _state = const CommunicationTransportState(
    writable: true,
  );

  @override
  Stream<TransportInput> get incoming => _incoming.stream;

  @override
  Stream<CommunicationTransportState> get states => _states.stream;

  @override
  CommunicationTransportState get state => _state;

  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) async {
    writes.add(Uint8List.fromList(bytes));
    return SerialWriteResult.success(bytes.length);
  }

  @override
  Future<void> close() async {
    _state = const CommunicationTransportState(writable: false, closed: true);
    if (!_states.isClosed) _states.add(_state);
    await _incoming.close();
    await _states.close();
  }
}

void main() {
  testWidgets('旧批次的迟到回执不打断新批次的发送间隔', (tester) async {
    final runtime = CommunicationRuntime(
      transportFactory: (_) async => _FakeTransport(),
      interfaceScanner: () async =>
          const InterfaceScanResult(serialPorts: [], nics: []),
    );
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    final catalog = QuickCommandCatalog();
    final runner = QuickCommandRunner(catalog: catalog, sessions: sessions);
    addTearDown(() async {
      runner.dispose();
      catalog.dispose();
      sessions.dispose();
      await runtime.dispose();
    });

    const first = SessionQuickCommand(
      name: '第一条',
      payload: '01',
      enabled: true,
      delayMs: 100,
    );
    const second = SessionQuickCommand(
      name: '第二条',
      payload: '02',
      enabled: true,
    );
    catalog.replaceAll([first]);

    final oldReply = Completer<bool>();
    final oldRun = runner.startBatch(
      repeat: false,
      sendOverride: (_) => oldReply.future,
    );
    expect(runner.activeIndex, 0);
    runner.stopBatch();

    catalog.replaceAll([first, second]);
    final sent = <SessionQuickCommand>[];
    final newRun = runner.startBatch(
      repeat: false,
      sendOverride: (command) async {
        sent.add(command);
        return true;
      },
    );
    await tester.pump();
    oldReply.complete(true);
    await oldRun;
    await tester.pump(const Duration(milliseconds: 99));
    expect(sent, [first]);
    expect(runner.activeIndex, 0);

    await tester.pump(const Duration(milliseconds: 1));
    await newRun;
    expect(sent, [first, second]);
    expect(runner.running, isFalse);
    expect(runner.activeIndex, isNull);
  });

  test('QuickCommandRunner 支持多目标与调试/终端双模式路由', () async {
    final transports = <String, _FakeTransport>{};
    final runtime = CommunicationRuntime(
      transportFactory: (config) async {
        final t = _FakeTransport();
        transports[config.id] = t;
        return t;
      },
      interfaceScanner: () async =>
          const InterfaceScanResult(serialPorts: [], nics: []),
    );
    final terminalWrites = <(String, Uint8List)>[];
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    final catalog = QuickCommandCatalog();
    final runner = QuickCommandRunner(
      catalog: catalog,
      sessions: sessions,
      terminalInputWriter: (session, bytes) async {
        terminalWrites.add((session.id, Uint8List.fromList(bytes)));
        return SerialWriteResult.success(bytes.length);
      },
    );
    addTearDown(() async {
      runner.dispose();
      catalog.dispose();
      sessions.dispose();
      await runtime.dispose();
    });
    await sessions.ready;

    runtime.addConnection(
      ConnectionDefinition.network(
        id: 'c1',
        name: '调试会话',
        protocol: InterfaceProtocol.tcpClient,
        tcpClient: const TcpClientPrefs(
          remoteHost: '127.0.0.1',
          remotePort: 9001,
        ),
      ),
    );
    runtime.addConnection(
      ConnectionDefinition.network(
        id: 'c2',
        name: '终端会话',
        protocol: InterfaceProtocol.tcpClient,
        tcpClient: const TcpClientPrefs(
          remoteHost: '127.0.0.1',
          remotePort: 9002,
        ),
      ),
    );
    final group = sessions.layout.groups.first;
    await sessions.connect('c1', group);
    await sessions.connect('c2', group);
    sessions['c2']!.display.mode = SessionViewMode.terminal;

    runner.toggleTarget('c1');
    runner.toggleTarget('c2');

    final ok = await runner.sendCommand(
      const SessionQuickCommand(
        name: 'Ping',
        payload: 'AT',
        kind: QuickCommandKind.text,
        appendCR: true,
        appendLF: true,
      ),
    );
    expect(ok, isTrue);
    expect(transports['c1']!.writes.length, 1);
    expect(String.fromCharCodes(transports['c1']!.writes.first), 'AT\r\n');
    expect(terminalWrites.length, 1);
    expect(terminalWrites.first.$1, 'c2');
    expect(String.fromCharCodes(terminalWrites.first.$2), 'AT\r\n');
  });

  test('协议引用检查与删除解绑在无视图挂载/关闭标签/终端模式下依然生效', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'clovecom_proto_ref_test_',
    );
    addTearDown(() => tempDir.delete(recursive: true));

    final library = ProtocolLibrary();
    await library.initialize(
      file: File('${tempDir.path}${Platform.pathSeparator}library-v3.json'),
    );
    addTearDown(library.dispose);

    final parseDraft = library.createProtocol('测试解析协议');
    parseDraft.addField(
      ProtocolField(name: '头', size: 1, role: FieldRole.header, fixed: [0xAA]),
    );
    parseDraft.addField(
      ProtocolField(
        name: '尾',
        size: 1,
        role: FieldRole.tail,
        fromEnd: true,
        fixed: [0x55],
      ),
    );
    await library.saveProtocol(parseDraft.id);
    final parseProto = library.savedProtocol(parseDraft.id)!;
    final interactionProto = library.savedInteractions.first;

    final runtime = CommunicationRuntime(
      transportFactory: (_) async => _FakeTransport(),
      interfaceScanner: () async =>
          const InterfaceScanResult(serialPorts: [], nics: []),
    );
    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
      protocolLibrary: library,
    );
    final catalog = QuickCommandCatalog(
      protocolLibrary: library,
      onNotice: sessions.emitNotice,
    );
    addTearDown(() async {
      catalog.dispose();
      sessions.dispose();
      await runtime.dispose();
    });
    await sessions.ready;
    await catalog.ready;

    final notices = <CommunicationNotice>[];
    final sub = sessions.notices.listen(notices.add);
    addTearDown(sub.cancel);

    runtime.addConnection(
      ConnectionDefinition.network(
        id: 'c1',
        name: 'COM1',
        protocol: InterfaceProtocol.tcpClient,
        tcpClient: const TcpClientPrefs(
          remoteHost: '127.0.0.1',
          remotePort: 9010,
        ),
      ),
    );
    final group = sessions.layout.groups.first;
    sessions.open('c1', group);
    final display = sessions['c1']!.display;
    display.framing = SessionFramingMode.protocol;
    display.frameProtocolId = parseProto.id;
    display.mode = SessionViewMode.terminal; // 终端模式（调试视图未挂载）
    catalog.add(
      SessionQuickCommand(
        name: '发文件',
        payload: '',
        kind: QuickCommandKind.file,
        filePath: 'firmware.bin',
        protocolId: interactionProto.id,
      ),
    );
    // 关闭标签后，持久化 _display 中仍保留引用
    await sessions.close('c1');

    expect(library.isReferenced(parseProto.id), isTrue);
    expect(library.isReferenced(interactionProto.id), isTrue);

    final workspace = LuaWorkspaceService(
      scriptStore: library.scriptStore,
      runtime: library.runtime,
    )..syncFromStore();
    addTearDown(workspace.dispose);

    await library.deleteProtocol(parseProto.id);
    await workspace.deleteInteraction(interactionProto.id);
    await Future<void>.delayed(Duration.zero);

    expect(library.isReferenced(parseProto.id), isFalse);
    expect(library.isReferenced(interactionProto.id), isFalse);
    expect(catalog.commands.first.protocolId, isNull);
    expect(notices.length, 2);
    expect(notices[0].message, contains(parseProto.name));
    expect(notices[1].message, contains(interactionProto.name));
  });
}
