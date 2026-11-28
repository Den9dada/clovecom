import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart' as file_selector;
import 'package:material_ui/material_ui.dart';

import '../../src/application/communication_sessions.dart';
import '../../src/application/session_export.dart';
import '../../ui/widgets/ds_toast.dart';

const _compactMenuButtonStyle = ButtonStyle(
  minimumSize: WidgetStatePropertyAll(Size(0, 30)),
  padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
  visualDensity: VisualDensity.compact,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// 构造统一风格的右键命令菜单项。
Widget sessionMenuCommand(String label, VoidCallback? onPressed) =>
    MenuItemButton(
      style: _compactMenuButtonStyle,
      onPressed: onPressed,
      child: Text(label),
    );

/// 构造统一风格的右键复选菜单项（点击不关闭菜单，便于连续勾选项）。
Widget sessionMenuCheck(String label, bool value, VoidCallback onToggle) =>
    CheckboxMenuButton(
      style: _compactMenuButtonStyle,
      closeOnActivate: false,
      value: value,
      onChanged: (_) => onToggle(),
      child: Text(label),
    );

/// 构造统一风格的右键二级子菜单。
Widget sessionSubmenu(String label, List<Widget> menuChildren) => SubmenuButton(
  style: _compactMenuButtonStyle,
  menuChildren: menuChildren,
  child: Text(label),
);

/// 统一的原始会话历史导出流程（调试模式与终端模式共用）。
Future<void> exportSessionRawHistory({
  required OpenCommunicationSession session,
  required SessionExportFormat format,
  required bool Function() isMounted,
}) async {
  final ext = format.extension;
  final destination = await file_selector.getSaveLocation(
    suggestedName: 'session_${session.id}.$ext',
    acceptedTypeGroups: [
      file_selector.XTypeGroup(label: format.label, extensions: [ext]),
    ],
  );
  if (destination == null || !isMounted() || session.closed) return;
  try {
    final display = session.display;
    final bytes = await exportSessionLog(
      session,
      File(destination.path),
      format: format,
      hex: display.hex || display.hexAscii,
      encoding: display.encoding,
    );
    if (isMounted()) {
      showDsToast('导出完成（$bytes B）', kind: DsToastKind.success);
    }
  } catch (error) {
    if (isMounted()) {
      showDsToast('导出失败：$error', kind: DsToastKind.error);
    }
  }
}

/// 统一构建双模式共享的右键菜单骨架。
///
/// 分区顺序固定为：
/// 1. 剪贴板与检索（模式注入）
/// 2. 模式专属选项（模式注入）
/// 3. 外观与缩放（左边距栏 + 字号缩放，双模式统一）
/// 4. 传输、导出与历史（串口文件传输 + 导出 + 清理/复位 + 恢复记录）
/// 5. 会话组布局
List<Widget> buildSessionContextMenu({
  required OpenCommunicationSession session,
  required List<Widget> clipboardAndSearchItems,
  required List<Widget> modeSpecificItems,
  required bool includeDirectionMarks,
  required void Function(VoidCallback mutate) onMutateGutter,
  required ValueChanged<double> onZoomDelta,
  required ValueChanged<SessionExportFormat> onExportRawHistory,
  required List<Widget> clearItems,
  required VoidCallback onRecoverHistory,
  List<Widget> fileTransferItems = const [],
  List<Widget> terminalExportItems = const [],
  List<Widget> layoutMenu = const [],
}) {
  final display = session.display;
  final rawExportItems = <Widget>[
    for (final fmt in SessionExportFormat.values)
      sessionMenuCommand(fmt.label, () => onExportRawHistory(fmt)),
  ];

  return [
    // 一、剪贴板与检索
    ...clipboardAndSearchItems,

    // 二、模式专属选项
    if (modeSpecificItems.isNotEmpty) ...[
      const Divider(),
      ...modeSpecificItems,
    ],

    // 三、外观与缩放（双模式共享）
    const Divider(height: 6),
    sessionSubmenu('左边距栏', [
      sessionMenuCheck(
        '空白',
        display.gutterPadding,
        () => onMutateGutter(
          () => display.gutterPadding = !display.gutterPadding,
        ),
      ),
      sessionMenuCheck(
        '行号',
        display.lineNumbers,
        () => onMutateGutter(() => display.lineNumbers = !display.lineNumbers),
      ),
      if (includeDirectionMarks) ...[
        sessionMenuCheck(
          '符号',
          display.directionMarks,
          () => onMutateGutter(
            () => display.directionMarks = !display.directionMarks,
          ),
        ),
        sessionMenuCheck(
          '使用收发箭头',
          display.directionArrows,
          () => onMutateGutter(
            () => display.directionArrows = !display.directionArrows,
          ),
        ),
      ],
      sessionMenuCheck(
        '时间戳',
        display.timestamps,
        () => onMutateGutter(() => display.timestamps = !display.timestamps),
      ),
      sessionMenuCheck(
        '时间戳显示毫秒',
        display.timestampMillis,
        () => onMutateGutter(
          () => display.timestampMillis = !display.timestampMillis,
        ),
      ),
      sessionMenuCheck(
        '加宽左侧空白',
        display.wideGutterPadding,
        () => onMutateGutter(() {
          display.gutterPadding = true;
          display.wideGutterPadding = !display.wideGutterPadding;
        }),
      ),
    ]),
    sessionSubmenu('字号缩放', [
      sessionMenuCommand('放大字号', () => onZoomDelta(1)),
      sessionMenuCommand('缩小字号', () => onZoomDelta(-1)),
      sessionMenuCommand('重置字号', () => onZoomDelta(13 - display.fontSize)),
    ]),

    // 四、传输、导出与历史（双模式共享）
    const Divider(height: 6),
    if (fileTransferItems.isNotEmpty)
      sessionSubmenu('文件传输', fileTransferItems),
    sessionSubmenu('导出', [
      if (terminalExportItems.isNotEmpty) ...[
        ...terminalExportItems,
        const Divider(height: 6),
      ],
      ...rawExportItems,
    ]),
    ...clearItems,
    if (session.history.error != null)
      sessionMenuCommand('恢复记录', onRecoverHistory),

    // 五、工作区布局
    if (layoutMenu.isNotEmpty) ...[
      const Divider(height: 6),
      sessionSubmenu('会话组布局', layoutMenu),
    ],
  ];
}
