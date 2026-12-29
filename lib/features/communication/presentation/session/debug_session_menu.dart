import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../application/communication_sessions.dart';
import '../../application/debug_session_controller.dart';
import 'session_context_menu.dart';
import 'session_pane_scope.dart';
import 'session_shortcuts.dart';

enum DebugDisplayToggle { wrap, hideReceive, follow }

List<FluentMenuEntry<void>> buildDebugSessionMenu({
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
    ('文本', false, false),
    ('HEX', true, false),
    ('HEX+ASCII（并排对照）', false, true),
  ];
  return buildSessionContextMenu(
    session: session,
    clipboardAndSearchItems: [
      sessionMenuCommand('复制', copy),
      sessionMenuCommand(
        debug.searchVisible ? '关闭查找' : '查找 (Ctrl+Shift+F)',
        toggleSearch,
      ),
      sessionMenuCheck(
        debug.paused && backlog > 0 ? '暂停显示 (+$backlog)' : '暂停显示',
        debug.paused,
        togglePause,
      ),
    ],
    modeSpecificItems: [
      sessionSubmenu('显示格式', [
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
      sessionSubmenu('文本编码', [
        for (final encoding in SessionTextEncoding.values)
          sessionMenuCheck(encoding.label, display.encoding == encoding, () {
            if (display.encoding != encoding) {
              updateDisplay(() => display.encoding = encoding);
            }
          }),
      ]),
      sessionSubmenu('分包方式', [
        for (final mode in SessionFramingMode.values)
          sessionMenuCheck(
            switch (mode) {
              SessionFramingMode.timeout =>
                '${mode.label} (${display.frameGapMs}ms)',
              SessionFramingMode.protocol when frameProtocolName != null =>
                '${mode.label} ($frameProtocolName)',
              _ => mode.label,
            },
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
          label: '选择解析协议...',
          onTap: () => unawaited(chooseProtocol()),
        ),
        FluentMenuEditableItem<void>(
          key: const ValueKey('session-framing-custom-timeout'),
          inputKey: const ValueKey('session-framing-timeout-input'),
          submitKey: const ValueKey('session-framing-timeout-save'),
          label: '超时时间',
          value: '${display.frameGapMs}',
          suffix: 'ms',
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onSubmit: updateFrameGap,
        ),
      ]),
      sessionSubmenu('视图选项', [
        sessionMenuCheck(
          '自动换行',
          display.wrap,
          () => toggleDisplay(DebugDisplayToggle.wrap),
        ),
        sessionMenuCheck(
          '隐藏接收',
          display.hideReceive,
          () => toggleDisplay(DebugDisplayToggle.hideReceive),
        ),
        sessionMenuCheck(
          '跟随最新数据',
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
      ),
    ),
    clearItems: [
      sessionMenuCommand(
        '清空会话历史',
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
