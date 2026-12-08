import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../application/communication_sessions.dart';
import '../../application/session_export.dart';
import '../../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../../shared/design_system/widgets/ds_toast.dart';
import '../../../../shared/platform/file_dialogs.dart';

const _compactMenuButtonStyle = ButtonStyle(
  minimumSize: WidgetStatePropertyAll(Size(0, 30)),
  padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 10)),
  visualDensity: VisualDensity.compact,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
  ),
  side: WidgetStatePropertyAll(BorderSide.none),
  overlayColor: WidgetStatePropertyAll(Colors.transparent),
);

/// 构造统一风格的右键命令菜单项。
Widget sessionMenuCommand(
  String label,
  VoidCallback? onPressed, {
  SingleActivator? shortcut,
}) => ExcludeSemantics(
  child: MenuItemButton(
    requestFocusOnHover: false,
    style: _compactMenuButtonStyle,
    onPressed: onPressed,
    shortcut: shortcut,
    child: Text(label),
  ),
);

/// 构造统一风格的可选中菜单项（无复选框，选中后高亮列表项；默认点击不关闭菜单，便于连续切换）。
Widget sessionMenuCheck(
  String label,
  bool value,
  VoidCallback onToggle, {
  Key? key,
  bool closeOnActivate = false,
}) => _SelectableSessionMenuItem(
  itemKey: key,
  label: label,
  selected: value,
  closeOnActivate: closeOnActivate,
  onPressed: onToggle,
);

class _SelectableSessionMenuItem extends StatelessWidget {
  const _SelectableSessionMenuItem({
    required this.label,
    required this.selected,
    required this.closeOnActivate,
    required this.onPressed,
    this.itemKey,
  });

  final Key? itemKey;
  final String label;
  final bool selected;
  final bool closeOnActivate;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ExcludeSemantics(
      child: MenuItemButton(
        key: itemKey,
        requestFocusOnHover: false,
        closeOnActivate: closeOnActivate,
        onPressed: onPressed,
        style: _compactMenuButtonStyle.copyWith(
          foregroundColor: WidgetStatePropertyAll(
            selected ? tokens.accentPrimary : tokens.textPrimary,
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (selected) {
              if (states.contains(WidgetState.pressed) ||
                  states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.focused)) {
                return tokens.accentPrimary.withValues(
                  alpha: tokens.isDark ? 0.22 : 0.18,
                );
              }
              return tokens.accentSubtle;
            }
            if (states.contains(WidgetState.pressed)) return tokens.bgActive;
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)) {
              return tokens.bgHover;
            }
            return Colors.transparent;
          }),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? tokens.accentPrimary : tokens.textPrimary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// 构造统一风格的右键二级子菜单。
Widget sessionSubmenu(String label, List<Widget> menuChildren) =>
    ExcludeSemantics(
      child: SubmenuButton(
        style: _compactMenuButtonStyle,
        menuChildren: [
          for (final item in menuChildren) ExcludeSemantics(child: item),
        ],
        child: Text(label),
      ),
    );

/// 统一的原始会话历史导出流程（调试模式与终端模式共用）。
Future<void> exportSessionRawHistory({
  required OpenCommunicationSession session,
  required SessionExportFormat format,
  required bool Function() isMounted,
}) async {
  final ext = format.extension;
  final destination = await FileDialogs.savePath(
    suggestedName: 'session_${session.id}.$ext',
    filter: FileDialogFilter(format.label, [ext]),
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
/// 2. 会话模式（调试 / 终端切换）与模式专属选项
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
  ValueChanged<SessionViewMode>? onModeChanged,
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

    // 二、会话模式与模式专属选项
    if (onModeChanged != null || modeSpecificItems.isNotEmpty) ...[
      const Divider(),
      if (onModeChanged != null)
        sessionSubmenu('会话模式', [
          sessionMenuCheck(
            '调试',
            display.mode == SessionViewMode.debug,
            () => onModeChanged(SessionViewMode.debug),
            key: ValueKey('session-mode-debug-${session.id}'),
            closeOnActivate: true,
          ),
          sessionMenuCheck(
            '终端',
            display.mode == SessionViewMode.terminal,
            () => onModeChanged(SessionViewMode.terminal),
            key: ValueKey('session-mode-terminal-${session.id}'),
            closeOnActivate: true,
          ),
        ]),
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

    // 四、导出与历史（双模式共享）
    const Divider(height: 6),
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
