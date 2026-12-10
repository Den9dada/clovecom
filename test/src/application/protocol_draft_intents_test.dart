import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import 'package:clovecom/features/protocol_editor/protocol_editor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ProtocolDraft draft;
  late List<Map<String, dynamic>> notifications;
  setUp(() {
    notifications = [];
    draft = ProtocolDraft.create(
      id: 'draft',
      name: '测试协议',
      onChanged: () => notifications.add(draft.values),
    );
  });

  test('添加长度字段只发布协调后的状态，失败不修改草稿', () {
    draft.set('fixedLength', 12);
    notifications.clear();
    final revision = draft.revision;
    draft.addConfiguredField(
      ProtocolField(name: 'length', size: 1, role: FieldRole.length),
    );
    expect(draft.revision, revision + 1);
    expect(notifications, hasLength(1));
    expect(notifications.single['fixedLength'], isNull);
    expect(notifications.single['lengthField'], 'length');
    final value = draft.values;
    expect(
      () => draft.addConfiguredField(ProtocolField(name: 'length', size: 2)),
      throwsFormatException,
    );
    expect(draft.values, value);
    expect(notifications, hasLength(1));
  });

  test('帧长模式只通知一次，缺少长度字段仍是可修改草稿', () {
    draft.setFrameMode(ProtocolFrameMode.length);
    expect(notifications, hasLength(1));
    expect(notifications.single['fixedLength'], isNull);
    expect(notifications.single['lengthField'], '');
    draft.addConfiguredField(
      ProtocolField(name: 'length', size: 1, role: FieldRole.length),
    );
    draft.setFrameMode(ProtocolFrameMode.length);
    notifications.clear();
    draft.setFrameMode(ProtocolFrameMode.fixed);
    expect(notifications, hasLength(1));
    expect(notifications.single['fixedLength'], 1);
    expect(notifications.single['lengthField'], isNull);
  });

  test('重排后字段身份稳定，复合编辑使已有预览失效', () {
    draft.addField(ProtocolField(name: 'a', size: 1));
    draft.addField(ProtocolField(name: 'b', size: 1));
    final identity = draft.fieldIdentity(0);
    draft.moveField(0, 1);
    expect(draft.fieldIdentity(1), same(identity));
    draft.setFrameMode(ProtocolFrameMode.fixed);
    draft.testHex('01 02');
    expect(draft.preview, isNotNull);
    draft.updateField(1, {'name': 'a_renamed'});
    expect(draft.preview, isNull);
  });
}
