import 'dart:async';

import 'package:clovecom_core/features/communication/application/communication_runtime.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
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

  static String _transferKindLabel(
    ProtocolTaskKind kind,
    AppLocalizations l10n,
  ) => switch (kind) {
    ProtocolTaskKind.fileSend => l10n.sendBarKindFileSend,
    ProtocolTaskKind.fileReceive => l10n.sendBarKindFileReceive,
    ProtocolTaskKind.interaction => l10n.sendBarKindInteraction,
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
      confirmButtonText: context.l10n.sendBarSelectReceiveDir,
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

  String _transferTaskSummary(
    ProtocolTaskSnapshot task,
    AppLocalizations l10n,
  ) {
    final phaseLabel = switch (task.phase) {
      ProtocolTaskPhase.running => l10n.sendBarPhaseRunning,
      ProtocolTaskPhase.succeeded => l10n.sendBarPhaseSucceeded,
      ProtocolTaskPhase.failed => l10n.sendBarPhaseFailed,
      ProtocolTaskPhase.cancelled => l10n.sendBarPhaseCancelled,
      ProtocolTaskPhase.notExecuted => l10n.sendBarPhaseNotExecuted,
    };
    final kindLabel = switch (task.kind) {
      ProtocolTaskKind.fileSend => l10n.sendBarKindShortSend,
      ProtocolTaskKind.fileReceive => l10n.sendBarKindShortReceive,
      ProtocolTaskKind.interaction => l10n.sendBarKindShortInteraction,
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
    final l10n = context.l10n;
    unawaited(
      showFluentDialog<void>(
        context: context,
        builder: (context) => FluentDialog(
          maxWidth: 480,
          title: Text(l10n.sendBarTransferDetailTitle(task.protocolName)),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: SingleChildScrollView(
              child: FluentSelectableText(
                [
                  _transferTaskSummary(task, l10n),
                  if (task.fileName != null)
                    l10n.sendBarDetailFile(task.fileName!),
                  if (task.savedPath != null)
                    l10n.commProtocolLogSavedPath(task.savedPath!),
                  ...task.logs,
                ].join('\n'),
              ),
            ),
          ),
          actions: [
            FluentButton(
              label: l10n.commonClose,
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

  String? _updateLoopIntervalInline(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null) return context.l10n.sendBarLoopIntervalInvalid;
    final error = _controller.setLoopMs(parsed);
    if (error != null) return error;
    widget.saveDisplay();
    return null;
  }

  Future<void> _openComposer() {
    final l10n = context.l10n;
    return showFluentDialog<void>(
      context: context,
      builder: (context) => FluentDialog(
        maxWidth: 480,
        title: Text(l10n.sendBarSendToTitle(widget.connection.name)),
        content: SizedBox(width: 440, height: 120, child: _input(l10n)),
        actions: [
          FluentButton(
            label: l10n.commonCancel,
            onPressed: () => Navigator.pop(context),
          ),
          FluentButton(
            label: l10n.qcActionSend,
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
  }

  Widget _input(AppLocalizations l10n) => FluentTextBox(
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
        ? l10n.sendBarHexPlaceholder
        : l10n.sendBarTextPlaceholder,
    onChanged: _controller.setDraft,
  );

  String _lineEndingLabel(AppLocalizations l10n) {
    if (display.appendCR && display.appendLF) return 'CRLF';
    if (display.appendCR) return 'CR';
    if (display.appendLF) return 'LF';
    return l10n.sendBarNoLineEnding;
  }

  Future<void> _openProtocolFrameBuilder() async {
    final l10n = context.l10n;
    final library = _readProtocolLibrary();
    final protocols = library?.savedProtocols ?? const <ProtocolDefinition>[];
    if (library == null || protocols.isEmpty) {
      if (mounted) {
        showFluentToast(
          l10n.commNoSavedParserProtocols,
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

  static String _sendModeLabel(SessionSendMode mode, AppLocalizations l10n) =>
      switch (mode) {
        SessionSendMode.data => l10n.commSendModeData,
        SessionSendMode.fileTransfer => l10n.commSendModeFileTransfer,
      };

  static String _checksumLabel(
    SessionSendChecksum cs,
    AppLocalizations l10n,
  ) => cs == SessionSendChecksum.none ? l10n.commChecksumNone : cs.label;

  String _toolbarMenuTooltip(AppLocalizations l10n) {
    if (_isFileTransferMode) {
      return l10n.sendBarToolsTransferTooltip(
        _transferKindLabel(_transferKind, l10n),
      );
    }
    final parts = <String>[
      display.sendHex ? 'HEX' : l10n.commFormatText,
      if (display.appendCR || display.appendLF) _lineEndingLabel(l10n),
      if (display.sendChecksum != SessionSendChecksum.none)
        _checksumLabel(display.sendChecksum, l10n),
      if (_loop) l10n.sendBarLoopingStatus(display.loopMs),
    ];
    return l10n.sendBarToolsTooltip(parts.join(' · '));
  }

  List<FluentMenuEntry<void>> _buildToolbarMenuEntries(AppLocalizations l10n) {
    final history = _controller.history;
    void setLineEnding({required bool cr, required bool lf}) {
      _controller.setLineEnding(cr: cr, lf: lf);
      widget.saveDisplay();
    }

    final modeSubmenu = sessionSubmenu(
      l10n.sendBarMenuSendMode(_sendModeLabel(display.sendMode, l10n)),
      [
        for (final mode in SessionSendMode.values)
          sessionMenuCheck(
            _sendModeLabel(mode, l10n),
            display.sendMode == mode,
            () {
              if (display.sendMode != mode) {
                _controller.setSendMode(mode);
                widget.saveDisplay();
              }
            },
            closeOnActivate: true,
          ),
      ],
    );

    if (_isFileTransferMode) {
      final task = _protocolTask;
      final taskActive = task?.isActive == true;
      return [
        modeSubmenu,
        if (task != null) ...[
          const FluentMenuDivider(),
          if (taskActive)
            sessionMenuCommand(
              l10n.sendBarStopTransfer,
              () => unawaited(session.runtime.protocolTasks.cancel(session.id)),
            ),
          sessionMenuCommand(
            l10n.sendBarViewTransferDetails,
            _showTransferTaskDetails,
          ),
          if (!taskActive)
            sessionMenuCommand(
              l10n.sendBarClearTaskStatus,
              () => session.runtime.protocolTasks.clearFinished(session.id),
            ),
        ],
      ];
    }

    return [
      modeSubmenu,
      const FluentMenuDivider(),
      sessionSubmenu(
        l10n.sendBarMenuSendFormat(
          display.sendHex ? 'HEX' : l10n.commFormatText,
        ),
        [
          sessionMenuCheck(
            l10n.commFormatText,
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
            l10n.sendBarFormatHex,
            display.sendHex ? _controller.formatHexDraft : null,
          ),
        ],
      ),
      sessionSubmenu(l10n.sendBarMenuLineEnding(_lineEndingLabel(l10n)), [
        sessionMenuCheck(
          l10n.sendBarNoLineEnding,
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
      sessionSubmenu(
        l10n.sendBarMenuChecksum(_checksumLabel(display.sendChecksum, l10n)),
        [
          for (final cs in SessionSendChecksum.values)
            sessionMenuCheck(
              _checksumLabel(cs, l10n),
              display.sendChecksum == cs,
              () {
                _controller.setChecksum(cs);
                widget.saveDisplay();
              },
              closeOnActivate: true,
            ),
        ],
      ),
      const FluentMenuDivider(),
      sessionMenuCommand(
        l10n.sendBarBuildFrameEllipsis,
        () => unawaited(_openProtocolFrameBuilder()),
      ),
      sessionSubmenu(
        _loop ? l10n.sendBarMenuLoopRunning : l10n.sendBarMenuLoop,
        [
          sessionMenuCommand(
            _loop ? l10n.sendBarStopLoop : l10n.sendBarStartLoop,
            (_canSend || _loop) ? _toggleLoop : null,
          ),
          FluentMenuEditableItem<void>(
            key: const ValueKey('session-loop-interval-item'),
            inputKey: const ValueKey('session-loop-interval-input'),
            submitKey: const ValueKey('session-loop-interval-save'),
            label: l10n.sendBarLoopIntervalLabel,
            value: '${display.loopMs}',
            suffix: 'ms',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmit: _updateLoopIntervalInline,
          ),
        ],
      ),
      sessionSubmenu(
        history.isEmpty
            ? l10n.sendBarMenuHistory
            : l10n.sendBarMenuHistoryCount(history.length),
        [
          if (history.isEmpty)
            FluentMenuItem<void>(label: l10n.sendBarNoHistory, enabled: false)
          else
            for (final item in history.take(15))
              FluentMenuItem<void>(
                label: '${item.hex ? "[HEX] " : ""}${item.draft}',
                onTap: () {
                  _controller.applyHistory(item);
                  widget.saveDisplay();
                },
              ),
        ],
      ),
      const FluentMenuDivider(),
      sessionMenuCommand(
        l10n.sendBarClearInput,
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
    final l10n = context.l10n;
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
          label: kind == ProtocolTaskKind.fileReceive
              ? l10n.sendBarPickDir
              : l10n.sendBarPickFile,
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

    final labelWidth = l10n.localeName == 'zh' ? 58.0 : 116.0;
    const fieldHeight = FluentControlHeight.md;

    Widget rowLabel(String text) => SizedBox(
      width: labelWidth,
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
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
                      tooltip: l10n.sendBarClearPathTooltip,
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
    final statusDetail = task == null
        ? l10n.sendBarReadyZero
        : _transferTaskSummary(task, l10n);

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
                      rowLabel(l10n.sendBarRowTransferType),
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
                                label: _transferKindLabel(item, l10n),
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
                          label: l10n.sendBarLogButton,
                          tooltip: widget.protocolLogOpen
                              ? l10n.sendBarCollapseLogTooltip
                              : l10n.sendBarExpandLogTooltip,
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
                      rowLabel(l10n.sendBarRowInteractionProtocol),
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
                                  l10n.sendBarNoProtocolsForKind(
                                    _transferKindLabel(kind, l10n),
                                  ),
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
                      label: l10n.sendBarRowSendFile,
                      inputKey: ValueKey(
                        'session-transfer-send-path-${session.id}',
                      ),
                      browseKey: ValueKey(
                        'session-transfer-send-browse-${session.id}',
                      ),
                      controller: _sendFilePath,
                      hintText: isInteraction
                          ? l10n.sendBarSendFileOptionalHint
                          : l10n.sendBarSendFileHint,
                      buttonLabel: l10n.sendBarPickFile,
                      onChanged: _controller.setTransferFilePath,
                      onBrowse: () => unawaited(_pickSendFile()),
                    ),
                  ],
                  if (showReceivePath) ...[
                    const SizedBox(height: 6),
                    pathPickerRow(
                      label: l10n.sendBarRowReceivePath,
                      inputKey: ValueKey(
                        'session-transfer-receive-path-${session.id}',
                      ),
                      browseKey: ValueKey(
                        'session-transfer-receive-browse-${session.id}',
                      ),
                      controller: _receiveFilePath,
                      hintText: isInteraction
                          ? l10n.sendBarReceivePathOptionalHint
                          : l10n.sendBarReceivePathHint,
                      buttonLabel: l10n.sendBarPickDir,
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
                        rowLabel(l10n.sendBarRowProgress),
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
    final l10n = context.l10n;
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
      message: l10n.sendBarClickStopLoopTooltip,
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
                _isFileTransferMode
                    ? l10n.sendBarTransferCollapsed
                    : l10n.sendBarSendCollapsed,
                style: fluentText(
                  size: FluentFontSizes.bodySm,
                  color: tokens.textMuted,
                ),
              ),
              if (_loop) ...[
                const SizedBox(width: 8),
                loopStopBadge(
                  label: l10n.sendBarLoopingStopBadge(display.loopMs),
                ),
              ],
              if (taskActive && task != null) ...[
                const SizedBox(width: 8),
                Text(
                  task.isIndeterminateProgress
                      ? l10n.sendBarTransferringBytes(
                          _formatByteCount(task.transferredBytes!),
                        )
                      : l10n.sendBarTransferringPercent(
                          (task.progress * 100).round(),
                        ),
                  style: fluentText(
                    size: FluentFontSizes.bodySm,
                    color: tokens.accentPrimary,
                  ),
                ),
              ],
              const Spacer(),
              FluentButton.icon(
                key: ValueKey('session-send-collapse-${session.id}'),
                tooltip: l10n.sendBarExpandTooltip,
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
      ProtocolTaskKind.fileSend => l10n.sendBarRowSendFile,
      ProtocolTaskKind.fileReceive => l10n.sendBarActionReceiveFile,
      ProtocolTaskKind.interaction => l10n.sendBarActionRunProtocol,
    };
    final transferActionIcon = switch (kind) {
      ProtocolTaskKind.fileSend => FluentAppIcons.upload,
      ProtocolTaskKind.fileReceive => FluentAppIcons.download,
      ProtocolTaskKind.interaction => FluentAppIcons.play,
    };
    final transferActionTooltip = taskActive
        ? l10n.sendBarStopCurrentTransferTooltip
        : !_canSend
        ? l10n.sendBarConnectFirstTooltip
        : library == null || selectedProtocolId == null
        ? l10n.sendBarNoProtocolTooltip
        : !pathReady
        ? (kind == ProtocolTaskKind.fileReceive
              ? l10n.sendBarSelectReceivePathFirst
              : l10n.sendBarSelectSendFileFirst)
        : l10n.sendBarStartTransferTooltip(transferActionLabel);

    return ColoredBox(
      color: tokens.bgSidebar,
      isAntiAlias: false,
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
                                    tooltip: l10n.sendBarOpenInputDialogTooltip,
                                    size: FluentButtonSize.sm,
                                    onPressed: _openComposer,
                                    icon: FluentAppIcons.edit,
                                  ),
                                )
                              : _input(l10n),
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
                    tooltip: _toolbarMenuTooltip(l10n),
                    minWidth: 196,
                    maxWidth: 300,
                    maxHeight: 460,
                    entries: _buildToolbarMenuEntries(l10n),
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
                    loopStopBadge(
                      label: l10n.sendBarLoopingStatus(display.loopMs),
                    ),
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
                                label: l10n.sendBarStopTransfer,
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
                        message: _canSend
                            ? l10n.qcActionSend
                            : l10n.sendBarConnectFirstTooltip,
                        child: FluentButton(
                          key: ValueKey('session-send-${session.id}'),
                          label: l10n.qcActionSend,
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
                    tooltip: l10n.sendBarCollapseTooltip,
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
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final preview = _tryEncode();
    return FluentDialog(
      maxWidth: 490,
      title: Text(l10n.sendBarBuildFrameTitle),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 420),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FluentComboBox<String>(
                label: l10n.sendBarParserProtocolLabel,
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
                  label: l10n.sendBarMessageTypeLabel,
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
                      ? l10n.sendBarBuildFrameError(preview.error!)
                      : l10n.sendBarBuildFramePreview(
                          preview.bytes!.length,
                          preview.hexPreview ?? '',
                        ),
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
          label: l10n.commonCancel,
          onPressed: () => Navigator.pop(context),
        ),
        FluentButton(
          label: l10n.sendBarFillInputButton,
          onPressed: preview.bytes == null
              ? null
              : () => Navigator.pop(context, (
                  bytes: preview.bytes!,
                  sendNow: false,
                )),
        ),
        FluentButton(
          label: l10n.sendBarDirectSendButton,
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
