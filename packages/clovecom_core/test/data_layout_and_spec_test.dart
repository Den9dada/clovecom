import 'dart:io';

import 'package:clovecom_core/clovecom_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test('ClovecomDataLayout 提供统一数据目录文件布局', () {
    final root = Directory(p.join('tmp', 'clovecom-data'));
    final layout = ClovecomDataLayout(root);
    expect(layout.scriptsDirectory.path, p.join(root.path, 'scripts'));
    expect(
      layout.protocolsLibraryFile.path,
      p.join(root.path, 'protocols', 'library-v7.json'),
    );
    expect(
      layout.connectionsFile.path,
      p.join(root.path, 'communication_connections-v3.json'),
    );
    expect(
      layout.sessionsLayoutFile.path,
      p.join(root.path, 'communication_sessions-v2.json'),
    );
    expect(
      layout.quickCommandsFile.path,
      p.join(root.path, 'quick_commands.json'),
    );
  });

  test('formatHexBytes 规范化并格式化字节序列', () {
    expect(formatHexBytes(const []), '');
    expect(formatHexBytes(const [0x01, 0x0A, 0x1FF]), '01 0A FF');
  });

  test('resolveParserSpec 与 resolveGeneralScriptSpec 按 ID、名称或文件路径解析', () async {
    final dir = await Directory.systemTemp.createTemp('clovecom-spec-test-');
    addTearDown(() => dir.delete(recursive: true));

    final library = ProtocolLibrary();
    addTearDown(library.dispose);
    await library.initialize();

    final draft = library.createProtocol('电机协议');
    draft.addField(
      ProtocolField(name: '头', size: 1, role: FieldRole.header, fixed: [0xAA]),
    );
    draft.addField(
      ProtocolField(
        name: '尾',
        size: 1,
        role: FieldRole.tail,
        fromEnd: true,
        fixed: [0x55],
      ),
    );
    await library.saveProtocol(draft.id);

    expect(library.resolveParserSpec(draft.id).id, draft.id);
    expect(library.resolveParserSpec('电机协议').id, draft.id);
    expect(() => library.resolveParserSpec('不存在'), throwsArgumentError);

    final general = library.scriptStore
        .listByCategory(LuaScriptCategory.general)
        .first;
    final byId = await library.scriptStore.resolveGeneralScriptSpec(general.id);
    expect(byId.name, general.name);
    final byName = await library.scriptStore.resolveGeneralScriptSpec(
      general.name,
    );
    expect(byName.source, general.source);

    final scriptFile = File(p.join(dir.path, 'demo.lua'));
    await scriptFile.writeAsString('print("ok")');
    final byFile = await library.scriptStore.resolveGeneralScriptSpec(
      scriptFile.path,
    );
    expect(byFile.source, 'print("ok")');
    await expectLater(
      library.scriptStore.resolveGeneralScriptSpec('no-such-script'),
      throwsArgumentError,
    );
  });
}
