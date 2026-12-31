import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../../../shared/platform/file_dialogs.dart';
import '../../application/communication_sessions.dart';
import '../../application/session_export.dart';
import 'session_pane_scope.dart';

String? _formatShortcut(SingleActivator? shortcut) {
  if (shortcut == null) return null;
  final parts = <String>[
    if (shortcut.control) 'Ctrl',
    if (shortcut.alt) 'Alt',
    if (shortcut.shift) 'Shift',
    if (shortcut.meta) 'Meta',
    shortcut.trigger.keyLabel.isNotEmpty
        ? shortcut.trigger.keyLabel
        : shortcut.trigger.debugName ?? '',
  ];
  return parts.where((p) => p.isNotEmpty).join('+');
}

/// 构造统一风格的右键命令菜单项。
FluentMenuEntry<void> sessionMenuCommand(
  String label,
  VoidCallback? onPressed, {
  SingleActivator? shortcut,
  Key? key,
}) {
  final shortcutLabel = _formatShortcut(shortcut);
  return FluentMenuItem<void>(
    key: key,
    label: label,
    enabled: onPressed != null,
    onTap: onPressed,
    trailing: shortcutLabel != null
        ? Text(
            shortcutLabel,
            style: fluentText(size: FluentFontSizes.bodySm),
          )
        : null,
  );
}

/// 构造统一风格的可选中菜单项（选中后高亮列表项；默认点击不关闭菜单，便于连续切换）。
FluentMenuEntry<void> sessionMenuCheck(
  String label,
  bool value,
  VoidCallback onToggle, {
  Key? key,
  bool closeOnActivate = false,
}) => FluentMenuItem<void>(
  key: key,
  label: label,
  selected: value,
  closeOnActivate: closeOnActivate,
  onTap: onToggle,
);

/// 构造统一风格的右键二级子菜单。
FluentMenuEntry<void> sessionSubmenu(
  String label,
  List<FluentMenuEntry<void>> menuChildren,
) => FluentMenuSubmenu<void>(
  label: label,
  children: menuChildren,
);

String _exportFormatLabel(SessionExportFormat fmt, AppLocalizations? l10n) =>
    switch (fmt) {
      SessionExportFormat.jsonl => l10n?.commExportJsonl ?? fmt.label,
      SessionExportFormat.text => l10n?.commExportText ?? fmt.label,
      SessionExportFormat.binaryAll => l10n?.commExportBinaryAll ?? fmt.label,
      SessionExportFormat.binaryRxOnly => l10n?.commExportBinaryRx ?? fmt.label,
    };

/// 统一的原始会话历史导出流程（调试模式与终端模式共用）。
Future<void> exportSessionRawHistory({
  required OpenCommunicationSession session,
  required SessionExportFormat format,
  required bool Function() isMounted,
  AppLocalizations? l10n,
}) async {
  final ext = format.extension;
  final destination = await FileDialogs.savePath(
    suggestedName: 'session_${session.id}.$ext',
    filter: FileDialogFilter(_exportFormatLabel(format, l10n), [ext]),
  );
  if (destination == null || !isMounted() || session.closed) return;
  try {
    final display = session.display;
    final bytes = await exportSessionLog(
      session,
      File(destination),
      format: format,
      hex: display.hex || display.hexAscii,
      encoding: display.encoding,
    );
    if (isMounted()) {
      showFluentToast(
        l10n?.commExportDoneToast(bytes) ?? '导出完成（$bytes B）',
        kind: FluentToastKind.success,
      );
    }
  } catch (error) {
    if (isMounted()) {
      showFluentToast(
        l10n?.commExportFailedToast('$error') ?? '导出失败：$error',
        kind: FluentToastKind.error,
      );
    }
  }
}

/// 统一构建双模式共享的右键菜单骨架。
///
/// 分区顺序固定为：
/// 1. 剪贴板与检索（模式注入）
/// 2. 会话模式（调试 / 终端切换）与模式专属选项
/// 3. 外观与缩放（左边距栏 + 字号缩放，双模式统一）
/// 4. 传输、导出与历史（串口文件传输 + 导出 + 清理/复位 + 恢复记录）
/// 5. 会话组布局
List<FluentMenuEntry<void>> buildSessionContextMenu({
  AppLocalizations? l10n,
  required OpenCommunicationSession session,
  required List<FluentMenuEntry<void>> clipboardAndSearchItems,
  required List<FluentMenuEntry<void>> modeSpecificItems,
  required bool includeDirectionMarks,
  required void Function(VoidCallback mutate) onMutateGutter,
  required ValueChanged<double> onZoomDelta,
  required ValueChanged<SessionExportFormat> onExportRawHistory,
  required List<FluentMenuEntry<void>> clearItems,
  required VoidCallback onRecoverHistory,
  ValueChanged<SessionViewMode>? onModeChanged,
  List<FluentMenuEntry<void>> terminalExportItems = const [],
  SessionLayoutActions? layoutActions,
  List<FluentMenuEntry<void>> layoutMenu = const [],
}) {
  final display = session.display;
  final resolvedLayoutMenu = layoutMenu.isNotEmpty
      ? layoutMenu
      : layoutActions == null
      ? const <FluentMenuEntry<void>>[]
      : buildSessionLayoutMenu(layoutActions, l10n: l10n);
  final rawExportItems = <FluentMenuEntry<void>>[
    for (final fmt in SessionExportFormat.values)
      sessionMenuCommand(
        _exportFormatLabel(fmt, l10n),
        () => onExportRawHistory(fmt),
      ),
  ];

  return [
    // 一、剪贴板与检索
    ...clipboardAndSearchItems,

    // 二、会话模式与模式专属选项
    if (onModeChanged != null || modeSpecificItems.isNotEmpty) ...[
      const FluentMenuDivider(),
      if (onModeChanged != null)
        sessionSubmenu(l10n?.commMenuSessionMode ?? '会话模式', [
          sessionMenuCheck(
            l10n?.commModeDebug ?? '调试',
            display.mode == SessionViewMode.debug,
            () => onModeChanged(SessionViewMode.debug),
            key: ValueKey('session-mode-debug-${session.id}'),
            closeOnActivate: true,
          ),
          sessionMenuCheck(
            l10n?.commModeTerminal ?? '终端',
            display.mode == SessionViewMode.terminal,
            () => onModeChanged(SessionViewMode.terminal),
            key: ValueKey('session-mode-terminal-${session.id}'),
            closeOnActivate: true,
          ),
        ]),
      ...modeSpecificItems,
    ],

    // 三、外观与缩放（双模式共享）
    const FluentMenuDivider(),
    sessionSubmenu(l10n?.commMenuGutter ?? '左边距栏', [
      sessionMenuCheck(
        l10n?.commMenuGutterBlank ?? '空白',
        display.gutterPadding,
        () => onMutateGutter(
          () => display.gutterPadding = !display.gutterPadding,
        ),
      ),
      sessionMenuCheck(
        l10n?.commMenuGutterLineNo ?? '行号',
        display.lineNumbers,
        () => onMutateGutter(() => display.lineNumbers = !display.lineNumbers),
      ),
      if (includeDirectionMarks) ...[
        sessionMenuCheck(
          l10n?.commMenuGutterSymbol ?? '符号',
          display.directionMarks,
          () => onMutateGutter(
            () => display.directionMarks = !display.directionMarks,
          ),
        ),
        sessionMenuCheck(
          l10n?.commMenuGutterArrows ?? '使用收发箭头',
          display.directionArrows,
          () => onMutateGutter(
            () => display.directionArrows = !display.directionArrows,
          ),
        ),
      ],
      sessionMenuCheck(
        l10n?.commMenuGutterTimestamp ?? '时间戳',
        display.timestamps,
        () => onMutateGutter(() => display.timestamps = !display.timestamps),
      ),
      sessionMenuCheck(
        l10n?.commMenuGutterTimestampMs ?? '时间戳显示毫秒',
        display.timestampMillis,
        () => onMutateGutter(
          () => display.timestampMillis = !display.timestampMillis,
        ),
      ),
      sessionMenuCheck(
        l10n?.commMenuGutterWidePadding ?? '加宽左侧空白',
        display.wideGutterPadding,
        () => onMutateGutter(() {
          display.gutterPadding = true;
          display.wideGutterPadding = !display.wideGutterPadding;
        }),
      ),
    ]),
    sessionSubmenu(l10n?.commMenuFontZoom ?? '字号缩放', [
      sessionMenuCommand(l10n?.commMenuZoomIn ?? '放大字号', () => onZoomDelta(1)),
      sessionMenuCommand(
        l10n?.commMenuZoomOut ?? '缩小字号',
        () => onZoomDelta(-1),
      ),
      sessionMenuCommand(
        l10n?.commMenuZoomReset ?? '重置字号',
        () => onZoomDelta(13 - display.fontSize),
      ),
    ]),

    // 四、导出与历史（双模式共享）
    const FluentMenuDivider(),
    sessionSubmenu(l10n?.commonExport ?? '导出', [
      if (terminalExportItems.isNotEmpty) ...[
        ...terminalExportItems,
        const FluentMenuDivider(),
      ],
      ...rawExportItems,
    ]),
    ...clearItems,
    if (session.history.error != null)
      sessionMenuCommand(
        l10n?.commMenuRecoverHistory ?? '恢复记录',
        onRecoverHistory,
      ),

    // 五、工作区布局
    if (resolvedLayoutMenu.isNotEmpty) ...[
      const FluentMenuDivider(),
      sessionSubmenu(
        l10n?.commMenuSessionLayout ?? '会话组布局',
        resolvedLayoutMenu,
      ),
    ],
  ];
}

/// 根据会话组语义布局契约构建「会话组布局」右键子菜单。
List<FluentMenuEntry<void>> buildSessionLayoutMenu(
  SessionLayoutActions actions, {
  AppLocalizations? l10n,
}) => [
  FluentMenuItem<void>(
    label: actions.focusMode
        ? (l10n?.commExitFocusTooltip ?? '退出专注模式 (F11)')
        : (l10n?.commMenuFocusMode ?? '专注模式 (F11)'),
    onTap: actions.onToggleFocusMode,
  ),
  FluentMenuItem<void>(
    label: l10n?.commMenuSplitRight ?? '向右拆分',
    enabled: actions.canSplit && actions.onSplitRight != null,
    onTap: actions.canSplit ? actions.onSplitRight : null,
  ),
  FluentMenuItem<void>(
    label: l10n?.commMenuSplitDown ?? '向下拆分',
    enabled: actions.canSplit && actions.onSplitDown != null,
    onTap: actions.canSplit ? actions.onSplitDown : null,
  ),
  FluentMenuItem<void>(
    label: l10n?.commMenuMergeGroups ?? '合并会话组',
    enabled: actions.canMerge && actions.onMerge != null,
    onTap: actions.canMerge ? actions.onMerge : null,
  ),
];
