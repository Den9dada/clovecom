import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clovecom/features/communication/application/communication_runtime.dart';
import 'package:clovecom/features/communication/application/communication_sessions.dart';
import 'package:clovecom/features/communication/application/quick_commands_store.dart';
import 'package:clovecom/features/communication/domain/serial_port_model.dart';
import 'package:clovecom/features/communication/presentation/quick_command_file_actions.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _QuickCommandDialogs extends FileSelectorPlatform {
  final selection = Completer<XFile?>();
  FileSaveLocation? output;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) => selection.future;

  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async => output;
}

void main() {
  late CommunicationSessions sessions;
  late _QuickCommandDialogs dialogs;
  const current = SessionQuickCommand(name: '现有指令', payload: '01');

  setUp(() {
    final runtime = CommunicationRuntime();
    sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
    );
    final previous = FileSelectorPlatform.instance;
    dialogs = _QuickCommandDialogs();
    FileSelectorPlatform.instance = dialogs;
    addTearDown(() async {
      FileSelectorPlatform.instance = previous;
      sessions.dispose();
      await runtime.dispose();
    });
  });

  testWidgets('切换工作区后丢弃仍在打开对话框中的导入', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (value) {
            context = value;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    sessions.replaceQuickCommands([current]);
    await tester.runAsync(() async {
      var isCurrent = true;
      final importing = importQuickCommands(
        context: context,
        sessions: sessions,
        isCurrent: () => isCurrent,
        prepareReplacement: () => fail('旧工作区不应准备覆盖'),
      );
      isCurrent = false;
      dialogs.selection.complete(
        XFile.fromData(
          Uint8List.fromList(utf8.encode('[{"name":"外部指令","payload":"02"}]')),
          name: 'quick_commands.json',
        ),
      );
      await importing;
    });
    expect(find.text('导入快捷指令'), findsNothing);
    expect(sessions.quickCommands, [current]);
  });

  test('导出覆盖已有文件并写入当前版本的配置', () async {
    final directory = await Directory.systemTemp.createTemp(
      'clovecom-quick-export-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File.fromUri(directory.uri.resolve('quick_commands.json'));
    await file.writeAsString('旧文件内容');
    dialogs.output = FileSaveLocation(file.path);
    sessions.replaceQuickCommands([current]);

    await exportQuickCommands(sessions: sessions, isCurrent: () => true);

    final result = decodeQuickCommandsJson(await file.readAsString());
    expect(result.single.toJson(), current.toJson());
    expect(await directory.list().length, 1);
  });
}
