import 'dart:async';

import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/platform/file_dialogs.dart';
import '../../../protocol_editor/protocol_editor.dart';
import '../../application/communication_sessions.dart';
import '../../application/session_send_controller.dart';
import 'session_context_menu.dart';

/// 调试模式会话发送栏（薄呈现视图，编排逻辑与发送历史收拢在 `SessionSendController`）。
class SessionSendBar extends StatefulWidget {
  const SessionSendBar({
    super.key,
    required this.session,
    required this.connection,
    required this.saveDisplay,
    required this.compact,
    required this.visible,
    this.collapsed,
    this.protocolLogOpen = false,
    this.onToggleProtocolLog,
    required this.onToggleCollapse,
  });

  final OpenCommunicationSession session;
  final ConnectionSnapshot connection;
  final VoidCallback saveDisplay;
  final bool compact;
  final bool visible;
  final bool? collapsed;
  final bool protocolLogOpen;
  final VoidCallback? onToggleProtocolLog;
  final VoidCallback onToggleCollapse;

  /// 各发送模式固定最小高度：
  /// - 数据发送模式保证多行输入舒适空间；
  /// - 文件传输模式按最高子视图（协议交互）固定高度，切换子类型不跳动且完整显示无需滚动。
  static double minHeightFor(SessionSendMode sendMode) => switch (sendMode) {
    SessionSendMode.data => 88.0,
    SessionSendMode.fileTransfer => 204.0,
  };

  static double _transferBodyHeightFor(ProtocolTaskKind transferKind) =>
      switch (transferKind) {
        ProtocolTaskKind.fileSend => 122.0,
        ProtocolTaskKind.fileReceive => 122.0,
        ProtocolTaskKind.interaction => 156.0,
      };

  @override
  State<SessionSendBar> createState() => SessionSendBarState();
}

class SessionSendBarState extends State<SessionSendBar> {
  late final TextEditingController _draft;
  late final FocusNode _inputFocus = FocusNode(
    debugLabel: 'session-send-input',
    onKeyEvent: _handleInputKeyEvent,
  );
  late final TextEditingController _sendFilePath;
  late final TextEditingController _receiveFilePath;
  final ScrollController _transferScrollController = ScrollController();
  late SessionSendController _controller;

  OpenCommunicationSession get session => widget.session;
  SessionDisplay get display => session.display;
  bool get _canSend => _controller.canSend(widget.connection);
  bool get _loop => _controller.loopActive;
  bool get _sending => _controller.sending;
  bool get _isFileTransferMode =>
      display.sendMode == SessionSendMode.fileTransfer;
  ProtocolTaskKind get _transferKind => _controller.transferKind;
  ProtocolTaskSnapshot? get _protocolTask =>
      session.runtime.protocolTasks.taskFor(session.id);

  static String _transferKindLabel(ProtocolTaskKind kind) => switch (kind) {
    ProtocolTaskKind.fileSend => '文件发送',
    ProtocolTaskKind.fileReceive => '文件接收',
    ProtocolTaskKind.interaction => '协议交互',
  };

  @override
  void initState() {
    super.initState();
    _draft = TextEditingController(text: session.draft);
    _controller = SessionSendController.of(session);
    _sendFilePath = TextEditingController(text: _controller.transferFilePath);
    _receiveFilePath = TextEditingController(
      text: _controller.transferDirectory,
    );
    _controller.addListener(_onControllerChanged);
    _controller.syncLoopSubscription();
  }

  @override
  void didUpdateWidget(covariant SessionSendBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.session, widget.session)) {
      _controller.removeListener(_onControllerChanged);
      _controller = SessionSendController.of(session);
      _controller.addListener(_onControllerChanged);
      _draft.text = session.draft;
      _sendFilePath.text = _controller.transferFilePath;
      _receiveFilePath.text = _controller.transferDirectory;
    }
    _controller.syncLoopSubscription();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (_draft.text != session.draft) {
      _draft.value = TextEditingValue(
        text: session.draft,
        selection: TextSelection.collapsed(offset: session.draft.length),
      );
    }
    if (_sendFilePath.text != _controller.transferFilePath) {
      _sendFilePath.value = TextEditingValue(
        text: _controller.transferFilePath,
        selection: TextSelection.collapsed(
          offset: _controller.transferFilePath.length,
        ),
      );
    }
    if (_receiveFilePath.text != _controller.transferDirectory) {
      _receiveFilePath.value = TextEditingValue(
        text: _controller.transferDirectory,
        selection: TextSelection.collapsed(
          offset: _controller.transferDirectory.length,
        ),
      );
    }
    setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _inputFocus.dispose();
    _draft.dispose();
    _sendFilePath.dispose();
    _receiveFilePath.dispose();
    _transferScrollController.dispose();
    super.dispose();
  }

  KeyEventResult _handleInputKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final isEnter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!isEnter) return KeyEventResult.ignored;
    // 中文/IME 组合输入选词回车时放行，不截断上屏。
    final composing = _draft.value.composing;
    if (composing.isValid && !composing.isCollapsed) {
      return KeyEventResult.ignored;
    }

    final kb = HardwareKeyboard.instance;
    final alt = kb.isAltPressed;
    final ctrl = kb.isControlPressed;
    final shift = kb.isShiftPressed;
    final meta = kb.isMetaPressed;

    // Alt + Enter：插入换行
    if (alt && !ctrl && !meta) {
      final value = _draft.value;
      final selection = value.selection;
      final text = value.text;
      final start = selection.isValid ? selection.start : text.length;
      final end = selection.isValid ? selection.end : text.length;
      final nextText = text.replaceRange(start, end, '\n');
      _draft.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(offset: start + 1),
      );
      _controller.setDraft(nextText);
      return KeyEventResult.handled;
    }

    // 纯 Enter：立即发送（长按 KeyRepeat 不重复触发发送）
    if (!alt && !ctrl && !shift && !meta) {
      if (event is KeyDownEvent && _canSend && !_sending) {
        unawaited(sendNow());
      }
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  Future<void> sendNow() async {
    if (_isFileTransferMode) {
      await _startFileTransfer();
      return;
    }
    final outcome = await _controller.send(widget.connection);
    if (!mounted || outcome.succeeded || outcome.errorMessage == null) return;
    showFluentToast(outcome.errorMessage!, kind: FluentToastKind.error);
  }

  Future<void> _pickSendFile() async {
    final file = await FileDialogs.openFile();
    final path = file?.path;
    if (path == null || path.isEmpty || !mounted) return;
    _controller.setTransferFilePath(path);
  }

  Future<void> _pickReceiveDirectory() async {
    final directory = await FileDialogs.selectDirectory(
      confirmButtonText: '选择接收文件目录',
    );
    if (directory == null || directory.isEmpty || !mounted) return;
    _controller.setTransferDirectory(directory);
  }

  ProtocolLibrary? _readProtocolLibrary() =>
      _controller.protocolLibrary ?? context.read<ProtocolLibrary?>();

  Future<void> _startFileTransfer() async {
    if (session.closed || _protocolTask?.isActive == true || !_canSend) return;
    final outcome = await _controller.startTransferTaskValidated(
      libraryOverride: _readProtocolLibrary(),
    );
    if (!outcome.succeeded && mounted && outcome.errorMessage != null) {
      showFluentToast(
        outcome.errorMessage!,
        kind: outcome.isWarning
            ? FluentToastKind.warning
            : FluentToastKind.error,
      );
    }
  }

  String _formatByteCount(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  String _transferTaskSummary(ProtocolTaskSnapshot task) {
    final phaseLabel = switch (task.phase) {
      ProtocolTaskPhase.running => '执行中',
      ProtocolTaskPhase.succeeded => '已完成',
      ProtocolTaskPhase.failed => '失败',
      ProtocolTaskPhase.cancelled => '已停止',
      ProtocolTaskPhase.notExecuted => '未执行',
    };
    final kindLabel = switch (task.kind) {
      ProtocolTaskKind.fileSend => '发送',
      ProtocolTaskKind.fileReceive => '接收',
      ProtocolTaskKind.interaction => '交互',
    };
    final progressLabel = task.isIndeterminateProgress
        ? _formatByteCount(task.transferredBytes!)
        : '${(task.progress * 100).round()}%';
    final reason = task.reason == null ? '' : ' · ${task.reason}';
    return '$kindLabel（${task.protocolName}）· $phaseLabel · $progressLabel$reason';
  }

  void _showTransferTaskDetails() {
    final task = _protocolTask;
    if (task == null) return;
    unawaited(
      showFluentDialog<void>(
        context: context,
        builder: (context) => FluentDialog(
          maxWidth: 480,
          title: Text('文件传输 · ${task.protocolName}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: SingleChildScrollView(
              child: FluentSelectableText(
                [
                  _transferTaskSummary(task),
                  if (task.fileName != null) '文件：${task.fileName!}',
                  if (task.savedPath != null) '保存路径：${task.savedPath!}',
                  ...task.logs,
                ].join('\n'),
              ),
            ),
          ),
          actions: [
            FluentButton(
              label: '关闭',
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

  void _toggleLoop() {
    final outcome = _controller.toggleLoop(widget.connection);
    if (!mounted || outcome.succeeded || outcome.errorMessage == null) return;
    showFluentToast(outcome.errorMessage!, kind: FluentToastKind.error);
  }

  Future<void> _editLoopInterval() async {
    final controller = TextEditingController(text: '${display.loopMs}');
    try {
      final value = await showFluentDialog<int>(
        context: context,
        builder: (context) => FluentDialog(
          maxWidth: 340,
          title: const Text('循环发送间隔'),
          content: FluentTextBox(
            controller: controller,
            autofocus: true,
            label: '毫秒',
            keyboardType: TextInputType.number,
            onSubmitted: (text) => Navigator.pop(context, int.tryParse(text)),
          ),
          actions: [
            FluentButton(
              label: '取消',
              onPressed: () => Navigator.pop(context),
            ),
            FluentButton(
              label: '确定',
              variant: FluentButtonVariant.accent,
              onPressed: () =>
                  Navigator.pop(context, int.tryParse(controller.text)),
            ),
          ],
        ),
      );
      if (!mounted || value == null) return;
      final error = _controller.setLoopMs(value);
      if (error != null) {
        showFluentToast(error, kind: FluentToastKind.error);
        return;
      }
      widget.saveDisplay();
    } finally {
      controller.dispose();
    }
  }

  Future<void> _openComposer() => showFluentDialog<void>(
    context: context,
    builder: (context) => FluentDialog(
      maxWidth: 480,
      title: Text('向 ${widget.connection.name} 发送'),
      content: SizedBox(width: 440, height: 120, child: _input()),
      actions: [
        FluentButton(
          label: '取消',
          onPressed: () => Navigator.pop(context),
        ),
        FluentButton(
          label: '发送',
          variant: FluentButtonVariant.accent,
          onPressed: _canSend
              ? () {
                  Navigator.pop(context);
                  unawaited(sendNow());
                }
              : null,
        ),
      ],
    ),
  );

  Widget _input() => FluentTextBox(
    key: ValueKey('session-send-input-${session.id}'),
    controller: _draft,
    focusNode: _inputFocus,
    mono: true,
    expand: true,
    maxLines: null,
    minLines: null,
    fontSize: FluentFontSizes.bodyMd,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    placeholder: display.sendHex
        ? '输入 HEX 字节（如 01 03 00 00 00 02，支持粘贴 0x01,0x03 后点格式化）'
        : '输入发送内容（Enter 发送，Alt+Enter 换行）',
    onChanged: _controller.setDraft,
  );

  String get _lineEndingLabel {
    if (display.appendCR && display.appendLF) return 'CRLF';
    if (display.appendCR) return 'CR';
    if (display.appendLF) return 'LF';
    return '无行尾';
  }

  Future<void> _openProtocolFrameBuilder() async {
    final library = _readProtocolLibrary();
    final protocols = library?.savedProtocols ?? const <ProtocolDefinition>[];
    if (library == null || protocols.isEmpty) {
      if (mounted) {
        showFluentToast(
          '协议库中暂无已保存的解析协议，请先在协议编辑页保存',
          kind: FluentToastKind.warning,
        );
      }
      return;
    }
    final result = await showFluentDialog<({Uint8List bytes, bool sendNow})>(
      context: context,
      builder: (_) =>
          _ProtocolFrameBuilderDialog(library: library, protocols: protocols),
    );
    if (result == null || !mounted) return;
    _controller.applyProtocolFrame(result.bytes);
    widget.saveDisplay();
    if (result.sendNow) {
      await sendNow();
    }
  }

  String _toolbarMenuTooltip() {
    if (_isFileTransferMode) {
      return '发送工具菜单（文件传输 · ${_transferKindLabel(_transferKind)}）';
    }
    final parts = <String>[
      display.sendHex ? 'HEX' : '文本',
      if (display.appendCR || display.appendLF) _lineEndingLabel,
      if (display.sendChecksum != SessionSendChecksum.none)
        display.sendChecksum.label,
      if (_loop) '循环中 ${display.loopMs}ms',
    ];
    return '发送工具菜单（${parts.join(' · ')}）';
  }

  List<FluentMenuEntry<void>> _buildToolbarMenuEntries() {
    final history = _controller.history;
    void setLineEnding({required bool cr, required bool lf}) {
      _controller.setLineEnding(cr: cr, lf: lf);
      widget.saveDisplay();
    }

    final modeSubmenu = sessionSubmenu('发送模式 (${display.sendMode.label})', [
      for (final mode in SessionSendMode.values)
        sessionMenuCheck(
          mode.label,
          display.sendMode == mode,
          () {
            if (display.sendMode != mode) {
              _controller.setSendMode(mode);
              widget.saveDisplay();
            }
          },
          closeOnActivate: true,
        ),
    ]);

    if (_isFileTransferMode) {
      final task = _protocolTask;
      final taskActive = task?.isActive == true;
      return [
        modeSubmenu,
        if (task != null) ...[
          const FluentMenuDivider(),
          if (taskActive)
            sessionMenuCommand(
              '停止传输',
              () => unawaited(session.runtime.protocolTasks.cancel(session.id)),
            ),
          sessionMenuCommand('查看传输详情', _showTransferTaskDetails),
          if (!taskActive)
            sessionMenuCommand(
              '清除任务状态',
              () => session.runtime.protocolTasks.clearFinished(session.id),
            ),
        ],
      ];
    }

    return [
      modeSubmenu,
      const FluentMenuDivider(),
      sessionSubmenu('发送格式 (${display.sendHex ? 'HEX' : '文本'})', [
        sessionMenuCheck(
          '文本',
          !display.sendHex,
          () {
            if (display.sendHex) {
              _controller.toggleSendFormat();
              widget.saveDisplay();
            }
          },
          closeOnActivate: true,
        ),
        sessionMenuCheck(
          'HEX',
          display.sendHex,
          () {
            if (!display.sendHex) {
              _controller.toggleSendFormat();
              widget.saveDisplay();
            }
          },
          closeOnActivate: true,
        ),
        const FluentMenuDivider(),
        sessionMenuCommand(
          '格式化 HEX',
          display.sendHex ? _controller.formatHexDraft : null,
        ),
      ]),
      sessionSubmenu('行尾设置 ($_lineEndingLabel)', [
        sessionMenuCheck(
          '无行尾',
          !display.appendCR && !display.appendLF,
          () => setLineEnding(cr: false, lf: false),
          closeOnActivate: true,
        ),
        sessionMenuCheck(
          'CR (\\r)',
          display.appendCR && !display.appendLF,
          () => setLineEnding(cr: true, lf: false),
          closeOnActivate: true,
        ),
        sessionMenuCheck(
          'LF (\\n)',
          !display.appendCR && display.appendLF,
          () => setLineEnding(cr: false, lf: true),
          closeOnActivate: true,
        ),
        sessionMenuCheck(
          'CRLF (\\r\\n)',
          display.appendCR && display.appendLF,
          () => setLineEnding(cr: true, lf: true),
          closeOnActivate: true,
        ),
      ]),
      sessionSubmenu('自动校验 (${display.sendChecksum.label})', [
        for (final cs in SessionSendChecksum.values)
          sessionMenuCheck(
            cs.label,
            display.sendChecksum == cs,
            () {
              _controller.setChecksum(cs);
              widget.saveDisplay();
            },
            closeOnActivate: true,
          ),
      ]),
      const FluentMenuDivider(),
      sessionMenuCommand(
        '协议构帧...',
        () => unawaited(_openProtocolFrameBuilder()),
      ),
      sessionSubmenu(_loop ? '循环发送 (运行中)' : '循环发送', [
        sessionMenuCommand(
          _loop ? '停止循环发送' : '开始循环发送',
          (_canSend || _loop) ? _toggleLoop : null,
        ),
        sessionMenuCommand(
          '循环间隔 · ${display.loopMs} ms',
          () => unawaited(_editLoopInterval()),
        ),
      ]),
      sessionSubmenu(history.isEmpty ? '发送历史' : '发送历史 (${history.length})', [
        if (history.isEmpty)
          const FluentMenuItem<void>(label: '暂无发送历史', enabled: false)
        else
          for (final item in history.take(15))
            FluentMenuItem<void>(
              label: '${item.hex ? "[HEX] " : ""}${item.draft}',
              onTap: () {
                _controller.applyHistory(item);
                widget.saveDisplay();
              },
            ),
      ]),
      const FluentMenuDivider(),
      sessionMenuCommand(
        '清空输入',
        _draft.text.isEmpty ? null : _controller.clearDraft,
      ),
    ];
  }

  Widget _buildFileTransferBody(
    BuildContext context, {
    required List<InteractionProtocol> protocols,
    required String? selectedProtocolId,
    required ProtocolTaskSnapshot? task,
  }) {
    final tokens = context.fluentTokens;
    final kind = _transferKind;
    final taskActive = task?.isActive == true;
    final showSendPath =
        kind == ProtocolTaskKind.fileSend ||
        kind == ProtocolTaskKind.interaction;
    final showReceivePath =
        kind == ProtocolTaskKind.fileReceive ||
        kind == ProtocolTaskKind.interaction;
    final isInteraction = kind == ProtocolTaskKind.interaction;

    if (widget.compact) {
      return Center(
        child: FluentButton(
          label: kind == ProtocolTaskKind.fileReceive ? '选择目录' : '选择文件',
          icon: kind == ProtocolTaskKind.fileReceive
              ? FluentAppIcons.folderOpen
              : FluentAppIcons.documentUpload,
          variant: FluentButtonVariant.subtle,
          size: FluentButtonSize.sm,
          onPressed: taskActive
              ? null
              : () => unawaited(
                  kind == ProtocolTaskKind.fileReceive
                      ? _pickReceiveDirectory()
                      : _pickSendFile(),
                ),
        ),
      );
    }

    const labelWidth = 58.0;
    const fieldHeight = FluentControlHeight.md;

    Widget rowLabel(String text) => SizedBox(
      width: labelWidth,
      child: Text(
        text,
        style: fluentText(
          size: FluentFontSizes.bodySm,
          color: tokens.textSecondary,
        ),
      ),
    );

    Widget pathPickerRow({
      required String label,
      required Key inputKey,
      required Key browseKey,
      required TextEditingController controller,
      required String hintText,
      required String buttonLabel,
      required ValueChanged<String> onChanged,
      required VoidCallback onBrowse,
    }) {
      final hasText = controller.text.isNotEmpty;
      return Row(
        children: [
          rowLabel(label),
          const SizedBox(width: FluentSpacing.s8),
          Expanded(
            child: FluentTextBox(
              key: inputKey,
              controller: controller,
              enabled: !taskActive,
              height: fieldHeight,
              mono: true,
              fontSize: FluentFontSizes.bodySm,
              placeholder: hintText,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              suffix: !taskActive && hasText
                  ? FluentButton.icon(
                      tooltip: '清空路径',
                      size: FluentButtonSize.sm,
                      onPressed: () {
                        controller.clear();
                        onChanged('');
                      },
                      icon: FluentAppIcons.close,
                    )
                  : null,
              onChanged: onChanged,
              onSubmitted: (_) => unawaited(_startFileTransfer()),
            ),
          ),
          const SizedBox(width: 6),
          FluentButton(
            key: browseKey,
            label: buttonLabel,
            size: FluentButtonSize.md,
            onPressed: taskActive ? null : onBrowse,
          ),
        ],
      );
    }

    final isIndeterminate = task?.isIndeterminateProgress == true;
    final progressValue = task == null ? 0.0 : task.progress.clamp(0.0, 1.0);
    final progressText = isIndeterminate
        ? _formatByteCount(task!.transferredBytes!)
        : '${(progressValue * 100).round()}%';
    final progressColor = task == null
        ? tokens.accentPrimary
        : task.phase == ProtocolTaskPhase.failed
        ? tokens.statusError
        : task.phase == ProtocolTaskPhase.succeeded
        ? tokens.statusSuccess
        : tokens.accentPrimary;
    final statusDetail = task == null ? '就绪 · 0%' : _transferTaskSummary(task);

    return LayoutBuilder(
      builder: (context, constraints) {
        final needsScroll =
            constraints.maxHeight < SessionSendBar._transferBodyHeightFor(kind);
        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: FluentScrollbar(
            controller: _transferScrollController,
            thumbVisibility: needsScroll,
            child: SingleChildScrollView(
              key: ValueKey('session-file-transfer-panel-${session.id}'),
              controller: _transferScrollController,
              primary: false,
              padding: needsScroll
                  ? const EdgeInsets.only(right: 14)
                  : EdgeInsets.zero,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 1. 文件传输类型（文件发送 / 文件接收 / 协议交互）+ 右侧日志按键
                  Row(
                    children: [
                      rowLabel('传输类型'),
                      const SizedBox(width: FluentSpacing.s8),
                      Expanded(
                        child: Wrap(
                          spacing: FluentSpacing.s4,
                          runSpacing: FluentSpacing.s4,
                          children: [
                            for (final item in ProtocolTaskKind.values)
                              FluentTogglePill(
                                key: ValueKey(
                                  'session-transfer-kind-${item.name}-${session.id}',
                                ),
                                label: _transferKindLabel(item),
                                selected: kind == item,
                                onTap: taskActive
                                    ? null
                                    : () => _controller.setTransferKind(item),
                              ),
                          ],
                        ),
                      ),
                      if (widget.onToggleProtocolLog != null) ...[
                        const SizedBox(width: FluentSpacing.s8),
                        FluentTogglePill(
                          key: ValueKey(
                            'session-transfer-log-toggle-${session.id}',
                          ),
                          icon: FluentAppIcons.fileText,
                          label: '日志',
                          tooltip: widget.protocolLogOpen ? '收起协议日志' : '展开协议日志',
                          selected: widget.protocolLogOpen,
                          onTap: widget.onToggleProtocolLog,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  // 2. 协议选择框
                  Row(
                    children: [
                      rowLabel('传输协议'),
                      const SizedBox(width: FluentSpacing.s8),
                      Expanded(
                        child: protocols.isEmpty
                            ? Container(
                                height: fieldHeight,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.bgInput,
                                  borderRadius: FluentRadius.controlBorder,
                                  border: Border.all(
                                    color: tokens.borderSubtle,
                                  ),
                                ),
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '协议库中暂无可用的「${_transferKindLabel(kind)}」交互协议',
                                  overflow: TextOverflow.ellipsis,
                                  style: fluentText(
                                    size: FluentFontSizes.bodySm,
                                    color: tokens.textMuted,
                                  ),
                                ),
                              )
                            : FluentComboBox<String>(
                                key: ValueKey(
                                  'session-transfer-protocol-${session.id}',
                                ),
                                value: selectedProtocolId,
                                height: fieldHeight,
                                expand: true,
                                enabled: !taskActive,
                                items: [
                                  for (final proto in protocols)
                                    FluentComboItem<String>(
                                      value: proto.id,
                                      label: proto.name,
                                    ),
                                ],
                                onChanged: taskActive
                                    ? null
                                    : (id) => _controller.setTransferProtocolId(
                                        kind,
                                        id,
                                      ),
                              ),
                      ),
                    ],
                  ),
                  // 3. 发送 / 接收文件路径选择框
                  if (showSendPath) ...[
                    const SizedBox(height: 6),
                    pathPickerRow(
                      label: '发送文件',
                      inputKey: ValueKey(
                        'session-transfer-send-path-${session.id}',
                      ),
                      browseKey: ValueKey(
                        'session-transfer-send-browse-${session.id}',
                      ),
                      controller: _sendFilePath,
                      hintText: isInteraction
                          ? '选择或输入待发送文件路径（可选）'
                          : '选择或输入待发送文件路径',
                      buttonLabel: '选择文件',
                      onChanged: _controller.setTransferFilePath,
                      onBrowse: () => unawaited(_pickSendFile()),
                    ),
                  ],
                  if (showReceivePath) ...[
                    const SizedBox(height: 6),
                    pathPickerRow(
                      label: '接收路径',
                      inputKey: ValueKey(
                        'session-transfer-receive-path-${session.id}',
                      ),
                      browseKey: ValueKey(
                        'session-transfer-receive-browse-${session.id}',
                      ),
                      controller: _receiveFilePath,
                      hintText: isInteraction
                          ? '选择或输入接收文件保存目录（可选）'
                          : '选择或输入接收文件保存目录',
                      buttonLabel: '选择目录',
                      onChanged: _controller.setTransferDirectory,
                      onBrowse: () => unawaited(_pickReceiveDirectory()),
                    ),
                  ],
                  // 4. 传输进度条
                  const SizedBox(height: 6),
                  SizedBox(
                    height: FluentControlHeight.sm,
                    child: Row(
                      key: ValueKey('session-transfer-progress-${session.id}'),
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        rowLabel('传输进度'),
                        const SizedBox(width: FluentSpacing.s8),
                        Expanded(
                          child: FluentProgressBar(
                            key: ValueKey(
                              'session-transfer-progress-bar-${session.id}',
                            ),
                            value: isIndeterminate ? null : progressValue,
                            height: 6,
                            backgroundColor: tokens.bgActive,
                            color: progressColor,
                          ),
                        ),
                        const SizedBox(width: FluentSpacing.s8),
                        FluentTooltip(
                          message: statusDetail,
                          child: Text(
                            progressText,
                            key: ValueKey(
                              'session-transfer-progress-status-${session.id}',
                            ),
                            style: fluentMono(
                              size: FluentFontSizes.bodySm,
                              color: tokens.textPrimary,
                            ).copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final collapsed = widget.collapsed ?? display.sendBarCollapsed;
    final preview = (!collapsed && !_isFileTransferMode)
        ? _controller.previewWire()
        : (bytes: 0, error: null);
    final kind = _transferKind;
    final transferProtocols = _isFileTransferMode
        ? _controller.transferProtocols(kind)
        : const <InteractionProtocol>[];
    final selectedProtocolId = _isFileTransferMode
        ? _controller.resolvedTransferProtocolId(kind)
        : null;
    final task = _protocolTask;
    final taskActive = task?.isActive == true;

    Widget loopStopBadge({required String label}) => FluentTooltip(
      message: '点击停止循环发送',
      child: GestureDetector(
        onTap: _toggleLoop,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            height: 20,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: tokens.statusErrorBg,
              borderRadius: FluentRadius.mdBorder,
              border: Border.all(
                color: tokens.statusError.withValues(alpha: 0.45),
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: fluentText(
                size: FluentFontSizes.bodySm,
                weight: FontWeight.w600,
                color: tokens.statusError,
              ),
            ),
          ),
        ),
      ),
    );

    if (collapsed) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.bgSidebar,
          border: Border(top: BorderSide(color: tokens.borderSubtle)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Text(
                _isFileTransferMode ? '文件传输区已折叠' : '发送区已折叠',
                style: fluentText(
                  size: FluentFontSizes.bodySm,
                  color: tokens.textMuted,
                ),
              ),
              if (_loop) ...[
                const SizedBox(width: 8),
                loopStopBadge(label: '循环中 ${display.loopMs}ms · 停止'),
              ],
              if (taskActive && task != null) ...[
                const SizedBox(width: 8),
                Text(
                  task.isIndeterminateProgress
                      ? '传输中 ${_formatByteCount(task.transferredBytes!)}'
                      : '传输中 ${(task.progress * 100).round()}%',
                  style: fluentText(
                    size: FluentFontSizes.bodySm,
                    color: tokens.accentPrimary,
                  ),
                ),
              ],
              const Spacer(),
              FluentButton.icon(
                key: ValueKey('session-send-collapse-${session.id}'),
                tooltip: '展开发送区',
                size: FluentButtonSize.sm,
                onPressed: widget.onToggleCollapse,
                icon: FluentAppIcons.chevronUp,
              ),
            ],
          ),
        ),
      );
    }

    final sendPathReady = _controller.transferFilePath.trim().isNotEmpty;
    final receivePathReady = _controller.transferDirectory.trim().isNotEmpty;
    final pathReady = switch (kind) {
      ProtocolTaskKind.fileSend => sendPathReady,
      ProtocolTaskKind.fileReceive => receivePathReady,
      ProtocolTaskKind.interaction => true,
    };
    final library = _controller.protocolLibrary;
    final canStartTransfer =
        _canSend &&
        !taskActive &&
        library != null &&
        selectedProtocolId != null &&
        pathReady;
    final transferActionLabel = switch (kind) {
      ProtocolTaskKind.fileSend => '发送文件',
      ProtocolTaskKind.fileReceive => '接收文件',
      ProtocolTaskKind.interaction => '执行协议',
    };
    final transferActionIcon = switch (kind) {
      ProtocolTaskKind.fileSend => FluentAppIcons.upload,
      ProtocolTaskKind.fileReceive => FluentAppIcons.download,
      ProtocolTaskKind.interaction => FluentAppIcons.play,
    };
    final transferActionTooltip = taskActive
        ? '停止当前文件传输'
        : !_canSend
        ? '请先连接接口'
        : library == null || selectedProtocolId == null
        ? '协议库中暂无可用协议'
        : !pathReady
        ? (kind == ProtocolTaskKind.fileReceive ? '请先选择接收路径' : '请先选择待发送文件')
        : '开始$transferActionLabel';

    return ColoredBox(
      color: tokens.bgSidebar,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _isFileTransferMode
                  ? _buildFileTransferBody(
                      context,
                      protocols: transferProtocols,
                      selectedProtocolId: selectedProtocolId,
                      task: task,
                    )
                  : Stack(
                      children: [
                        Positioned.fill(
                          child: widget.compact
                              ? Center(
                                  child: FluentButton.icon(
                                    tooltip: '打开发送输入框',
                                    size: FluentButtonSize.sm,
                                    onPressed: _openComposer,
                                    icon: FluentAppIcons.edit,
                                  ),
                                )
                              : _input(),
                        ),
                        if (!widget.compact)
                          Positioned(
                            right: 8,
                            bottom: 4,
                            child: IgnorePointer(
                              child: Text(
                                preview.error ?? '${preview.bytes ?? 0} B',
                                style: fluentMono(
                                  size: FluentFontSizes.bodyXs,
                                  color: preview.error != null
                                      ? tokens.statusError
                                      : tokens.textMuted,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: FluentControlHeight.sm,
              child: Row(
                children: [
                  FluentMenuButton<void>(
                    key: ValueKey('session-send-menu-${session.id}'),
                    tooltip: _toolbarMenuTooltip(),
                    minWidth: 196,
                    maxWidth: 300,
                    maxHeight: 460,
                    entries: _buildToolbarMenuEntries(),
                    child: SizedBox(
                      width: FluentControlHeight.sm,
                      height: FluentControlHeight.sm,
                      child: Center(
                        child: Icon(
                          FluentAppIcons.widgets,
                          size: 14,
                          color: _loop
                              ? tokens.statusError
                              : tokens.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  if (_loop) ...[
                    const SizedBox(width: 6),
                    loopStopBadge(label: '循环中 ${display.loopMs}ms'),
                  ],
                  const Spacer(),
                  if (!widget.compact) ...[
                    if (_isFileTransferMode)
                      FluentTooltip(
                        message: transferActionTooltip,
                        child: taskActive
                            ? FluentButton(
                                key: ValueKey(
                                  'session-transfer-stop-${session.id}',
                                ),
                                label: '停止传输',
                                icon: FluentAppIcons.stop,
                                variant: FluentButtonVariant.danger,
                                size: FluentButtonSize.sm,
                                onPressed: () => unawaited(
                                  session.runtime.protocolTasks.cancel(
                                    session.id,
                                  ),
                                ),
                              )
                            : FluentButton(
                                key: ValueKey(
                                  'session-transfer-action-${session.id}',
                                ),
                                label: transferActionLabel,
                                icon: transferActionIcon,
                                variant: FluentButtonVariant.accent,
                                size: FluentButtonSize.sm,
                                onPressed: canStartTransfer
                                    ? () => unawaited(_startFileTransfer())
                                    : null,
                              ),
                      )
                    else
                      FluentTooltip(
                        message: _canSend ? '发送' : '请先连接接口',
                        child: FluentButton(
                          key: ValueKey('session-send-${session.id}'),
                          label: '发送',
                          icon: FluentAppIcons.send,
                          variant: FluentButtonVariant.accent,
                          size: FluentButtonSize.sm,
                          onPressed: _canSend && !_sending ? sendNow : null,
                        ),
                      ),
                  ],
                  const SizedBox(width: 4),
                  FluentButton.icon(
                    key: ValueKey('session-send-collapse-${session.id}'),
                    tooltip: '折叠发送区',
                    size: FluentButtonSize.sm,
                    onPressed: widget.onToggleCollapse,
                    icon: FluentAppIcons.chevronDown,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProtocolFrameBuilderDialog extends StatefulWidget {
  const _ProtocolFrameBuilderDialog({
    required this.library,
    required this.protocols,
  });

  final ProtocolLibrary library;
  final List<ProtocolDefinition> protocols;

  @override
  State<_ProtocolFrameBuilderDialog> createState() =>
      _ProtocolFrameBuilderDialogState();
}

class _ProtocolFrameBuilderDialogState
    extends State<_ProtocolFrameBuilderDialog> {
  late String _protocolId = widget.protocols.first.id;
  late ProtocolFrameFormDescriptor _form = widget.library.describeFrameForm(
    _protocolId,
  );
  final Map<String, TextEditingController> _fieldControllers = {};

  @override
  void initState() {
    super.initState();
    _rebuildFieldControllers();
  }

  @override
  void dispose() {
    for (final c in _fieldControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _rebuildFieldControllers() {
    for (final c in _fieldControllers.values) {
      c.dispose();
    }
    _fieldControllers.clear();
    for (final field in _form.fields) {
      _fieldControllers[field.name] = TextEditingController(
        text: field.defaultValue,
      );
    }
  }

  ProtocolFrameBuildResult _tryEncode() => widget.library.tryEncodeFrame(
    _form.protocolId,
    messageTypeId: _form.messageTypeId,
    fieldValues: {
      for (final entry in _fieldControllers.entries)
        entry.key: entry.value.text,
    },
  );

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final preview = _tryEncode();
    return FluentDialog(
      maxWidth: 490,
      title: const Text('按解析协议构帧'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FluentComboBox<String>(
                label: '解析协议',
                value: _form.protocolId,
                expand: true,
                items: [
                  for (final p in widget.protocols)
                    FluentComboItem<String>(value: p.id, label: p.name),
                ],
                onChanged: (id) {
                  setState(() {
                    _protocolId = id;
                    _form = widget.library.describeFrameForm(id);
                    _rebuildFieldControllers();
                  });
                },
              ),
              if (_form.messageTypes.length > 1) ...[
                const SizedBox(height: 10),
                FluentComboBox<String>(
                  label: '消息类型',
                  value: _form.messageTypeId,
                  expand: true,
                  items: [
                    for (final m in _form.messageTypes)
                      FluentComboItem<String>(value: m.id, label: m.name),
                  ],
                  onChanged: (id) {
                    setState(() {
                      _form = widget.library.describeFrameForm(
                        _protocolId,
                        messageTypeId: id,
                      );
                      _rebuildFieldControllers();
                    });
                  },
                ),
              ],
              const SizedBox(height: 12),
              for (final field in _form.fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: FluentTextBox(
                    controller: _fieldControllers[field.name],
                    label: field.label,
                    placeholder: field.hintText,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: tokens.bgControl,
                  borderRadius: FluentRadius.mdBorder,
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: Text(
                  preview.error != null
                      ? '构帧错误：${preview.error}'
                      : '预览 (${preview.bytes!.length}B)：${preview.hexPreview}',
                  style: fluentMono(
                    size: FluentFontSizes.bodyMd,
                    color: preview.error != null
                        ? tokens.statusError
                        : tokens.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        FluentButton(
          label: '取消',
          onPressed: () => Navigator.pop(context),
        ),
        FluentButton(
          label: '填入发送框',
          onPressed: preview.bytes == null
              ? null
              : () => Navigator.pop(context, (
                  bytes: preview.bytes!,
                  sendNow: false,
                )),
        ),
        FluentButton(
          label: '直接发送',
          variant: FluentButtonVariant.accent,
          onPressed: preview.bytes == null
              ? null
              : () => Navigator.pop(context, (
                  bytes: preview.bytes!,
                  sendNow: true,
                )),
        ),
      ],
    );
  }
}
