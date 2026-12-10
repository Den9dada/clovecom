import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shared/design_system/desktop_theme.dart';
import '../../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../../shared/design_system/widgets/ds_toast.dart';
import '../../../../shared/platform/core_listenable_bridge.dart';
import 'package:clovecom_core/features/communication/application/communication_protocol_task.dart';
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
  int _lastLineCount = 0;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  List<ProtocolLogEntry> _buildEntries(ProtocolTaskSnapshot? task) {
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
          message: '保存路径：${task.savedPath!}',
        ),
      );
    }
    if (task.reason != null && task.reason!.isNotEmpty) {
      entries.add(
        ProtocolLogEntry(
          timestamp: tailTime,
          message: '状态说明：${task.reason!}',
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
      showDsToast('已复制协议日志', kind: DsToastKind.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return CoreListenableBuilder(
      listenable: widget.session.runtime.taskChangesFor(widget.session.id),
      builder: (context, _) {
        final task = widget.session.runtime.protocolTasks.taskFor(
          widget.session.id,
        );
        final entries = _buildEntries(task);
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
                    height: AppControlHeight.bar,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s8,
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
                          Icons.article_outlined,
                          size: 14,
                          color: tokens.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '协议日志',
                          style: TextStyle(
                            fontSize: TraeWorkFontSizes.bodySm,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          key: ValueKey(
                            'session-protocol-log-copy-${widget.session.id}',
                          ),
                          tooltip: '复制日志',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 24,
                            height: 24,
                          ),
                          onPressed: entries.isEmpty
                              ? null
                              : () => unawaited(_copyLogs(entries)),
                          icon: const Icon(Icons.copy_outlined, size: 14),
                        ),
                        if (task != null && !taskActive)
                          IconButton(
                            key: ValueKey(
                              'session-protocol-log-clear-${widget.session.id}',
                            ),
                            tooltip: '清除日志',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints.tightFor(
                              width: 24,
                              height: 24,
                            ),
                            onPressed: () => widget
                                .session
                                .runtime
                                .protocolTasks
                                .clearFinished(widget.session.id),
                            icon: const Icon(Icons.delete_outline, size: 14),
                          ),
                        IconButton(
                          key: ValueKey(
                            'session-protocol-log-close-${widget.session.id}',
                          ),
                          tooltip: '关闭协议日志',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 24,
                            height: 24,
                          ),
                          onPressed: widget.onClose,
                          icon: const Icon(Icons.close, size: 15),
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
                                  ? '暂无协议日志，启动传输后在此实时查看打印'
                                  : '当前任务暂无日志打印',
                              style: TextStyle(
                                fontSize: TraeWorkFontSizes.bodySm,
                                color: tokens.textMuted,
                              ),
                            ),
                          )
                        : SelectionArea(
                            child: ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.s12,
                                vertical: AppSpacing.s8,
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
                                        child: Tooltip(
                                          message: '双击定位数据区到该时间戳',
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
                                                  : () =>
                                                        widget
                                                            .onJumpToTimestamp!(
                                                          entry.timestamp,
                                                        ),
                                              child: Text(
                                                tsLabel,
                                                style: TextStyle(
                                                  fontFamily:
                                                      DesktopTokens.monoFamily,
                                                  fontSize:
                                                      TraeWorkFontSizes.bodySm,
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
                                          style: TextStyle(
                                            fontFamily:
                                                DesktopTokens.monoFamily,
                                            fontSize: TraeWorkFontSizes.bodySm,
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
