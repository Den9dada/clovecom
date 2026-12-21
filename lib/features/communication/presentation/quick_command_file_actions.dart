import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:clovecom_core/shared/platform/configuration_file.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/platform/file_dialogs.dart';
import '../application/quick_command_catalog.dart';

enum _ImportMode { append, replace }

const _jsonFilter = FileDialogFilter('JSON 文件', ['json']);

Future<void> importQuickCommands({
  required BuildContext context,
  required QuickCommandCatalog catalog,
  required bool Function() isCurrent,
  required VoidCallback prepareReplacement,
}) async {
  try {
    final picked = await FileDialogs.openFile(filter: _jsonFilter);
    if (picked == null || !context.mounted || !isCurrent()) return;
    final imported = decodeQuickCommandsJson(await picked.readAsString());
    if (!context.mounted || !isCurrent()) return;
    if (imported.isEmpty) {
      showFluentToast('配置文件中不包含有效的快捷指令', kind: FluentToastKind.warning);
      return;
    }
    if (catalog.commands.isEmpty) {
      catalog.replaceAll(imported);
    } else {
      final mode = await showFluentDialog<_ImportMode>(
        context: context,
        builder: (context) => FluentDialog(
          title: const Text('导入快捷指令'),
          content: Text('检测到 ${imported.length} 条快捷指令，请选择导入方式：'),
          actions: [
            FluentButton(
              label: '取消',
              variant: FluentButtonVariant.subtle,
              onPressed: () => Navigator.of(context).pop(),
            ),
            FluentButton(
              label: '追加到列表',
              onPressed: () => Navigator.of(context).pop(_ImportMode.append),
            ),
            FluentButton(
              label: '覆盖当前列表',
              variant: FluentButtonVariant.accent,
              onPressed: () => Navigator.of(context).pop(_ImportMode.replace),
            ),
          ],
        ),
      );
      if (!context.mounted || !isCurrent() || mode == null) return;
      if (mode == _ImportMode.replace) {
        prepareReplacement();
        catalog.replaceAll(imported);
      } else {
        catalog.appendAll(imported);
      }
    }
    showFluentToast('已导入 ${imported.length} 条快捷指令', kind: FluentToastKind.success);
  } catch (error) {
    if (context.mounted && isCurrent()) {
      showFluentToast('导入失败：$error', kind: FluentToastKind.error);
    }
  }
}

Future<void> exportQuickCommands({
  required QuickCommandCatalog catalog,
  required bool Function() isCurrent,
}) async {
  try {
    final savePath = await FileDialogs.savePath(
      suggestedName: 'quick_commands.json',
      confirmButtonText: '导出快捷指令配置',
      filter: _jsonFilter,
    );
    if (savePath == null || savePath.isEmpty || !isCurrent()) return;
    final commands = catalog.commands;
    final count = commands.length;
    await replaceConfigurationFile(
      File(savePath),
      encodeQuickCommandsJson(commands),
    );
    if (isCurrent()) {
      showFluentToast('已导出 $count 条快捷指令', kind: FluentToastKind.success);
    }
  } catch (error) {
    if (isCurrent()) {
      showFluentToast('导出失败：$error', kind: FluentToastKind.error);
    }
  }
}
