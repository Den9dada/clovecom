import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:clovecom/features/communication/application/communication_runtime.dart';
import 'package:clovecom/features/communication/application/communication_session_rows.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/application/session_history.dart';
import 'package:clovecom/features/communication/application/session_send_controller.dart';
import 'package:clovecom/features/communication/domain/serial_port_model.dart';
import 'package:clovecom/features/lua/lua.dart';
import 'package:clovecom/features/protocol_editor/protocol_editor.dart';
import 'package:clovecom/shared/transport/recording.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/communication_transports.dart';

class _NoopLuaRuntime extends LuaRuntime {
  @override
  Future<List<ScriptDiagnostic>> validate(InteractionProtocol protocol) async =>
      const [];
}

class _LogSpamLuaRuntime extends LuaRuntime {
  @override
  Future<List<ScriptDiagnostic>> validate(InteractionProtocol protocol) async =>
      const [];

  @override
  LuaRun start(InteractionProtocol protocol, LuaRunContext context) {
    final controller = StreamController<ProtocolRunEvent>.broadcast();
    final released = Completer<void>();
    scheduleMicrotask(() async {
      for (var i = 1; i <= 5; i++) {
        controller.add(ProtocolRunEvent.progress(i * 20));
        controller.add(ProtocolRunEvent.log('进度日志 #$i'));
        await Future<void>.delayed(Duration.zero);
      }
      controller.add(ProtocolRunEvent.finished(ProtocolRunTerminal.done));
      await controller.close();
      if (!released.isCompleted) released.complete();
    });
    return _FakeLuaRun(controller.stream, released.future);
  }
}

class _FakeLuaRun implements LuaRun {
  _FakeLuaRun(this.events, this.released);

  @override
  final Stream<ProtocolRunEvent> events;

  @override
  final Future<void> released;

  @override
  Map<String, dynamic>? get resultData => null;

  @override
  Future<void> cancel() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ProtocolDefinition _buildSampleFrameProtocol({
  String id = 'proto-frame-1',
  String name = '测试帧协议',
}) {
  return ProtocolDefinition(
    id: id,
    name: name,
    fixedLength: 3,
    fields: [
      ProtocolField(
        name: 'head',
        type: FieldType.bytes,
        size: 1,
        fixed: Uint8List.fromList([0xAA]),
        role: FieldRole.header,
      ),
      ProtocolField(
        name: 'cmd',
        type: FieldType.uint,
        size: 1,
        role: FieldRole.data,
        sampleValue: '1',
      ),
      ProtocolField(
        name: 'val',
        type: FieldType.uint,
        size: 1,
        role: FieldRole.data,
        sampleValue: '2',
      ),
    ],
  );
}

SessionRecord _rxRecord(int seq, List<int> bytes, {String connId = 'c1'}) {
  final pkt = RawPacket.fromInput(
    TransportInput.takeOwned(Uint8List.fromList(bytes)),
    connectionId: connId,
    receivedAt: DateTime(2026, 12, 4, 12, 0, 0, seq),
    epoch: 1,
    sequence: seq,
  );
  return SessionRecord(pkt, sequence: seq);
}

void main() {
  test('协议库拆离目录/草稿/租约通知通道且缓存交互协议元数据', () async {
    final library = ProtocolLibrary(runtime: _NoopLuaRuntime());
    addTearDown(library.dispose);
    await library.initialize();

    var catalogHits = 0;
    var draftHits = 0;
    var leaseHits = 0;
    library.catalogChanges.addListener(() => catalogHits++);
    library.draftChanges.addListener(() => draftHits++);
    library.leaseChanges.addListener(() => leaseHits++);

    final initialVersion = library.catalogVersion;

    final workspace = LuaWorkspaceService(
      scriptStore: library.scriptStore,
      runtime: library.runtime,
    )..syncFromStore();
    addTearDown(workspace.dispose);

    // 1. 编辑草稿只触发 draftChanges，零触发 catalogChanges 与 leaseChanges
    final protoDraft = library.importProtocol(
      jsonEncode(_buildSampleFrameProtocol(name: '草稿协议').toJson()),
    );
    protoDraft.set('name', '草稿协议-改');
    final interactionDraft = workspace.interaction(
      library.savedInteractions.first.id,
    );
    interactionDraft.setSource('${interactionDraft.source}\n-- 草稿注释');

    expect(draftHits, greaterThan(0));
    expect(catalogHits, 0);
    expect(leaseHits, 0);
    expect(library.catalogVersion, initialVersion);

    // 2. 获取/释放租约只触发 leaseChanges，零触发 catalogChanges
    final lease = await library.acquireInteractionLease(
      library.savedInteractions.first.id,
      holder: '会话 A',
    );
    expect(leaseHits, 1);
    expect(catalogHits, 0);
    lease.release();
    expect(leaseHits, 2);
    expect(catalogHits, 0);

    // 3. 保存已修改协议触发 catalogChanges 并递增 catalogVersion
    await library.saveProtocol(protoDraft.id);
    expect(catalogHits, 1);
    expect(library.catalogVersion, initialVersion + 1);

    // 4. 元数据与按用途目录命中缓存（返回同一实例）
    final firstInteraction = library.savedInteractions.first;
    expect(identical(firstInteraction.metadata, firstInteraction.metadata), isTrue);
    final sendList1 = library.interactionsFor(
      purposes: const {InteractionPurpose.fileSend},
    );
    final sendList2 = library.interactionsFor(
      purposes: const {InteractionPurpose.fileSend},
    );
    expect(identical(sendList1, sendList2), isTrue);
  });

  test('协议库构帧表单模型屏蔽字段角色过滤并支持预览与错误回传', () async {
    final library = ProtocolLibrary(runtime: _NoopLuaRuntime());
    addTearDown(library.dispose);
    await library.initialize();

    final draft = library.importProtocol(
      jsonEncode(_buildSampleFrameProtocol(name: '构帧测试').toJson()),
    );
    await library.saveProtocol(draft.id);

    final form = library.describeFrameForm(draft.id);
    expect(form.protocolId, draft.id);
    // 固定帧头 head 已过滤，只保留可编辑字段 cmd 与 val
    expect(form.fields.map((f) => f.name).toList(), ['cmd', 'val']);

    final ok = library.tryEncodeFrame(draft.id, fieldValues: {'cmd': '1', 'val': '2'});
    expect(ok.error, isNull);
    expect(ok.bytes, Uint8List.fromList([0xAA, 0x01, 0x02]));
    expect(ok.hexPreview, 'AA 01 02');

    final bad = library.tryEncodeFrame(
      draft.id,
      fieldValues: {'cmd': 'not-a-number', 'val': '2'},
    );
    expect(bad.error, isNotNull);
    expect(bad.bytes, isNull);
  });

  test('解析协议增量流式投影保留跨包半帧、复用行缓存且历史回看互不污染', () {
    final proto = _buildSampleFrameProtocol();
    final rows = SessionDisplayRows();

    // 初始窗口：第 1 包为完整帧，第 2 包为跨包前半帧 [0xAA, 0x05]
    final r1 = _rxRecord(1, [0xAA, 0x01, 0x02]);
    final r2 = _rxRecord(2, [0xAA, 0x05]);
    rows.replace(
      [r1, r2],
      hideReceive: false,
      liveTail: true,
      framing: SessionFramingMode.protocol,
      frameProtocol: proto,
    );
    expect(rows.length, 1);
    expect(rows.protocolProjector.fullRebuildCount, 1);
    final cachedRow0 = rows[0];

    // 增量到达第 3 包 [0x06]，与第 2 包拼合出第 2 帧，且不再全量重建，第 0 行缓存命中
    final r3 = _rxRecord(3, [0x06]);
    rows.replace(
      [r1, r2, r3],
      hideReceive: false,
      liveTail: true,
      framing: SessionFramingMode.protocol,
      frameProtocol: proto,
    );
    expect(rows.length, 2);
    expect(rows.protocolProjector.fullRebuildCount, 1);
    expect(rows.protocolProjector.incrementalFeedCount, 1);
    expect(identical(rows[0], cachedRow0), isTrue);

    // 窗口头部淘汰 r1 同时追加第 4 包，流式解码器不重置、缓存仍命中 r3 对应行
    final cachedRow1 = rows[1];
    final r4 = _rxRecord(4, [0xAA, 0x09, 0x0A]);
    rows.replace(
      [r2, r3, r4],
      hideReceive: false,
      liveTail: true,
      framing: SessionFramingMode.protocol,
      frameProtocol: proto,
    );
    expect(rows.length, 2);
    expect(rows.protocolProjector.fullRebuildCount, 1);
    expect(identical(rows[0], cachedRow1), isTrue);

    // 历史回看（liveTail: false）独立单页解码，不触发实时投影器重算
    final historyRecord = _rxRecord(100, [0xAA, 0x10, 0x20]);
    rows.replace(
      [historyRecord],
      hideReceive: false,
      liveTail: false,
      framing: SessionFramingMode.protocol,
      frameProtocol: proto,
    );
    expect(rows.length, 1);
    expect(rows.protocolProjector.fullRebuildCount, 1);
  });

  test('协议任务高频日志按连接隔离通知且删除交互协议联动解绑会话扩展区', () async {
    final library = ProtocolLibrary(runtime: _LogSpamLuaRuntime());
    addTearDown(library.dispose);
    await library.initialize();

    final runtime = CommunicationRuntime(
      transportFactory: (_) async => RecordingTransport()..hold = false,
    );
    addTearDown(runtime.dispose);
    add(runtime, 'conn-a');
    add(runtime, 'conn-b');
    await runtime.openConnection('conn-a');
    await runtime.openConnection('conn-b');

    final sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
      protocolLibrary: library,
    );
    addTearDown(sessions.dispose);
    await sessions.ready;
    sessions.open('conn-a', sessions.layout.groups.first);
    sessions.open('conn-b', sessions.layout.groups.first);

    final sessionA = sessions['conn-a']!;
    final sendControllerA = SessionSendController.of(sessionA);

    final workspace = LuaWorkspaceService(
      scriptStore: library.scriptStore,
      runtime: library.runtime,
      activeInteractionLeaseHolders: library.activeLeaseHolders,
    )..syncFromStore();
    addTearDown(workspace.dispose);

    // 1. 在会话扩展区选中交互协议后，协议库识别静态引用；删除后自动清理并通知
    final customDraft = workspace.createInteraction(
      '自定义发送协议',
      InteractionPurpose.fileSend,
    );
    await workspace.saveInteraction(customDraft.id);
    sendControllerA.setTransferProtocolId(
      ProtocolTaskKind.fileSend,
      customDraft.id,
    );
    expect(library.isReferenced(customDraft.id), isTrue);

    final notices = <CommunicationNotice>[];
    final sub = sessions.notices.listen(notices.add);
    addTearDown(sub.cancel);

    await workspace.deleteInteraction(customDraft.id);
    await Future<void>.delayed(Duration.zero);
    expect(sendControllerA.transferProtocolIdFor(ProtocolTaskKind.fileSend), isNull);
    expect(notices.any((n) => n.message.contains('扩展区')), isTrue);

    // 2. 高频任务日志只通知 conn-a 的 taskChangesFor，不触发 conn-b 也不引发全局 workspaceChanges 风暴
    var connANotifications = 0;
    var connBNotifications = 0;
    var workspaceNotifications = 0;
    runtime.taskChangesFor('conn-a').addListener(() => connANotifications++);
    runtime.taskChangesFor('conn-b').addListener(() => connBNotifications++);
    runtime.workspaceChanges.addListener(() => workspaceNotifications++);

    final sendProtocol = library.interactionsFor(
      purposes: const {InteractionPurpose.fileSend},
    ).first;
    final result = await runtime.protocolTasks.run(
      connectionId: 'conn-a',
      kind: ProtocolTaskKind.fileSend,
      library: library,
      protocolId: sendProtocol.id,
      loadInput: () async => Uint8List.fromList([1, 2, 3, 4]),
      inputName: 'demo.bin',
    );
    expect(result?.phase, ProtocolTaskPhase.succeeded);
    expect(result?.logs.length, 5);
    // conn-a 收到启动 + 5 条进度 + 终态 + 释放通知
    expect(connANotifications, greaterThanOrEqualTo(6));
    // 无关连接 conn-b 零通知
    expect(connBNotifications, 0);
    // workspaceChanges 仅在启停/释放生命周期触发，不会随 5 条进度日志线性放大
    expect(workspaceNotifications, lessThan(connANotifications));
    // taskFor 连续读取命中同一缓存快照
    expect(
      identical(
        runtime.protocolTasks.taskFor('conn-a'),
        runtime.protocolTasks.taskFor('conn-a'),
      ),
      isTrue,
    );
  });
}
