import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../shared/design_system/desktop_theme.dart';
import '../../../../shared/design_system/theme/traework_theme.dart';
import '../../../../shared/design_system/widgets/app_dropdown.dart';
import '../../../../shared/design_system/widgets/ds_components.dart';
import '../../../../shared/design_system/widgets/ds_toast.dart';
import '../../../../shared/platform/file_dialogs.dart';
import '../../../protocol_editor/protocol_editor.dart';
import '../../application/communication_runtime.dart';
import '../../application/communication_sessions.dart';
import '../../application/session_send_controller.dart';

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
    SessionSendMode.data => 104.0,
    SessionSendMode.fileTransfer => 216.0,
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
  late final TextEditingController _sendFilePath;
  late final TextEditingController _receiveFilePath;
  final ScrollController _transferScrollController = ScrollController();
  late SessionSendController _controller;
  final MenuController _toolsMenu = MenuController();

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
    _draft.dispose();
    _sendFilePath.dispose();
    _receiveFilePath.dispose();
    _transferScrollController.dispose();
    super.dispose();
  }

  Future<void> sendNow() async {
    if (_isFileTransferMode) {
      await _startFileTransfer();
      return;
    }
    final outcome = await _controller.send(widget.connection);
    if (!mounted || outcome.succeeded || outcome.errorMessage == null) return;
    showDsToast(outcome.errorMessage!, kind: DsToastKind.error);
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
    final library = _readProtocolLibrary();
    if (library == null || session.closed) return;
    final task = _protocolTask;
    if (task?.isActive == true || !_canSend) return;
    final kind = _transferKind;
    final protocolId =
        _controller.resolvedTransferProtocolId(kind) ??
        library.resolveInteractionId(
          preferredId: _controller.transferProtocolIdFor(kind),
          purposes: SessionSendController.purposesFor(kind),
          fallbackName: SessionSendController.defaultProtocolNameFor(kind),
        );
    if (protocolId == null) {
      showDsToast(
        '协议库中暂无可用的「${_transferKindLabel(kind)}」协议',
        kind: DsToastKind.warning,
      );
      return;
    }
    final sendPath = _controller.transferFilePath.trim();
    final receivePath = _controller.transferDirectory.trim();
    if (kind == ProtocolTaskKind.fileSend && sendPath.isEmpty) {
      showDsToast('请先选择待发送文件', kind: DsToastKind.warning);
      return;
    }
    if (kind == ProtocolTaskKind.fileReceive && receivePath.isEmpty) {
      showDsToast('请先选择接收文件保存目录', kind: DsToastKind.warning);
      return;
    }
    try {
      await _controller.startTransferTask(
        protocolId: protocolId,
        kind: kind,
        filePath: sendPath,
        directoryPath: receivePath,
      );
    } catch (error) {
      if (mounted) {
        showDsToast('$error', kind: DsToastKind.error);
      }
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
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('文件传输 · ${task.protocolName}'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: SelectableText(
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
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('关闭'),
            ),
          ],
        ),
      ),
    );
  }

  void _toggleLoop() {
    final outcome = _controller.toggleLoop(widget.connection);
    if (!mounted || outcome.succeeded || outcome.errorMessage == null) return;
    showDsToast(outcome.errorMessage!, kind: DsToastKind.error);
  }

  Future<void> _editLoopInterval() async {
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
      final error = _controller.setLoopMs(value);
      if (error != null) {
        showDsToast(error, kind: DsToastKind.error);
        return;
      }
      widget.saveDisplay();
    } finally {
      controller.dispose();
    }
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
                  unawaited(sendNow());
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
    style: const TextStyle(
      fontFamily: DesktopTokens.monoFamily,
      fontSize: TraeWorkFontSizes.bodyMd,
    ),
    onChanged: _controller.setDraft,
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

  Future<void> _openProtocolFrameBuilder() async {
    final library = _readProtocolLibrary();
    final protocols = library?.savedProtocols ?? const <ProtocolDefinition>[];
    if (library == null || protocols.isEmpty) {
      if (mounted) {
        showDsToast('协议库中暂无已保存的解析协议，请先在协议编辑页保存', kind: DsToastKind.warning);
      }
      return;
    }
    final result = await showDialog<({Uint8List bytes, bool sendNow})>(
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

  static const _toolbarMenuButtonStyle = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(0, 30)),
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
    visualDensity: VisualDensity.compact,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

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

  List<Widget> _buildToolbarMenuChildren() {
    final history = _controller.history;
    void setLineEnding({required bool cr, required bool lf}) {
      _controller.setLineEnding(cr: cr, lf: lf);
      widget.saveDisplay();
    }

    final modeSubmenu = SubmenuButton(
      style: _toolbarMenuButtonStyle,
      menuChildren: [
        for (final mode in SessionSendMode.values)
          CheckboxMenuButton(
            style: _toolbarMenuButtonStyle,
            closeOnActivate: true,
            value: display.sendMode == mode,
            onChanged: (_) {
              if (display.sendMode != mode) {
                _controller.setSendMode(mode);
                widget.saveDisplay();
              }
            },
            child: Text(mode.label),
          ),
      ],
      child: Text('发送模式 (${display.sendMode.label})'),
    );

    if (_isFileTransferMode) {
      final task = _protocolTask;
      final taskActive = task?.isActive == true;
      return [
        modeSubmenu,
        if (task != null) ...[
          const Divider(height: 6),
          if (taskActive)
            MenuItemButton(
              style: _toolbarMenuButtonStyle,
              onPressed: () =>
                  unawaited(session.runtime.protocolTasks.cancel(session.id)),
              child: const Text('停止传输'),
            ),
          MenuItemButton(
            style: _toolbarMenuButtonStyle,
            onPressed: _showTransferTaskDetails,
            child: const Text('查看传输详情'),
          ),
          if (!taskActive)
            MenuItemButton(
              style: _toolbarMenuButtonStyle,
              onPressed: () =>
                  session.runtime.protocolTasks.clearFinished(session.id),
              child: const Text('清除任务状态'),
            ),
        ],
      ];
    }

    return [
      modeSubmenu,
      const Divider(height: 6),
      SubmenuButton(
        style: _toolbarMenuButtonStyle,
        menuChildren: [
          CheckboxMenuButton(
            style: _toolbarMenuButtonStyle,
            closeOnActivate: true,
            value: !display.sendHex,
            onChanged: (_) {
              if (display.sendHex) {
                _controller.toggleSendFormat();
                widget.saveDisplay();
              }
            },
            child: const Text('文本'),
          ),
          CheckboxMenuButton(
            style: _toolbarMenuButtonStyle,
            closeOnActivate: true,
            value: display.sendHex,
            onChanged: (_) {
              if (!display.sendHex) {
                _controller.toggleSendFormat();
                widget.saveDisplay();
              }
            },
            child: const Text('HEX'),
          ),
          const Divider(height: 6),
          MenuItemButton(
            style: _toolbarMenuButtonStyle,
            onPressed: display.sendHex ? _controller.formatHexDraft : null,
            child: const Text('格式化 HEX'),
          ),
        ],
        child: Text('发送格式 (${display.sendHex ? 'HEX' : '文本'})'),
      ),
      SubmenuButton(
        style: _toolbarMenuButtonStyle,
        menuChildren: [
          CheckboxMenuButton(
            style: _toolbarMenuButtonStyle,
            closeOnActivate: true,
            value: !display.appendCR && !display.appendLF,
            onChanged: (_) => setLineEnding(cr: false, lf: false),
            child: const Text('无行尾'),
          ),
          CheckboxMenuButton(
            style: _toolbarMenuButtonStyle,
            closeOnActivate: true,
            value: display.appendCR && !display.appendLF,
            onChanged: (_) => setLineEnding(cr: true, lf: false),
            child: const Text('CR (\\r)'),
          ),
          CheckboxMenuButton(
            style: _toolbarMenuButtonStyle,
            closeOnActivate: true,
            value: !display.appendCR && display.appendLF,
            onChanged: (_) => setLineEnding(cr: false, lf: true),
            child: const Text('LF (\\n)'),
          ),
          CheckboxMenuButton(
            style: _toolbarMenuButtonStyle,
            closeOnActivate: true,
            value: display.appendCR && display.appendLF,
            onChanged: (_) => setLineEnding(cr: true, lf: true),
            child: const Text('CRLF (\\r\\n)'),
          ),
        ],
        child: Text('行尾设置 ($_lineEndingLabel)'),
      ),
      SubmenuButton(
        style: _toolbarMenuButtonStyle,
        menuChildren: [
          for (final cs in SessionSendChecksum.values)
            CheckboxMenuButton(
              style: _toolbarMenuButtonStyle,
              closeOnActivate: true,
              value: display.sendChecksum == cs,
              onChanged: (_) {
                _controller.setChecksum(cs);
                widget.saveDisplay();
              },
              child: Text(cs.label),
            ),
        ],
        child: Text('自动校验 (${display.sendChecksum.label})'),
      ),
      const Divider(height: 6),
      MenuItemButton(
        style: _toolbarMenuButtonStyle,
        onPressed: () => unawaited(_openProtocolFrameBuilder()),
        child: const Text('协议构帧...'),
      ),
      SubmenuButton(
        style: _toolbarMenuButtonStyle,
        menuChildren: [
          MenuItemButton(
            style: _toolbarMenuButtonStyle,
            onPressed: (_canSend || _loop) ? _toggleLoop : null,
            child: Text(_loop ? '停止循环发送' : '开始循环发送'),
          ),
          MenuItemButton(
            style: _toolbarMenuButtonStyle,
            onPressed: () => unawaited(_editLoopInterval()),
            child: Text('循环间隔 · ${display.loopMs} ms'),
          ),
        ],
        child: Text(_loop ? '循环发送 (运行中)' : '循环发送'),
      ),
      SubmenuButton(
        style: _toolbarMenuButtonStyle,
        menuChildren: history.isEmpty
            ? [
                const MenuItemButton(
                  style: _toolbarMenuButtonStyle,
                  onPressed: null,
                  child: Text('暂无发送历史'),
                ),
              ]
            : [
                for (final item in history.take(15))
                  MenuItemButton(
                    style: _toolbarMenuButtonStyle,
                    onPressed: () {
                      _controller.applyHistory(item);
                      widget.saveDisplay();
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 260),
                      child: Text(
                        '${item.hex ? "[HEX] " : ""}${item.draft}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: DesktopTokens.monoFamily,
                          fontSize: TraeWorkFontSizes.bodySm,
                        ),
                      ),
                    ),
                  ),
              ],
        child: Text(
          history.isEmpty ? '发送历史' : '发送历史 (${history.length})',
        ),
      ),
      const Divider(height: 6),
      MenuItemButton(
        style: _toolbarMenuButtonStyle,
        onPressed: _draft.text.isEmpty ? null : _controller.clearDraft,
        child: const Text('清空输入'),
      ),
    ];
  }

  Widget _buildFileTransferBody(
    BuildContext context, {
    required List<InteractionProtocol> protocols,
    required String? selectedProtocolId,
    required ProtocolTaskSnapshot? task,
  }) {
    final tokens = context.tokens;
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
        child: TextButton.icon(
          onPressed: taskActive
              ? null
              : () => unawaited(
                  kind == ProtocolTaskKind.fileReceive
                      ? _pickReceiveDirectory()
                      : _pickSendFile(),
                ),
          style: desktopActionStyle(
            DesktopActionKind.text,
            inline: true,
            tokens: tokens,
          ),
          icon: Icon(
            kind == ProtocolTaskKind.fileReceive
                ? Icons.folder_open_outlined
                : Icons.upload_file_outlined,
            size: 16,
          ),
          label: Text(
            kind == ProtocolTaskKind.fileReceive ? '选择目录' : '选择文件',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }

    const labelWidth = 58.0;
    const fieldHeight = AppControlHeight.md;
    const dropdownContentPadding = EdgeInsets.symmetric(
      horizontal: 10,
      vertical: 0,
    );

    Widget rowLabel(String text) => SizedBox(
      width: labelWidth,
      child: Text(
        text,
        style: TextStyle(
          fontSize: TraeWorkFontSizes.bodySm,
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
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: TextField(
              key: inputKey,
              controller: controller,
              enabled: !taskActive,
              maxLines: 1,
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(
                fontFamily: DesktopTokens.monoFamily,
                fontSize: TraeWorkFontSizes.bodySm,
                color: taskActive ? tokens.textDisabled : tokens.textPrimary,
              ),
              onChanged: onChanged,
              onSubmitted: (_) => unawaited(_startFileTransfer()),
              decoration: InputDecoration(
                isDense: true,
                hintText: hintText,
                hintStyle: TextStyle(
                  fontSize: TraeWorkFontSizes.bodySm,
                  color: tokens.textMuted,
                ),
                constraints: const BoxConstraints.tightFor(height: fieldHeight),
                prefixIcon: const SizedBox.shrink(),
                prefixIconConstraints: const BoxConstraints.tightFor(
                  width: 10,
                  height: fieldHeight,
                ),
                suffixIcon: !taskActive && hasText
                    ? IconButton(
                        tooltip: '清空路径',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 24,
                          height: fieldHeight,
                        ),
                        onPressed: () {
                          controller.clear();
                          onChanged('');
                        },
                        icon: Icon(
                          Icons.close,
                          size: 13,
                          color: tokens.textMuted,
                        ),
                      )
                    : null,
                suffixIconConstraints: const BoxConstraints.tightFor(
                  width: 24,
                  height: fieldHeight,
                ),
                contentPadding: const EdgeInsets.fromLTRB(0, 6, 8, 6),
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            height: fieldHeight,
            child: OutlinedButton(
              key: browseKey,
              onPressed: taskActive ? null : onBrowse,
              style: desktopActionStyle(
                DesktopActionKind.secondary,
                tokens: tokens,
              ),
              child: Text(buttonLabel),
            ),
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
          child: Scrollbar(
            controller: _transferScrollController,
            thumbVisibility: needsScroll,
            child: SingleChildScrollView(
              key: ValueKey('session-file-transfer-panel-${session.id}'),
              controller: _transferScrollController,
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
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.s4,
                  runSpacing: AppSpacing.s4,
                  children: [
                    for (final item in ProtocolTaskKind.values)
                      DsTogglePill(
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
                const SizedBox(width: AppSpacing.s8),
                DsTogglePill(
                  key: ValueKey('session-transfer-log-toggle-${session.id}'),
                  icon: Icons.article_outlined,
                  label: '日志',
                  tooltip: widget.protocolLogOpen ? '收起协议日志' : '展开协议日志',
                  selected: widget.protocolLogOpen,
                  onTap: widget.onToggleProtocolLog,
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          // 2. 协议选择框（与全应用 AppDropdownFormField 样式统一）
          Row(
            children: [
              rowLabel('传输协议'),
              const SizedBox(width: AppSpacing.s8),
              Expanded(
                child: protocols.isEmpty
                    ? SizedBox(
                        height: fieldHeight,
                        child: InputDecorator(
                          expands: true,
                          decoration: const InputDecoration(
                            enabled: false,
                            isDense: true,
                            contentPadding: dropdownContentPadding,
                            constraints: BoxConstraints.tightFor(
                              height: fieldHeight,
                            ),
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '协议库中暂无可用的「${_transferKindLabel(kind)}」交互协议',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: TraeWorkFontSizes.bodySm,
                                color: tokens.textMuted,
                              ),
                            ),
                          ),
                        ),
                      )
                    : AppDropdownFormField<String>(
                        key: ValueKey(
                          'session-transfer-protocol-${session.id}',
                        ),
                        value: selectedProtocolId,
                        style: TextStyle(
                          fontSize: TraeWorkFontSizes.bodySm,
                          color: tokens.textPrimary,
                        ),
                        iconEnabledColor: tokens.textSecondary,
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: dropdownContentPadding,
                          constraints: BoxConstraints.tightFor(
                            height: fieldHeight,
                          ),
                        ),
                        items: [
                          for (final proto in protocols)
                            DropdownMenuItem(
                              value: proto.id,
                              child: Text(
                                proto.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: taskActive
                            ? null
                            : (id) =>
                                _controller.setTransferProtocolId(kind, id),
                      ),
              ),
            ],
          ),
          // 3. 发送 / 接收文件路径选择框（协议交互同时提供发送与接收路径）
          if (showSendPath) ...[
            const SizedBox(height: 6),
            pathPickerRow(
              label: '发送文件',
              inputKey: ValueKey('session-transfer-send-path-${session.id}'),
              browseKey: ValueKey('session-transfer-send-browse-${session.id}'),
              controller: _sendFilePath,
              hintText: isInteraction ? '选择或输入待发送文件路径（可选）' : '选择或输入待发送文件路径',
              buttonLabel: '选择文件',
              onChanged: _controller.setTransferFilePath,
              onBrowse: () => unawaited(_pickSendFile()),
            ),
          ],
          if (showReceivePath) ...[
            const SizedBox(height: 6),
            pathPickerRow(
              label: '接收路径',
              inputKey: ValueKey('session-transfer-receive-path-${session.id}'),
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
          // 4. 传输进度条（进度数值在进度条右侧水平对齐）
          const SizedBox(height: 6),
          SizedBox(
            height: AppControlHeight.sm,
            child: Row(
              key: ValueKey('session-transfer-progress-${session.id}'),
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                rowLabel('传输进度'),
                const SizedBox(width: AppSpacing.s8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: AppRadius.smBorder,
                    child: LinearProgressIndicator(
                      key: ValueKey(
                        'session-transfer-progress-bar-${session.id}',
                      ),
                      value: isIndeterminate ? null : progressValue,
                      minHeight: 6,
                      backgroundColor: tokens.bgActive,
                      color: progressColor,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.s8),
                Tooltip(
                  message: statusDetail,
                  child: Text(
                    progressText,
                    key: ValueKey(
                      'session-transfer-progress-status-${session.id}',
                    ),
                    style: TextStyle(
                      fontFamily: DesktopTokens.monoFamily,
                      fontSize: TraeWorkFontSizes.bodySm,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: tokens.textPrimary,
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
    final tokens = context.tokens;
    final preview = _controller.previewWire();
    final collapsed = widget.collapsed ?? display.sendBarCollapsed;
    final kind = _transferKind;
    final transferProtocols = _isFileTransferMode
        ? _controller.transferProtocols(kind)
        : const <InteractionProtocol>[];
    final selectedProtocolId = _isFileTransferMode
        ? _controller.resolvedTransferProtocolId(kind)
        : null;
    final task = _protocolTask;
    final taskActive = task?.isActive == true;

    Widget loopStopBadge({required String label}) => Tooltip(
      message: '点击停止循环发送',
      child: InkWell(
        borderRadius: AppRadius.mdBorder,
        onTap: _toggleLoop,
        child: Container(
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: 7),
          decoration: BoxDecoration(
            color: tokens.statusErrorBg,
            borderRadius: AppRadius.mdBorder,
            border: Border.all(
              color: tokens.statusError.withValues(alpha: 0.45),
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: TraeWorkFontSizes.bodySm,
              fontWeight: FontWeight.w600,
              color: tokens.statusError,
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
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              Text(
                _isFileTransferMode ? '文件传输区已折叠' : '发送区已折叠',
                style: TextStyle(
                  fontSize: TraeWorkFontSizes.bodySm,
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
                  style: TextStyle(
                    fontSize: TraeWorkFontSizes.bodySm,
                    color: tokens.accentPrimary,
                  ),
                ),
              ],
              const Spacer(),
              IconButton(
                key: ValueKey('session-send-collapse-${session.id}'),
                tooltip: '展开发送区',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 24,
                  height: 24,
                ),
                onPressed: widget.onToggleCollapse,
                icon: const Icon(Icons.keyboard_arrow_up, size: 16),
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
      ProtocolTaskKind.fileSend => Icons.upload_rounded,
      ProtocolTaskKind.fileReceive => Icons.download_rounded,
      ProtocolTaskKind.interaction => Icons.play_arrow_rounded,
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

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(top: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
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
                                  child: IconButton(
                                    tooltip: '打开发送输入框',
                                    onPressed: _openComposer,
                                    icon: const Icon(Icons.edit, size: 17),
                                  ),
                                )
                              : _input(),
                        ),
                        if (!widget.compact)
                          Positioned(
                            right: 8,
                            bottom: 5,
                            child: IgnorePointer(
                              child: Text(
                                preview.error ?? '${preview.bytes ?? 0} B',
                                style: TextStyle(
                                  fontFamily: DesktopTokens.monoFamily,
                                  fontSize: TraeWorkFontSizes.bodyXs,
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
            const SizedBox(height: 6),
            SizedBox(
              height: AppControlHeight.md,
              child: Row(
                children: [
                  MenuAnchor(
                    controller: _toolsMenu,
                    menuChildren: _buildToolbarMenuChildren(),
                    child: SizedBox(
                      width: AppControlHeight.md,
                      height: AppControlHeight.md,
                      child: IconButton(
                        key: ValueKey('session-send-menu-${session.id}'),
                        tooltip: _toolbarMenuTooltip(),
                        onPressed: () {
                          if (_toolsMenu.isOpen) {
                            _toolsMenu.close();
                          } else {
                            _toolsMenu.open();
                          }
                        },
                        style: desktopActionStyle(
                          DesktopActionKind.icon,
                          tokens: tokens,
                        ).copyWith(
                          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                          minimumSize: const WidgetStatePropertyAll(
                            Size(AppControlHeight.md, AppControlHeight.md),
                          ),
                        ),
                        icon: Icon(
                          Icons.widgets_outlined,
                          size: 16,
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
                      Tooltip(
                        message: transferActionTooltip,
                        child: SizedBox(
                          height: AppControlHeight.md,
                          child: taskActive
                              ? FilledButton.icon(
                                  key: ValueKey(
                                    'session-transfer-stop-${session.id}',
                                  ),
                                  onPressed: () => unawaited(
                                    session.runtime.protocolTasks.cancel(
                                      session.id,
                                    ),
                                  ),
                                  style: desktopActionStyle(
                                    DesktopActionKind.danger,
                                    tokens: tokens,
                                  ),
                                  icon: const Icon(
                                    Icons.stop_rounded,
                                    size: 14,
                                  ),
                                  label: const Text('停止传输'),
                                )
                              : FilledButton.icon(
                                  key: ValueKey(
                                    'session-transfer-action-${session.id}',
                                  ),
                                  onPressed: canStartTransfer
                                      ? () => unawaited(_startFileTransfer())
                                      : null,
                                  style: desktopActionStyle(
                                    DesktopActionKind.primary,
                                    tokens: tokens,
                                  ),
                                  icon: Icon(transferActionIcon, size: 14),
                                  label: Text(transferActionLabel),
                                ),
                        ),
                      )
                    else
                      Tooltip(
                        message: _canSend ? '发送' : '请先连接接口',
                        child: SizedBox(
                          height: AppControlHeight.md,
                          child: FilledButton.icon(
                            key: ValueKey('session-send-${session.id}'),
                            onPressed: _canSend && !_sending ? sendNow : null,
                            style: desktopActionStyle(
                              DesktopActionKind.primary,
                              tokens: tokens,
                            ),
                            icon: const Icon(Icons.send_rounded, size: 14),
                            label: const Text('发送'),
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(width: 4),
                  IconButton(
                    key: ValueKey('session-send-collapse-${session.id}'),
                    tooltip: '折叠发送区',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 24,
                      height: 24,
                    ),
                    onPressed: widget.onToggleCollapse,
                    icon: const Icon(Icons.keyboard_arrow_down, size: 16),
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
    final preview = _tryEncode();
    return AlertDialog(
      title: const Text('按解析协议构帧'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _form.protocolId,
                decoration: const InputDecoration(
                  labelText: '解析协议',
                  isDense: true,
                ),
                items: [
                  for (final p in widget.protocols)
                    DropdownMenuItem(value: p.id, child: Text(p.name)),
                ],
                onChanged: (id) {
                  if (id == null) return;
                  setState(() {
                    _protocolId = id;
                    _form = widget.library.describeFrameForm(id);
                    _rebuildFieldControllers();
                  });
                },
              ),
              if (_form.messageTypes.length > 1) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _form.messageTypeId,
                  decoration: const InputDecoration(
                    labelText: '消息类型',
                    isDense: true,
                  ),
                  items: [
                    for (final m in _form.messageTypes)
                      DropdownMenuItem(value: m.id, child: Text(m.name)),
                  ],
                  onChanged: (id) {
                    if (id == null) return;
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
              for (final field in _form.fields) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    controller: _fieldControllers[field.name],
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: field.label,
                      hintText: field.hintText,
                      isDense: true,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  preview.error != null
                      ? '构帧错误：${preview.error}'
                      : '预览 (${preview.bytes!.length}B)：${preview.hexPreview}',
                  style: TextStyle(
                    fontFamily: 'MapleMonoCN',
                    fontSize: TraeWorkFontSizes.bodyMd,
                    color: preview.error != null
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: preview.bytes == null
              ? null
              : () => Navigator.pop(context, (
                  bytes: preview.bytes!,
                  sendNow: false,
                )),
          child: const Text('填入发送框'),
        ),
        FilledButton(
          onPressed: preview.bytes == null
              ? null
              : () => Navigator.pop(context, (
                  bytes: preview.bytes!,
                  sendNow: true,
                )),
          child: const Text('直接发送'),
        ),
      ],
    );
  }
}
