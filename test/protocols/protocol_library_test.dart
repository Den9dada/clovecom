import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:clovecom/features/protocol_editor/application/drafts.dart';
import 'package:clovecom/features/lua/lua.dart';
import 'package:clovecom/features/protocol_editor/protocol_editor.dart';
import 'package:clovecom/features/protocol_editor/application/lua_runtime.dart';
import 'package:clovecom/features/protocol_editor/application/raw_binary_lua_source.dart';
import 'package:clovecom/features/protocol_editor/application/raw_binary_receive_lua_source.dart';
import 'package:clovecom/features/protocol_editor/application/ymodem_lua_source.dart';
import 'package:clovecom/features/protocol_editor/application/ymodem_receive_lua_source.dart';

class CountingRuntime extends LuaRuntime {
  int validateCalls = 0;
  List<ScriptDiagnostic> nextResult = const [];

  @override
  Future<List<ScriptDiagnostic>> validate(InteractionProtocol protocol) async {
    validateCalls++;
    return nextResult;
  }
}

void main() {
  test('首次初始化预置四份内置脚本，落盘重开删除后不会再次补回', () async {
    final dir = await Directory.systemTemp.createTemp(
      'clovecom-protocol-seed-',
    );
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/library.json');
    final app = ProtocolLibrary();
    await app.initialize(file: file);
    expect(app.savedInteractions, hasLength(4));
    expect(
      app.savedInteractions.map((p) => p.source),
      containsAll([
        ymodemLuaSource,
        ymodemReceiveLuaSource,
        rawBinaryLuaSource,
        rawBinaryReceiveLuaSource,
      ]),
    );
    final workspace = LuaWorkspaceService(
      scriptStore: app.scriptStore,
      runtime: app.runtime,
      activeInteractionLeaseHolders: app.activeLeaseHolders,
    )..syncFromStore();
    for (final item in app.savedInteractions.toList()) {
      await workspace.deleteInteraction(item.id);
    }
    workspace.dispose();
    final reopened = ProtocolLibrary();
    await reopened.initialize(file: file);
    expect(reopened.savedInteractions, isEmpty);
    final persisted = jsonDecode(await file.readAsString());
    expect(persisted, {
      'version': 7,
      'protocols': [],
    });
    final manifest = jsonDecode(
      await File('${dir.path}/scripts/manifest.json').readAsString(),
    ) as Map<String, dynamic>;
    final storedInteractions = (manifest['scripts'] as List)
        .cast<Map<String, dynamic>>()
        .where((item) => item['category'] == 'interaction')
        .toList();
    expect(storedInteractions, isEmpty);
    app.dispose();
    reopened.dispose();
  });

  test('保存失败保留草稿和旧持久化版本', () async {
    var fail = false;
    final app = ProtocolLibrary(
      persist: (_) async {
        if (fail) throw StateError('磁盘写入失败');
      },
    );
    await app.initialize();
    final d = app.createProtocol('测试解析协议');
    d.addField(
      ProtocolField(name: '头', size: 1, role: FieldRole.header, fixed: [0xAA]),
    );
    d.addField(
      ProtocolField(
        name: '尾',
        size: 1,
        role: FieldRole.tail,
        fromEnd: true,
        fixed: [0x55],
      ),
    );
    await app.saveProtocol(d.id);
    final saved = app.savedProtocol(d.id)!;
    d.set('name', '测试解析协议-改');
    fail = true;
    await expectLater(app.saveProtocol(d.id), throwsStateError);
    expect(d.isDirty, isTrue);
    expect(app.savedProtocol(d.id)!.name, saved.name);
    expect(app.operation, isNull);
    app.dispose();
  });

  test('校验通过的脚本持久化摘要，未改动前（含重启后）不再重复校验；改动后自动重验', () async {
    final dir = await Directory.systemTemp.createTemp(
      'clovecom-protocol-cache-',
    );
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/library.json');

    final runtime1 = CountingRuntime();
    final app1 = ProtocolLibrary(runtime: runtime1);
    await app1.initialize(file: file);
    final id = app1.savedInteractions.first.id;

    // 首次获取租约触发一次真实校验
    final lease1 = await app1.acquireInteractionLease(
      id,
      holder: '会话 COM1',
    );
    expect(runtime1.validateCalls, 1);
    expect(app1.isInteractionValidated(id), isTrue);
    lease1.release();

    // 同一摘要再次获取租约，不再调用 runtime.validate
    final lease2 = await app1.acquireInteractionLease(
      id,
      holder: '会话 TCP1',
    );
    expect(runtime1.validateCalls, 1);
    lease2.release();
    app1.dispose();

    // 模拟重启重新加载，校验缓存仍然有效
    final runtime2 = CountingRuntime();
    final app2 = ProtocolLibrary(runtime: runtime2);
    await app2.initialize(file: file);
    final workspace2 = LuaWorkspaceService(
      scriptStore: app2.scriptStore,
      runtime: runtime2,
      activeInteractionLeaseHolders: app2.activeLeaseHolders,
    )..syncFromStore();
    expect(app2.isInteractionValidated(id), isTrue);
    expect(workspace2.interaction(id).runnable, isTrue);
    final lease3 = await app2.acquireInteractionLease(
      id,
      holder: '会话 UDP1',
    );
    expect(runtime2.validateCalls, 0);
    lease3.release();

    // 修改并保存新版本后缓存失效，再次获取租约会重新校验
    final draft = workspace2.interaction(id);
    draft.setSource('${draft.source}\n-- 改动');
    await workspace2.saveInteraction(id);
    expect(app2.isInteractionValidated(id), isFalse);
    final lease4 = await app2.acquireInteractionLease(
      id,
      holder: '会话 COM2',
    );
    expect(runtime2.validateCalls, 1);
    lease4.release();
    workspace2.dispose();
    app2.dispose();
  });

  test('活跃租约固定快照并阻止删除，静态引用检查与删除事件广播同步生效', () async {
    final runtime = CountingRuntime();
    final app = ProtocolLibrary(runtime: runtime);
    await app.initialize();
    final workspace = LuaWorkspaceService(
      scriptStore: app.scriptStore,
      runtime: runtime,
      activeInteractionLeaseHolders: app.activeLeaseHolders,
    )..syncFromStore();
    final id = app.savedInteractions.first.id;
    final deletedEvents = <ProtocolDeletedEvent>[];
    final sub = app.onProtocolDeleted.listen(deletedEvents.add);
    addTearDown(sub.cancel);

    final lease = await app.acquireInteractionLease(
      id,
      holder: '会话 COM3',
    );
    final oldDigest = lease.protocol.digest;
    expect(app.isLeased(id), isTrue);
    expect(app.isReferenced(id), isTrue);

    // 编辑并保存新版本不影响在途租约持有的快照
    final draft = workspace.interaction(id);
    draft.setSource('${draft.source}\n-- 新版');
    await workspace.saveInteraction(id);
    expect(lease.protocol.digest, oldDigest);

    // 活跃租约期间禁止删除，报错不含旧“升级页”字样且包含持有方名称
    await expectLater(
      workspace.deleteInteraction(id),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          allOf(contains('会话 COM3'), isNot(contains('升级页'))),
        ),
      ),
    );
    lease.release();
    expect(app.isLeased(id), isFalse);

    // 静态引用标记：isReferenced 返回 true，但不阻止二次确认后的删除，删除后广播事件
    var referenced = true;
    final unregister = app.registerReferenceCheck(
      (pid) => referenced && pid == id,
    );
    expect(app.isReferenced(id), isTrue);
    await workspace.deleteInteraction(id);
    await Future<void>.delayed(Duration.zero);
    expect(deletedEvents, hasLength(1));
    expect(deletedEvents.single.id, id);
    expect(deletedEvents.single.isInteraction, isTrue);
    unregister();
    workspace.dispose();
    app.dispose();
  });

  test('协议库对外暴露已保存解析协议及编解码能力，删除后同步广播', () async {
    final app = ProtocolLibrary();
    await app.initialize();
    final draft = app.createProtocol('通用控制帧');
    draft.addConfiguredField(
      ProtocolField(
        name: 'head',
        size: 2,
        role: FieldRole.header,
        type: FieldType.bytes,
        fixed: const [0xAA, 0x55],
      ),
    );
    draft.addConfiguredField(
      ProtocolField(name: 'cmd', size: 1, sampleValue: '10'),
    );
    draft.addConfiguredField(
      ProtocolField(name: 'value', size: 2, sampleValue: '258'),
    );
    draft.addConfiguredField(
      ProtocolField(name: 'crc', size: 2, role: FieldRole.checksum),
    );
    draft.set('checksum', ChecksumKind.crc16Modbus.name);
    draft.setFrameMode(ProtocolFrameMode.fixed);
    await app.saveProtocol(draft.id);

    expect(app.savedProtocols, hasLength(1));
    final wire = app.encodeFrame(
      draft.id,
      fieldValues: const {'cmd': '7', 'value': '513'},
    );
    final batch = app.createDecoder(draft.id).add(wire, endOfDatagram: true);
    expect(batch.errors, isEmpty);
    expect(batch.frames, hasLength(1));
    expect(batch.frames.single.values['cmd'], 7);
    expect(batch.frames.single.values['value'], 513);

    final deleted = <ProtocolDeletedEvent>[];
    final sub = app.onProtocolDeleted.listen(deleted.add);
    addTearDown(sub.cancel);
    await app.deleteProtocol(draft.id);
    await Future<void>.delayed(Duration.zero);
    expect(app.savedProtocol(draft.id), isNull);
    expect(deleted.single.id, draft.id);
    expect(deleted.single.isInteraction, isFalse);
    app.dispose();
  });
}
