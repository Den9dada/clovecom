import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:clovecom_core/shared/platform/configuration_file.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../../../shared/platform/file_dialogs.dart';
import '../application/quick_command_catalog.dart';

enum _ImportMode { append, replace }

FileDialogFilter _jsonFilter(AppLocalizations? l10n) =>
    FileDialogFilter(l10n?.qcJsonFileFilter ?? 'JSON 文件', const ['json']);

Future<void> importQuickCommands({
  required BuildContext context,
  required QuickCommandCatalog catalog,
  required bool Function() isCurrent,
  required VoidCallback prepareReplacement,
}) async {
  final l10n = context.l10n;
  try {
    final picked = await FileDialogs.openFile(filter: _jsonFilter(l10n));
    if (picked == null || !context.mounted || !isCurrent()) return;
    final imported = decodeQuickCommandsJson(await picked.readAsString());
    if (!context.mounted || !isCurrent()) return;
    if (imported.isEmpty) {
      showFluentToast(l10n.qcImportEmptyToast, kind: FluentToastKind.warning);
      return;
    }
    if (catalog.commands.isEmpty) {
      catalog.replaceAll(imported);
    } else {
      final mode = await showFluentDialog<_ImportMode>(
        context: context,
        builder: (context) => FluentDialog(
          title: Text(l10n.qcImportTitle),
          content: Text(l10n.qcImportContent(imported.length)),
          actions: [
            FluentButton(
              label: l10n.commonCancel,
              variant: FluentButtonVariant.subtle,
              onPressed: () => Navigator.of(context).pop(),
            ),
            FluentButton(
              label: l10n.qcImportAppend,
              onPressed: () => Navigator.of(context).pop(_ImportMode.append),
            ),
            FluentButton(
              label: l10n.qcImportReplace,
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
    showFluentToast(
      l10n.qcImportedToast(imported.length),
      kind: FluentToastKind.success,
    );
  } catch (error) {
    if (context.mounted && isCurrent()) {
      showFluentToast(
        l10n.qcImportFailedToast('$error'),
        kind: FluentToastKind.error,
      );
    }
  }
}

Future<void> exportQuickCommands({
  required QuickCommandCatalog catalog,
  required bool Function() isCurrent,
  AppLocalizations? l10n,
}) async {
  try {
    final savePath = await FileDialogs.savePath(
      suggestedName: 'quick_commands.json',
      confirmButtonText: l10n?.qcExportConfirmButton ?? '导出快捷指令配置',
      filter: _jsonFilter(l10n),
    );
    if (savePath == null || savePath.isEmpty || !isCurrent()) return;
    final commands = catalog.commands;
    final count = commands.length;
    await replaceConfigurationFile(
      File(savePath),
      encodeQuickCommandsJson(commands),
    );
    if (isCurrent()) {
      showFluentToast(
        l10n?.qcExportedToast(count) ?? '已导出 $count 条快捷指令',
        kind: FluentToastKind.success,
      );
    }
  } catch (error) {
    if (isCurrent()) {
      showFluentToast(
        l10n?.commExportFailedToast('$error') ?? '导出失败：$error',
        kind: FluentToastKind.error,
      );
    }
  }
}
