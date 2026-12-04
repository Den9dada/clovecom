import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../shared/design_system/widgets/ds_toast.dart';
import '../../../shared/platform/configuration_file.dart';
import '../../../shared/platform/file_dialogs.dart';
import '../application/communication_sessions.dart';
import '../application/quick_commands_store.dart';

enum _ImportMode { append, replace }

const _jsonFilter = FileDialogFilter('JSON 文件', ['json']);

Future<void> importQuickCommands({
  required BuildContext context,
  required CommunicationSessions sessions,
  required bool Function() isCurrent,
  required VoidCallback prepareReplacement,
}) async {
  try {
    final picked = await FileDialogs.openFile(filter: _jsonFilter);
    if (picked == null || !context.mounted || !isCurrent()) return;
    final imported = decodeQuickCommandsJson(await picked.readAsString());
    if (!context.mounted || !isCurrent()) return;
    if (imported.isEmpty) {
      showDsToast('配置文件中不包含有效的快捷指令', kind: DsToastKind.warning);
      return;
    }
    if (sessions.quickCommands.isEmpty) {
      sessions.replaceQuickCommands(imported);
    } else {
      final mode = await showDialog<_ImportMode>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('导入快捷指令'),
          content: Text('检测到 ${imported.length} 条快捷指令，请选择导入方式：'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(_ImportMode.append),
              child: const Text('追加到列表'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_ImportMode.replace),
              child: const Text('覆盖当前列表'),
            ),
          ],
        ),
      );
      if (!context.mounted || !isCurrent() || mode == null) return;
      if (mode == _ImportMode.replace) {
        prepareReplacement();
        sessions.replaceQuickCommands(imported);
      } else {
        sessions.appendQuickCommands(imported);
      }
    }
    showDsToast('已导入 ${imported.length} 条快捷指令', kind: DsToastKind.success);
  } catch (error) {
    if (context.mounted && isCurrent()) {
      showDsToast('导入失败：$error', kind: DsToastKind.error);
    }
  }
}

Future<void> exportQuickCommands({
  required CommunicationSessions sessions,
  required bool Function() isCurrent,
}) async {
  try {
    final savePath = await FileDialogs.savePath(
      suggestedName: 'quick_commands.json',
      confirmButtonText: '导出快捷指令配置',
      filter: _jsonFilter,
    );
    if (savePath == null || savePath.isEmpty || !isCurrent()) return;
    final commands = sessions.quickCommands;
    final count = commands.length;
    await replaceConfigurationFile(
      File(savePath),
      encodeQuickCommandsJson(commands),
    );
    if (isCurrent()) {
      showDsToast('已导出 $count 条快捷指令', kind: DsToastKind.success);
    }
  } catch (error) {
    if (isCurrent()) showDsToast('导出失败：$error', kind: DsToastKind.error);
  }
}
