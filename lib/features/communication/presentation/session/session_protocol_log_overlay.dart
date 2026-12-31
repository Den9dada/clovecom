import 'dart:async';

import 'package:clovecom_core/features/communication/application/communication_protocol_task.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../../../shared/platform/core_listenable_bridge.dart';
import '../../application/communication_sessions.dart';
import 'session_gutter_kernel.dart';

/// 覆盖会话数据区的实时协议日志窗口。
///
/// 由文件传输扩展区右上角的「日志」按键向上弹出，尺寸与当前会话数据区一致，
/// 实时展示带毫秒级时间戳（与数据区同源）的 Lua 交互协议打印日志，
/// 支持双击时间戳将数据区定位到相同时刻，并拦截右键防止穿透到底层数据区菜单。
class SessionProtocolLogOverlay extends StatefulWidget {
  const SessionProtocolLogOverlay({
    super.key,
    required this.session,
    required this.onClose,
    this.onJumpToTimestamp,
  });

  final OpenCommunicationSession session;
  final VoidCallback onClose;
  final ValueChanged<DateTime>? onJumpToTimestamp;

  @override
  State<SessionProtocolLogOverlay> createState() =>
      _SessionProtocolLogOverlayState();
}

class _SessionProtocolLogOverlayState extends State<SessionProtocolLogOverlay> {
  final ScrollController _scrollController = ScrollController();
  final FocusNode _selectionFocus = FocusNode();
  int _lastLineCount = 0;

  @override
  void dispose() {
    _selectionFocus.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  List<ProtocolLogEntry> _buildEntries(
    ProtocolTaskSnapshot? task,
    AppLocalizations l10n,
  ) {
    if (task == null) return const [];
    final entries = <ProtocolLogEntry>[
      if (task.logEntries.isNotEmpty)
        ...task.logEntries
      else
        for (final message in task.logs)
          ProtocolLogEntry(
            timestamp: task.finishedAt ?? DateTime.now(),
            message: message,
          ),
    ];
    final tailTime =
        task.finishedAt ??
        (entries.isNotEmpty ? entries.last.timestamp : DateTime.now());
    if (task.savedPath != null) {
      entries.add(
        ProtocolLogEntry(
          timestamp: tailTime,
          message: l10n.commProtocolLogSavedPath(task.savedPath!),
        ),
      );
    }
    if (task.reason != null && task.reason!.isNotEmpty) {
      entries.add(
        ProtocolLogEntry(
          timestamp: tailTime,
          message: l10n.commProtocolLogReason(task.reason!),
        ),
      );
    }
    return entries;
  }

  void _scheduleAutoScroll(int count) {
    if (count == _lastLineCount) return;
    _lastLineCount = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  Future<void> _copyLogs(List<ProtocolLogEntry> entries) async {
    if (entries.isEmpty) return;
    final text = entries
        .map(
          (e) =>
              '${formatSessionTimestamp(e.timestamp, millis: true)} ${e.message}',
        )
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) {
      showFluentToast(
        context.l10n.commProtocolLogCopied,
        kind: FluentToastKind.success,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    return CoreListenableBuilder(
      listenable: widget.session.runtime.taskChangesFor(widget.session.id),
      builder: (context, _) {
        final task = widget.session.runtime.protocolTasks.taskFor(
          widget.session.id,
        );
        final entries = _buildEntries(task, l10n);
        _scheduleAutoScroll(entries.length);
        final taskActive = task?.isActive == true;

        // 拦截鼠标右键事件，避免穿透触发底层数据区右键菜单。
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (_) {},
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onSecondaryTapDown: (_) {},
            onSecondaryTap: () {},
            onSecondaryTapUp: (_) {},
            child: DecoratedBox(
              key: ValueKey(
                'session-protocol-log-overlay-${widget.session.id}',
              ),
              decoration: BoxDecoration(color: tokens.bgPanel),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 顶部栏
                  Container(
                    height: FluentControlHeight.bar,
                    padding: const EdgeInsets.symmetric(
                      horizontal: FluentSpacing.s8,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.bgSidebar,
                      border: Border(
                        bottom: BorderSide(color: tokens.borderSubtle),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          FluentAppIcons.fileText,
                          size: 14,
                          color: tokens.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          l10n.commProtocolLogTitle,
                          style: fluentText(
                            size: FluentFontSizes.bodySm,
                            weight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                        const Spacer(),
                        FluentButton.icon(
                          key: ValueKey(
                            'session-protocol-log-copy-${widget.session.id}',
                          ),
                          tooltip: l10n.commProtocolLogCopyTooltip,
                          size: FluentButtonSize.sm,
                          onPressed: entries.isEmpty
                              ? null
                              : () => unawaited(_copyLogs(entries)),
                          icon: FluentAppIcons.copy,
                        ),
                        if (task != null && !taskActive)
                          FluentButton.icon(
                            key: ValueKey(
                              'session-protocol-log-clear-${widget.session.id}',
                            ),
                            tooltip: l10n.ch34xClearLogTooltip,
                            size: FluentButtonSize.sm,
                            onPressed: () => widget
                                .session
                                .runtime
                                .protocolTasks
                                .clearFinished(widget.session.id),
                            icon: FluentAppIcons.delete,
                          ),
                        FluentButton.icon(
                          key: ValueKey(
                            'session-protocol-log-close-${widget.session.id}',
                          ),
                          tooltip: l10n.commProtocolLogCloseTooltip,
                          size: FluentButtonSize.sm,
                          onPressed: widget.onClose,
                          icon: FluentAppIcons.close,
                        ),
                      ],
                    ),
                  ),
                  // 日志内容区
                  Expanded(
                    child: entries.isEmpty
                        ? Center(
                            child: Text(
                              task == null
                                  ? l10n.commProtocolLogEmptyIdle
                                  : l10n.commProtocolLogEmptyRunning,
                              style: fluentText(
                                size: FluentFontSizes.bodySm,
                                color: tokens.textMuted,
                              ),
                            ),
                          )
                        : SelectableRegion(
                            focusNode: _selectionFocus,
                            selectionControls: emptyTextSelectionControls,
                            child: ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(
                                horizontal: FluentSpacing.s12,
                                vertical: FluentSpacing.s8,
                              ),
                              itemCount: entries.length,
                              itemBuilder: (context, index) {
                                final entry = entries[index];
                                final tsLabel = formatSessionTimestamp(
                                  entry.timestamp,
                                  millis: true,
                                );
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 1.5,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SelectionContainer.disabled(
                                        child: FluentTooltip(
                                          message:
                                              l10n.commProtocolLogJumpTooltip,
                                          child: MouseRegion(
                                            cursor:
                                                widget.onJumpToTimestamp != null
                                                ? SystemMouseCursors.click
                                                : SystemMouseCursors.basic,
                                            child: GestureDetector(
                                              key: ValueKey(
                                                'session-protocol-log-ts-${widget.session.id}-$index',
                                              ),
                                              onDoubleTap:
                                                  widget.onJumpToTimestamp ==
                                                      null
                                                  ? null
                                                  : () => widget
                                                        .onJumpToTimestamp!(
                                                      entry.timestamp,
                                                    ),
                                              child: Text(
                                                tsLabel,
                                                style: fluentMono(
                                                  size: FluentFontSizes.bodySm,
                                                  height: 1.4,
                                                  color: tokens.textMuted,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          entry.message,
                                          style: fluentMono(
                                            size: FluentFontSizes.bodySm,
                                            height: 1.4,
                                            color: tokens.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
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
}
