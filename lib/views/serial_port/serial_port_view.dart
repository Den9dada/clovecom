import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/serial_port_model.dart';
import '../../services/protocol_library.dart';
import '../../services/status_bar_service.dart';
import '../../src/application/communication_configuration_store.dart';
import '../../src/application/communication_runtime.dart';
import '../../src/application/communication_sessions.dart';
import '../../src/application/session_send_codec.dart';
import '../../ui/desktop_theme.dart';
import '../../ui/widgets/ds_toast.dart';
import '../../widgets/communication_session_data_view.dart';
import '../../widgets/communication_session_workspace.dart';
import '../../widgets/session/session_pane_shell.dart';
import '../../widgets/terminal/terminal_session_view.dart';

class SerialPortView extends StatefulWidget {
  const SerialPortView({super.key, this.runtime, this.protocolLibrary});

  final CommunicationRuntime? runtime;
  final ProtocolLibrary? protocolLibrary;

  @override
  State<SerialPortView> createState() => _SerialPortViewState();
}

class _SerialPortViewState extends State<SerialPortView> {
  late final CommunicationRuntime _runtime;
  late final bool _ownsRuntime;
  late final CommunicationSessions _sessions;
  @override
  void initState() {
    super.initState();
    final external = widget.runtime ?? context.read<CommunicationRuntime?>();
    _ownsRuntime = external == null;
    final runtime = _runtime = external ?? CommunicationRuntime();
    _sessions = CommunicationSessions(
      runtime: runtime,
      defaults: DisplayConfig.new,
      store: runtime.configurationStore == null
          ? null
          : FileCommunicationConfigurationStore(
              filename: 'interface_communication_sessions.json',
            ),
    );
    _sessions.addListener(_updateStatus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateStatus();
    });
  }

  void _updateStatus() {
    final connected = _sessions.connections.values
        .where((connection) => connection.connected)
        .length;
    final open = _sessions.layout.groups.fold<int>(
      0,
      (count, group) => count + group.tabs.length,
    );
    StatusBarService().update(
      0,
      StatusBarInfo(
        text: '接口通信 · $open 个会话 · $connected 个连接已打开',
        icon: connected > 0 ? Icons.check_circle : Icons.circle_outlined,
        color: connected > 0 ? Colors.green : null,
      ),
    );
  }

  @override
  void dispose() {
    _sessions.removeListener(_updateStatus);
    _sessions.dispose();
    if (_ownsRuntime) unawaited(_runtime.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ListenableBuilder(
        listenable: _sessions,
        builder: (context, _) => _sessions.outputError == null
            ? const SizedBox.shrink()
            : Text(
                _sessions.outputError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
      ),
      Expanded(
        child: CommunicationSessionWorkspace(
          sessions: _sessions,
          protocolLibrary: widget.protocolLibrary,
          content: (context, session, connection, layoutMenu) =>
              _InterfaceSessionPane(
                key: ObjectKey(session),
                session: session,
                connection: connection,
                saveDisplay: _sessions.saveDisplay,
                layoutMenu: layoutMenu,
              ),
        ),
      ),
    ],
  );
}

class _InterfaceSessionPane extends StatefulWidget {
  const _InterfaceSessionPane({
    super.key,
    required this.session,
    required this.connection,
    required this.saveDisplay,
    required this.layoutMenu,
  });
  final OpenCommunicationSession session;
  final ConnectionSnapshot connection;
  final VoidCallback saveDisplay;
  final List<Widget> layoutMenu;

  @override
  State<_InterfaceSessionPane> createState() => _InterfaceSessionPaneState();
}

class _InterfaceSessionPaneState extends State<_InterfaceSessionPane> {
  final _sendBar = GlobalKey<_SessionSendBarState>();
  OpenCommunicationSession get session => widget.session;
  ConnectionSnapshot get connection => widget.connection;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SessionPaneShell(
      session: session,
      connection: connection,
      saveDisplay: widget.saveDisplay,
      bodyBuilder:
          (
            context,
            commands,
            buildFileTransferMenu,
            onZoomDelta,
            onSwitchToDebug,
          ) {
            if (session.display.mode == SessionViewMode.terminal) {
              return TerminalSessionView(
                session: session,
                connection: connection,
                saveDisplay: widget.saveDisplay,
                layoutMenu: widget.layoutMenu,
                commands: commands,
                fileTransferMenu: buildFileTransferMenu,
                onZoomDelta: onZoomDelta,
                onSwitchToDebug: onSwitchToDebug,
              );
            }

        return LayoutBuilder(
          builder: (context, constraints) {
            final hideSend = constraints.maxHeight < 115;
            final collapsed = session.display.sendBarCollapsed;
            final maxSendHeight = (constraints.maxHeight * 0.55).clamp(
              64.0,
              320.0,
            );
            final sendHeight = session.display.sendBarHeight.clamp(
              64.0,
              maxSendHeight,
            );
            return Column(
              children: [
                Expanded(
                  child: CommunicationSessionDataView(
                    session: session,
                    saveDisplay: widget.saveDisplay,
                    layoutMenu: widget.layoutMenu,
                    commands: commands,
                    fileTransferMenu: buildFileTransferMenu,
                    onZoomDelta: onZoomDelta,
                    sendSettings: (refresh) =>
                        _sendBar.currentState?._settingsMenu(refresh) ??
                        const [],
                  ),
                ),
                if (!hideSend && !collapsed)
                  MouseRegion(
                    cursor: SystemMouseCursors.resizeUpDown,
                    child: GestureDetector(
                      key: ValueKey('session-send-resize-${session.id}'),
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: (details) {
                        setState(() {
                          session.display.sendBarHeight =
                              (session.display.sendBarHeight - details.delta.dy)
                                  .clamp(64.0, maxSendHeight);
                        });
                      },
                      onVerticalDragEnd: (_) => widget.saveDisplay(),
                      child: SizedBox(
                        height: 5,
                        child: Center(
                          child: Divider(
                            height: 1,
                            thickness: 1,
                            color: colors.outlineVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                Offstage(
                  offstage: hideSend,
                  child: SizedBox(
                    height: collapsed ? 28 : sendHeight,
                    child: _SessionSendBar(
                      key: _sendBar,
                      session: session,
                      connection: connection,
                      saveDisplay: widget.saveDisplay,
                      compact: constraints.maxWidth < 245,
                      onToggleCollapse: () {
                        setState(() {
                          session.display.sendBarCollapsed =
                              !session.display.sendBarCollapsed;
                        });
                        widget.saveDisplay();
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _SessionSendBar extends StatefulWidget {
  const _SessionSendBar({
    super.key,
    required this.session,
    required this.connection,
    required this.saveDisplay,
    required this.compact,
    required this.onToggleCollapse,
  });

  final OpenCommunicationSession session;
  final ConnectionSnapshot connection;
  final VoidCallback saveDisplay;
  final bool compact;
  final VoidCallback onToggleCollapse;

  @override
  State<_SessionSendBar> createState() => _SessionSendBarState();
}

class _SendHistoryEntry {
  const _SendHistoryEntry({
    required this.draft,
    required this.hex,
    required this.appendCR,
    required this.appendLF,
    required this.checksum,
  });

  final String draft;
  final bool hex;
  final bool appendCR;
  final bool appendLF;
  final SessionSendChecksum checksum;
}

class _SessionSendBarState extends State<_SessionSendBar> {
  static const _maxHistory = 50;
  late final TextEditingController _draft;
  final List<_SendHistoryEntry> _history = [];
  bool _sending = false;
  OpenCommunicationSession get session => widget.session;
  SessionDisplay get display => session.display;
  bool get _canSend =>
      !session.closed &&
      widget.connection.writable &&
      session.runtime.taskFor(session.id) == null;
  bool get _loop {
    final run = session.runtime.loopFor(session.id);
    return run != null && run.phase != LoopPhase.stopped;
  }

  @override
  void initState() {
    super.initState();
    _draft = TextEditingController(text: session.draft);
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Uint8List _wire() => buildSendWireBytes(
    draft: session.draft,
    hex: display.sendHex,
    appendCR: display.appendCR,
    appendLF: display.appendLF,
    checksum: display.sendChecksum,
  );

  ({int? bytes, String? error}) _previewWire() {
    if (session.draft.isEmpty && !display.appendCR && !display.appendLF) {
      return (bytes: 0, error: null);
    }
    try {
      return (bytes: _wire().length, error: null);
    } on FormatException catch (e) {
      return (bytes: null, error: e.message);
    }
  }

  void _recordHistory() {
    if (session.draft.isEmpty) return;
    final entry = _SendHistoryEntry(
      draft: session.draft,
      hex: display.sendHex,
      appendCR: display.appendCR,
      appendLF: display.appendLF,
      checksum: display.sendChecksum,
    );
    _history.removeWhere(
      (item) => item.draft == entry.draft && item.hex == entry.hex,
    );
    _history.insert(0, entry);
    if (_history.length > _maxHistory) {
      _history.removeLast();
    }
  }

  void _applyHistory(_SendHistoryEntry entry) {
    setState(() {
      display.sendHex = entry.hex;
      display.appendCR = entry.appendCR;
      display.appendLF = entry.appendLF;
      display.sendChecksum = entry.checksum;
      session.draft = entry.draft;
      _draft.text = entry.draft;
    });
    _refreshLoopDraft();
    widget.saveDisplay();
  }

  void _formatHexDraft() {
    if (!display.sendHex) return;
    final normalized = normalizeHexInput(session.draft);
    if (normalized == session.draft) return;
    setState(() {
      session.draft = normalized;
      _draft.value = TextEditingValue(
        text: normalized,
        selection: TextSelection.collapsed(offset: normalized.length),
      );
    });
    _refreshLoopDraft();
  }

  void _toggleSendFormat() {
    String? converted;
    if (display.sendHex) {
      final parts = session.draft.trim().split(RegExp(r'\s+'));
      try {
        converted = utf8.decode([
          for (final part in parts)
            if (part.isNotEmpty) int.parse(part.padRight(2, "0"), radix: 16),
        ], allowMalformed: true);
      } on FormatException {
        converted = null;
      }
    } else {
      converted = utf8
          .encode(session.draft)
          .map((byte) => byte.toRadixString(16).padLeft(2, '0').toUpperCase())
          .join(' ');
    }
    if (converted != null) {
      _draft.text = converted;
      session.draft = converted;
    }
    setState(() => display.sendHex = !display.sendHex);
    _refreshLoopDraft();
    widget.saveDisplay();
  }

  void _refreshLoopDraft() {
    if (!_loop) return;
    try {
      session.updateLoop(_wire());
    } on FormatException {
      session.updateLoop(Uint8List(0));
    }
  }

  Future<void> _send() async {
    if (_sending || !_canSend) return;
    try {
      final bytes = _wire();
      setState(() => _sending = true);
      final result = await session.write(bytes);
      if (result.succeeded) _recordHistory();
      if (!mounted || result.succeeded) return;
      final count = result.acceptedBytes;
      showDsToast(
        '${result.reason ?? '发送失败'} · ${count == null ? '写入量未知' : '已写入 $count B'}',
        kind: DsToastKind.error,
      );
    } on FormatException catch (error) {
      if (mounted) showDsToast(error.message, kind: DsToastKind.error);
    } finally {
      if (mounted && _sending) setState(() => _sending = false);
    }
  }

  Future<void> _loopInterval() async {
    final controller = TextEditingController(text: '${display.loopMs}');
    try {
      final value = await showDialog<int>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('循环发送间隔'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '毫秒'),
            onSubmitted: (text) => Navigator.pop(context, int.tryParse(text)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.pop(context, int.tryParse(controller.text)),
              child: const Text('确定'),
            ),
          ],
        ),
      );
      if (!mounted || value == null) return;
      if (value < 1 || value > 3600000) {
        showDsToast('请输入 1 到 3600000 毫秒', kind: DsToastKind.error);
        return;
      }
      display.loopMs = value;
      widget.saveDisplay();
    } finally {
      controller.dispose();
    }
  }

  Future<void> _action(String action) async {
    try {
      if (!mounted || session.closed) return;
      switch (action) {
        case 'hex':
          _toggleSendFormat();
        case 'cr':
          setState(() => display.appendCR = !display.appendCR);
          _refreshLoopDraft();
          widget.saveDisplay();
        case 'lf':
          setState(() => display.appendLF = !display.appendLF);
          _refreshLoopDraft();
          widget.saveDisplay();
        case 'loop':
          if (_loop) {
            session.stopLoop();
          } else if (_canSend) {
            session.startLoop(_wire());
          }
        case 'interval':
          await _loopInterval();
      }
    } catch (error) {
      if (mounted) showDsToast('$error', kind: DsToastKind.error);
    }
  }

  List<Widget> _settingsMenu(VoidCallback refresh) {
    if (!mounted || session.closed) return const [];

    Widget toggle(String label, String action, bool value) =>
        CheckboxMenuButton(
          closeOnActivate: false,
          value: value,
          onChanged: (_) {
            unawaited(_action(action));
            refresh();
          },
          child: Text(label),
        );
    Widget command(String label, String action, {bool enabled = true}) =>
        MenuItemButton(
          onPressed: enabled ? () => unawaited(_action(action)) : null,
          child: Text(label),
        );

    return [
      toggle('HEX 发送', 'hex', display.sendHex),
      toggle('追加 CR', 'cr', display.appendCR),
      toggle('追加 LF', 'lf', display.appendLF),
      const Divider(),
      command(_loop ? '停止循环发送' : '开始循环发送', 'loop', enabled: _canSend || _loop),
      command('循环间隔 · ${display.loopMs} ms', 'interval'),
    ];
  }

  Future<void> _openComposer() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('向 ${widget.connection.name} 发送'),
      content: SizedBox(width: 440, height: 120, child: _input()),
      actions: [
        TextButton(
          onPressed: _canSend
              ? () {
                  Navigator.pop(context);
                  unawaited(_send());
                }
              : null,
          child: const Text('发送'),
        ),
      ],
    ),
  );

  Widget _input() => TextField(
    key: ValueKey('session-send-input-${session.id}'),
    controller: _draft,
    style: const TextStyle(fontFamily: DesktopTokens.monoFamily, fontSize: 12),
    onChanged: (text) {
      session.draft = text;
      _refreshLoopDraft();
      setState(() {});
    },
    expands: true,
    minLines: null,
    maxLines: null,
    textAlignVertical: TextAlignVertical.top,
    decoration: InputDecoration(
      hintText: display.sendHex
          ? '输入 HEX 字节（如 01 03 00 00 00 02，支持粘贴 0x01,0x03 后点格式化）'
          : '输入发送内容',
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      isDense: true,
    ),
  );

  String get _lineEndingLabel {
    if (display.appendCR && display.appendLF) return 'CRLF';
    if (display.appendCR) return 'CR';
    if (display.appendLF) return 'LF';
    return '无行尾';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final preview = _previewWire();
    final collapsed = display.sendBarCollapsed;

    Widget chip({
      required String label,
      required String tooltip,
      bool active = false,
      Color? activeColor,
      VoidCallback? onTap,
    }) {
      final accent = activeColor ?? colors.primary;
      return Tooltip(
        message: tooltip,
        child: Material(
          color: active ? accent.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: active ? accent : colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ColoredBox(
      color: colors.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部 26px 发送控制条（折叠与展开共享）
          SizedBox(
            height: 26,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!collapsed) ...[
                            chip(
                              label: display.sendHex ? 'HEX' : '文本',
                              tooltip: '切换 HEX / 文本发送',
                              active: display.sendHex,
                              onTap: _toggleSendFormat,
                            ),
                    if (display.sendHex)
                      chip(
                        label: '格式化',
                        tooltip: '规范化 HEX 输入（兼容 0x01,0x02 / 01-02）',
                        onTap: _formatHexDraft,
                      ),
                    PopupMenuButton<String>(
                      tooltip: '自动附加行尾',
                      padding: EdgeInsets.zero,
                      onSelected: (v) {
                        setState(() {
                          display.appendCR = v == 'cr' || v == 'crlf';
                          display.appendLF = v == 'lf' || v == 'crlf';
                        });
                        _refreshLoopDraft();
                        widget.saveDisplay();
                      },
                      itemBuilder: (_) => [
                        CheckedPopupMenuItem(
                          value: 'none',
                          checked: !display.appendCR && !display.appendLF,
                          child: const Text('无行尾'),
                        ),
                        CheckedPopupMenuItem(
                          value: 'cr',
                          checked: display.appendCR && !display.appendLF,
                          child: const Text('CR (\\r)'),
                        ),
                        CheckedPopupMenuItem(
                          value: 'lf',
                          checked: !display.appendCR && display.appendLF,
                          child: const Text('LF (\\n)'),
                        ),
                        CheckedPopupMenuItem(
                          value: 'crlf',
                          checked: display.appendCR && display.appendLF,
                          child: const Text('CRLF (\\r\\n)'),
                        ),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        child: Text(
                          _lineEndingLabel,
                          style: TextStyle(
                            fontSize: 11,
                            color: (display.appendCR || display.appendLF)
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    PopupMenuButton<SessionSendChecksum>(
                      tooltip: '自动附加校验位',
                      padding: EdgeInsets.zero,
                      onSelected: (cs) {
                        setState(() => display.sendChecksum = cs);
                        _refreshLoopDraft();
                        widget.saveDisplay();
                      },
                      itemBuilder: (_) => [
                        for (final cs in SessionSendChecksum.values)
                          CheckedPopupMenuItem(
                            value: cs,
                            checked: display.sendChecksum == cs,
                            child: Text(cs.label),
                          ),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        child: Text(
                          display.sendChecksum.label,
                          style: TextStyle(
                            fontSize: 11,
                            color:
                                display.sendChecksum == SessionSendChecksum.none
                                ? colors.onSurfaceVariant
                                : colors.primary,
                          ),
                        ),
                      ),
                    ),
                    chip(
                      label: _loop ? '停止循环 (${display.loopMs}ms)' : '循环',
                      tooltip: _loop ? '点击停止循环发送' : '按 ${display.loopMs}ms 循环发送',
                      active: _loop,
                      activeColor: DesktopTokens.error,
                      onTap: (_canSend || _loop)
                          ? () => unawaited(_action('loop'))
                          : null,
                    ),
                    if (_history.isNotEmpty)
                      PopupMenuButton<_SendHistoryEntry>(
                        tooltip: '最近发送历史',
                        padding: EdgeInsets.zero,
                        onSelected: _applyHistory,
                        itemBuilder: (_) => [
                          for (final item in _history.take(15))
                            PopupMenuItem(
                              value: item,
                              child: Text(
                                '${item.hex ? "[HEX] " : ""}${item.draft}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: DesktopTokens.monoFamily,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          child: Text(
                            '历史(${_history.length})',
                            style: TextStyle(
                              fontSize: 11,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                  ] else ...[
                    Text(
                      '发送区已折叠',
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (_loop) ...[
                      const SizedBox(width: 8),
                      chip(
                        label: '循环中 ${display.loopMs}ms · 停止',
                        tooltip: '停止循环发送',
                        active: true,
                        activeColor: DesktopTokens.error,
                        onTap: () => unawaited(_action('loop')),
                      ),
                    ],
                  ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (!collapsed)
                    Text(
                      preview.error ?? '${preview.bytes ?? 0} B',
                      style: TextStyle(
                        fontSize: 11,
                        color: preview.error != null
                            ? colors.error
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(width: 4),
                  IconButton(
                    key: ValueKey('session-send-collapse-${session.id}'),
                    tooltip: collapsed ? '展开发送区' : '折叠发送区',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 24,
                      height: 24,
                    ),
                    onPressed: widget.onToggleCollapse,
                    icon: Icon(
                      collapsed
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      size: 16,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (!collapsed)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: widget.compact
                          ? IconButton(
                              tooltip: '打开发送输入框',
                              onPressed: _openComposer,
                              icon: const Icon(Icons.edit, size: 17),
                            )
                          : _input(),
                    ),
                    if (!widget.compact) ...[
                      const SizedBox(width: 6),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: IconButton(
                          key: ValueKey('session-send-${session.id}'),
                          tooltip: '发送',
                          icon: const Icon(Icons.send_outlined, size: 17),
                          onPressed: _canSend && !_sending ? _send : null,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
