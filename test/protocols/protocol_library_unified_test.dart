import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clovecom/features/lua/lua.dart';
import 'package:clovecom/features/protocol_editor/protocol_editor.dart';
import 'package:clovecom/features/communication/application/communication_runtime.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/application/communication_transport.dart';
import 'package:clovecom/features/communication/application/session_history.dart';
import 'package:clovecom/features/communication/domain/interface_params.dart';
import 'package:clovecom/shared/transport/recording.dart';
import 'package:clovecom/features/communication/application/communication_session_framing.dart';
import 'package:flutter_test/flutter_test.dart';

import '../src/application/communication_runtime_test.dart' show FakeTransport;

void main() {
  test('TCP 与 UDP 连接均可直接通过协议库执行交互协议任务，并支持文件输出', () async {
    final transports = <String, _EchoTransport>{
      'tcp-1': _EchoTransport(),
      'udp-1': _EchoTransport(),
    };
    final runtime = CommunicationRuntime(
      transportFactory: (d) async => transports[d.id]!,
    );
    final library = ProtocolLibrary();
    addTearDown(runtime.dispose);
    addTearDown(library.dispose);
    await runtime.initialize();
    await library.initialize();

    runtime.addConnection(
      ConnectionDefinition.network(
        id: 'tcp-1',
        name: 'TCP 客户端',
        protocol: InterfaceProtocol.tcpClient,
      ),
    );
    runtime.addConnection(
      ConnectionDefinition.network(
        id: 'udp-1',
        name: 'UDP 单播',
        protocol: InterfaceProtocol.udp,
        udp: const UdpPrefs(
          unicastHost: '127.0.0.1',
          unicastPort: 9001,
        ),
      ),
    );
    await runtime.openConnection('tcp-1');
    await runtime.openConnection('udp-1');

    final workspace = LuaWorkspaceService(
      scriptStore: library.scriptStore,
      runtime: library.runtime,
    )..syncFromStore();
    addTearDown(workspace.dispose);

    final draft = workspace.createInteraction(
      '全接口文件接收测试',
      InteractionPurpose.fileReceive,
      source: '''--[[protocol-config
{
  "display_name": "全接口文件接收测试",
  "runtime": "lua54",
  "host_api": "1.0",
  "purpose": "file_receive",
  "required_capabilities": ["output.file", "link.raw"]
}
]]
local function run(ctx)
  local reader = ctx.link:reader()
  local out = ctx.outputs.file
  local created = out:create('hello.txt', 5)
  ctx.link:send(bytes.from_utf8('HELLO'), {deadline = ctx.time:after(3000)})
  local received
  if ctx.link:info().datagram then
    received = reader:next({deadline = ctx.time:after(3000)}).bytes
  else
    received = reader:read_exact(5, {deadline = ctx.time:after(3000)})
  end
  out:write(received)
  local done = out:finish()
  return {status = 'success', file_name = created.file_name, saved_path = done.path}
end
return {run = run}
''',
    );
    await workspace.saveInteraction(draft.id);

    final tempDir = await Directory.systemTemp.createTemp('clovecom-lua-out-');
    addTearDown(() => tempDir.delete(recursive: true));

    final tcpResult = await runtime.protocolTasks.run(
      connectionId: 'tcp-1',
      kind: ProtocolTaskKind.fileReceive,
      library: library,
      protocolId: draft.id,
      outputDirectory: tempDir,
    );
    expect(tcpResult?.phase, ProtocolTaskPhase.succeeded);
    expect(tcpResult?.savedPath, isNotNull);
    expect(await File(tcpResult!.savedPath!).readAsString(), 'HELLO');

    final udpResult = await runtime.protocolTasks.run(
      connectionId: 'udp-1',
      kind: ProtocolTaskKind.fileReceive,
      library: library,
      protocolId: draft.id,
      outputDirectory: tempDir,
    );
    expect(udpResult?.phase, ProtocolTaskPhase.succeeded);
    expect(udpResult?.savedPath, isNotNull);
    expect(await File(udpResult!.savedPath!).readAsString(), 'HELLO');
  });

  test('通信会话协议解析投影使用 FrameDecoder 断帧并输出字段摘要', () {
    final protocol = ProtocolDefinition(
      id: 'p1',
      name: '传感器帧',
      fixedLength: 6,
      checksum: ChecksumKind.sum8,
      fields: [
        ProtocolField(
          name: 'head',
          size: 2,
          role: FieldRole.header,
          type: FieldType.bytes,
          fixed: const [0xAA, 0x55],
        ),
        ProtocolField(name: 'temp', size: 2, sampleValue: '256'),
        ProtocolField(name: 'flag', size: 1, sampleValue: '3'),
        ProtocolField(name: 'sum', size: 1, role: FieldRole.checksum),
      ],
    );
    final wire = protocol.encodeFrame(
      fieldValues: const {'temp': '300', 'flag': '9'},
    );
    // 故意拆成两个半包，验证流式 FrameDecoder 正确重组
    final p1 = RawPacket.fromInput(
      TransportInput.takeOwned(Uint8List.fromList(wire.sublist(0, 3))),
      connectionId: 'c1',
      receivedAt: DateTime(2026),
      epoch: 1,
      sequence: 1,
    );
    final p2 = RawPacket.fromInput(
      TransportInput.takeOwned(Uint8List.fromList(wire.sublist(3))),
      connectionId: 'c1',
      receivedAt: DateTime(2026),
      epoch: 1,
      sequence: 2,
    );
    final projected = projectSessionRecords(
      [SessionRecord(p1, sequence: 1), SessionRecord(p2, sequence: 2)],
      mode: SessionFramingMode.protocol,
      frameProtocol: protocol,
    );
    expect(projected, hasLength(1));
    expect(projected.single.packet!.bytes, wire);
    final prefix = utf8.decode(projected.single.textPrefix);
    expect(prefix, contains('temp=300'));
    expect(prefix, contains('flag=9'));
  });

  test('内置原始二进制发送与原始二进制接收可端到端完整对传并落盘', () async {
    final tx = _PipeTransport();
    final rx = _PipeTransport();
    tx.peer = rx;
    rx.peer = tx;
    final runtime = CommunicationRuntime(
      transportFactory: (d) async => d.id == 'tx-1' ? tx : rx,
    );
    final library = ProtocolLibrary();
    final outDir = await Directory.systemTemp.createTemp('raw-bin-pair-');
    addTearDown(() async {
      library.dispose();
      await runtime.dispose();
      if (await outDir.exists()) await outDir.delete(recursive: true);
    });

    await runtime.initialize();
    await library.initialize();
    runtime.addConnection(
      ConnectionDefinition.network(
        id: 'tx-1',
        name: '发送端',
        protocol: InterfaceProtocol.tcpClient,
      ),
    );
    runtime.addConnection(
      ConnectionDefinition.network(
        id: 'rx-1',
        name: '接收端',
        protocol: InterfaceProtocol.tcpClient,
      ),
    );
    await runtime.openConnection('tx-1');
    await runtime.openConnection('rx-1');

    final sendProto = library.savedInteractions.firstWhere(
      (p) => p.name == '原始二进制发送',
    );
    final recvProto = library.savedInteractions.firstWhere(
      (p) => p.name == '原始二进制接收',
    );

    final payload = Uint8List.fromList(
      List<int>.generate(4500, (i) => (i * 31 + 7) & 0xff),
    );

    final recvFuture = runtime.protocolTasks.run(
      connectionId: 'rx-1',
      kind: ProtocolTaskKind.fileReceive,
      library: library,
      protocolId: recvProto.id,
      outputDirectory: outDir,
    );
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final sendSnap = await runtime.protocolTasks.run(
      connectionId: 'tx-1',
      kind: ProtocolTaskKind.fileSend,
      library: library,
      protocolId: sendProto.id,
      loadInput: () async => payload,
      inputName: 'sample.bin',
    );
    final recvSnap = await recvFuture;

    expect(sendSnap?.phase, ProtocolTaskPhase.succeeded, reason: sendSnap?.reason);
    expect(recvSnap?.phase, ProtocolTaskPhase.succeeded, reason: recvSnap?.reason);
    expect(recvSnap?.savedPath, isNotNull);
    final savedBytes = await File(recvSnap!.savedPath!).readAsBytes();
    expect(savedBytes, payload);
  });
}

class _EchoTransport extends FakeTransport {
  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) async {
    input.add(TransportInput(bytes.toList(), datagram: true));
    return SerialWriteResult.success(bytes.length);
  }
}

class _PipeTransport extends FakeTransport {
  _PipeTransport? peer;

  @override
  Future<SerialWriteResult> write(Uint8List bytes, int timeoutMs) async {
    peer?.input.add(TransportInput(bytes.toList()));
    return SerialWriteResult.success(bytes.length);
  }
}
