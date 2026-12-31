import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../application/communication_sessions.dart';
import '../../application/debug_session_controller.dart';
import 'session_context_menu.dart';
import 'session_pane_scope.dart';
import 'session_shortcuts.dart';

enum DebugDisplayToggle { wrap, hideReceive, follow }

List<FluentMenuEntry<void>> buildDebugSessionMenu({
  AppLocalizations? l10n,
  required OpenCommunicationSession session,
  required DebugSessionController debug,
  required VoidCallback? copy,
  required String? frameProtocolName,
  required bool showClearShortcut,
  required VoidCallback toggleSearch,
  required VoidCallback togglePause,
  required ValueChanged<DebugDisplayToggle> toggleDisplay,
  required void Function(VoidCallback) updateDisplay,
  required void Function(VoidCallback) updateGutter,
  required ValueChanged<double> zoom,
  required Future<void> Function() chooseProtocol,
  required String? Function(String raw) updateFrameGap,
  required Future<void> Function() clearHistory,
  required bool Function() isMounted,
  SessionLayoutActions? layoutActions,
  List<FluentMenuEntry<void>> layoutMenu = const [],
  ValueChanged<SessionViewMode>? onModeChanged,
}) {
  final display = session.display;
  final backlog = debug.pausedBacklog;
  final formats = [
    (l10n?.commFormatText ?? '文本', false, false),
    ('HEX', true, false),
    (l10n?.commFormatHexAscii ?? 'HEX+ASCII（并排对照）', false, true),
  ];
  return buildSessionContextMenu(
    l10n: l10n,
    session: session,
    clipboardAndSearchItems: [
      sessionMenuCommand(l10n?.commonCopy ?? '复制', copy),
      sessionMenuCommand(
        debug.searchVisible
            ? (l10n?.commSearchCloseTooltip ?? '关闭查找')
            : (l10n?.commMenuFindShortcut ?? '查找 (Ctrl+Shift+F)'),
        toggleSearch,
      ),
      sessionMenuCheck(
        debug.paused && backlog > 0
            ? (l10n?.commMenuPauseDisplayBacklog(backlog) ?? '暂停显示 (+$backlog)')
            : (l10n?.commMenuPauseDisplay ?? '暂停显示'),
        debug.paused,
        togglePause,
      ),
    ],
    modeSpecificItems: [
      sessionSubmenu(l10n?.commMenuDisplayFormat ?? '显示格式', [
        for (final (label, hex, hexAscii) in formats)
          sessionMenuCheck(
            label,
            display.hex == hex && display.hexAscii == hexAscii,
            () => updateDisplay(() {
              display.hex = hex;
              display.hexAscii = hexAscii;
            }),
          ),
      ]),
      sessionSubmenu(l10n?.commMenuTextEncoding ?? '文本编码', [
        for (final encoding in SessionTextEncoding.values)
          sessionMenuCheck(encoding.label, display.encoding == encoding, () {
            if (display.encoding != encoding) {
              updateDisplay(() => display.encoding = encoding);
            }
          }),
      ]),
      sessionSubmenu(l10n?.commMenuFramingMode ?? '分包方式', [
        for (final mode in SessionFramingMode.values)
          sessionMenuCheck(
            () {
              final base = switch (mode) {
                SessionFramingMode.raw => l10n?.commFramingRaw ?? mode.label,
                SessionFramingMode.timeout =>
                  l10n?.commFramingTimeout ?? mode.label,
                SessionFramingMode.newline =>
                  l10n?.commFramingNewline ?? mode.label,
                SessionFramingMode.protocol =>
                  l10n?.commFramingProtocol ?? mode.label,
              };
              return switch (mode) {
                SessionFramingMode.timeout => '$base (${display.frameGapMs}ms)',
                SessionFramingMode.protocol when frameProtocolName != null =>
                  '$base ($frameProtocolName)',
                _ => base,
              };
            }(),
            display.framing == mode,
            () {
              if (mode == SessionFramingMode.protocol &&
                  frameProtocolName == null) {
                unawaited(chooseProtocol());
              } else if (display.framing != mode) {
                updateDisplay(() => display.framing = mode);
              }
            },
          ),
        const FluentMenuDivider(),
        FluentMenuItem<void>(
          key: const ValueKey('session-framing-select-protocol'),
          label: l10n?.commMenuSelectParserProtocol ?? '选择解析协议…',
          onTap: () => unawaited(chooseProtocol()),
        ),
        FluentMenuEditableItem<void>(
          key: const ValueKey('session-framing-custom-timeout'),
          inputKey: const ValueKey('session-framing-timeout-input'),
          submitKey: const ValueKey('session-framing-timeout-save'),
          label: l10n?.commMenuTimeoutLabel ?? '超时时间',
          value: '${display.frameGapMs}',
          suffix: 'ms',
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmit: updateFrameGap,
        ),
      ]),
      sessionSubmenu(l10n?.commMenuViewOptions ?? '视图选项', [
        sessionMenuCheck(
          l10n?.commMenuWordWrap ?? '自动换行',
          display.wrap,
          () => toggleDisplay(DebugDisplayToggle.wrap),
        ),
        sessionMenuCheck(
          l10n?.commMenuHideReceive ?? '隐藏接收',
          display.hideReceive,
          () => toggleDisplay(DebugDisplayToggle.hideReceive),
        ),
        sessionMenuCheck(
          l10n?.commMenuFollowLatest ?? '跟随最新数据',
          display.follow,
          () => toggleDisplay(DebugDisplayToggle.follow),
        ),
      ]),
    ],
    includeDirectionMarks: true,
    onMutateGutter: updateGutter,
    onZoomDelta: zoom,
    onExportRawHistory: (format) => unawaited(
      exportSessionRawHistory(
        session: session,
        format: format,
        isMounted: isMounted,
        l10n: l10n,
      ),
    ),
    clearItems: [
      sessionMenuCommand(
        l10n?.commMenuClearSession ?? '清空会话',
        () => unawaited(clearHistory()),
        shortcut: showClearShortcut ? SessionShortcuts.clear : null,
      ),
    ],
    onRecoverHistory: () => unawaited(session.history.recover()),
    onModeChanged: onModeChanged,
    layoutActions: layoutActions,
    layoutMenu: layoutMenu,
  );
}
