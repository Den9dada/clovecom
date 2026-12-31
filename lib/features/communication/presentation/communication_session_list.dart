import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart'
    show kDoubleTapSlop, kDoubleTapTimeout, kSecondaryMouseButton;
import 'package:flutter/widgets.dart';
import 'package:clovecom_core/features/communication/application/communication_runtime.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../../../shared/workbench/workspace_surface.dart';
import '../application/communication_sessions.dart';
import '../application/session_layout.dart';
import 'connection_editor.dart';
import 'session_tag_picker.dart';

enum _SessionAction { open, duplicate, delete, create, configure }

/// 统一弹出通信会话右键菜单（会话列表与顶部标签栏共用，行为完全一致）。
///
/// - [connection] 为 `null`（右键空白处）时，仅展示「新建会话」；
/// - [connection] 非空（右键具体会话项/标签）时，展示「新建会话 / 打开会话 / 复制会话 / 删除会话 / 会话配置」。
Future<void> showSessionContextMenu({
  required BuildContext context,
  required CommunicationSessions sessions,
  required Offset globalPosition,
  ConnectionSnapshot? connection,
  SessionGroup? targetGroup,
  ValueChanged<String>? onSelect,
}) async {
  final runtime = sessions.runtime;
  ConnectionSnapshot? findById(String id) =>
      runtime.snapshot.connections.where((item) => item.id == id).firstOrNull;

  final l10n = context.l10n;
  final action = await showFluentContextMenu<_SessionAction>(
    context: context,
    globalPosition: globalPosition,
    entries: [
      FluentMenuItem<_SessionAction>(
        value: _SessionAction.create,
        label: l10n.commActionNewSession,
      ),
      if (connection != null) ...[
        FluentMenuItem<_SessionAction>(
          value: _SessionAction.open,
          label: l10n.commActionOpenSession,
        ),
        FluentMenuItem<_SessionAction>(
          value: _SessionAction.duplicate,
          label: l10n.commActionDuplicateSession,
        ),
        FluentMenuItem<_SessionAction>(
          value: _SessionAction.delete,
          label: l10n.commActionDeleteSession,
          enabled: connection.completelyClosed,
          danger: true,
        ),
        FluentMenuItem<_SessionAction>(
          value: _SessionAction.configure,
          label: l10n.commActionSessionConfig,
        ),
      ],
    ],
  );
  if (!context.mounted || action == null) return;
  if (action == _SessionAction.create) {
    await showSessionConfigureDialog(
      context: context,
      sessions: sessions,
      targetGroup: targetGroup,
    );
    return;
  }
  final current = findById(connection!.id);
  if (current == null) return;
  switch (action) {
    case _SessionAction.open:
      onSelect?.call(current.id);
      try {
        await sessions.connect(
          current.id,
          targetGroup ?? sessions.layout.groups.first,
        );
      } catch (error) {
        if (context.mounted) {
          showFluentToast(error.toString(), kind: FluentToastKind.error);
        }
      }
    case _SessionAction.duplicate:
      final id = 'connection-${DateTime.now().microsecondsSinceEpoch}';
      final name = l10n.commDuplicateNameSuffix(current.definition.name);
      runtime.addConnection(
        current.definition.withIdentity(id: id, name: name),
      );
    case _SessionAction.delete:
      try {
        runtime.removeConnection(current.id);
      } catch (error) {
        showFluentToast('$error', kind: FluentToastKind.error);
      }
    case _SessionAction.configure:
      await showSessionConfigureDialog(
        context: context,
        sessions: sessions,
        connection: current,
      );
    case _SessionAction.create:
      break;
  }
}

/// 统一弹出新建/编辑会话配置弹窗（会话列表与顶部标签栏共用）。
Future<void> showSessionConfigureDialog({
  required BuildContext context,
  required CommunicationSessions sessions,
  ConnectionSnapshot? connection,
  SessionGroup? targetGroup,
}) {
  final hostContext = context;
  final runtime = sessions.runtime;
  ConnectionSnapshot? findById(String id) =>
      runtime.snapshot.connections.where((item) => item.id == id).firstOrNull;
  int? parseTagColor(String text) {
    final hex = text.trim().replaceFirst(RegExp(r'^#'), '');
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
    return 0xff000000 | int.parse(hex, radix: 16);
  }

  unawaited(runtime.refreshInterfaceAvailability());
  final initialColor = connection == null
      ? sessions.nextTagColor()
      : sessions.tagColor(connection.id);
  final initialIcon = connection == null
      ? CommunicationSessions.defaultTagIcon
      : sessions.tagIcon(connection.id);
  final initialHex = formatTagColorHex(initialColor);
  String? colorDraft;
  String iconDraft = initialIcon;
  String? error;
  return showFluentDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) {
        final definition = connection?.definition;
        final editable = connection?.completelyClosed ?? true;
        final tokens = context.fluentTokens;
        return ConnectionEditor(
          definition: definition,
          runtime: runtime,
          tagColorField: SessionTagField(
            initialColor: initialColor,
            initialIcon: initialIcon,
            defaultIconKey: CommunicationSessions.defaultTagIcon,
            onColorChanged: (value) => colorDraft = value,
            onIconChanged: (value) => iconDraft = value,
          ),
          onError: (failure) =>
              setDialogState(() => error = failure.toString()),
          onSubmit: (value) {
            final dialogL10n = context.l10n;
            final color = parseTagColor(colorDraft ?? initialHex);
            if (color == null) {
              throw FormatException(dialogL10n.commErrColorFormat);
            }
            if (definition == null) {
              runtime.addConnection(value);
            } else {
              final current = findById(definition.id);
              if (current == null) throw StateError(dialogL10n.commErrSessionDeleted);
              if (!identical(current.definition, definition)) {
                throw StateError(dialogL10n.commErrSessionChanged);
              }
              runtime.updateConnection(value);
            }
            if (colorDraft != null) sessions.setTagColor(value.id, color);
            if (iconDraft != initialIcon) {
              sessions.setTagIcon(value.id, iconDraft);
            }
            Navigator.pop(context);
            if (definition == null) {
              final group = targetGroup ?? sessions.layout.groups.first;
              unawaited(
                sessions.connect(value.id, group).catchError((Object failure) {
                  if (hostContext.mounted) {
                    showFluentToast(
                      failure.toString(),
                      kind: FluentToastKind.error,
                    );
                  }
                }),
              );
            }
          },
          builder: (save, fields) => Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Container(
                key: const ValueKey('session-configuration-dialog'),
                width: 620,
                height: 600,
                decoration: fluentDialogSurfaceDecoration(tokens),
                padding: const EdgeInsets.all(1),
                child: ClipRRect(
                  borderRadius: const BorderRadius.all(
                    Radius.circular(FluentRadius.dialog - 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                definition == null
                                    ? context.l10n.commActionNewSession
                                    : context.l10n.commActionSessionConfig,
                                style: fluentText(
                                  size: FluentFontSizes.headingSm,
                                  weight: FontWeight.w600,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ),
                            FluentButton.icon(
                              icon: FluentAppIcons.close,
                              tooltip: context.l10n.commonClose,
                              size: FluentButtonSize.sm,
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                      ),
                      Container(height: 1, color: tokens.borderSubtle),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!editable)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.bgControl,
                                    borderRadius: FluentRadius.mdBorder,
                                    border: Border.all(
                                      color: tokens.borderSubtle,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        FluentAppIcons.info,
                                        size: 14,
                                        color: tokens.textSecondary,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          context.l10n.commEditDisconnectHint,
                                          style: fluentText(
                                            size: FluentFontSizes.bodySm,
                                            color: tokens.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Expanded(
                                child: AbsorbPointer(
                                  absorbing: !editable,
                                  child: ExcludeFocus(
                                    excluding: !editable,
                                    child: fields,
                                  ),
                                ),
                              ),
                              if (error != null) ...[
                                const SizedBox(height: 8),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxHeight: 60,
                                  ),
                                  child: SingleChildScrollView(
                                    primary: false,
                                    child: FluentErrorMessage(error!),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      Container(height: 1, color: tokens.borderSubtle),
                      Container(
                        color: tokens.bgSidebar,
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            FluentButton(
                              label: editable
                                  ? context.l10n.commonCancel
                                  : context.l10n.commonClose,
                              onPressed: () => Navigator.pop(context),
                            ),
                            if (editable) ...[
                              const SizedBox(width: 8),
                              FluentButton(
                                label: definition == null
                                    ? context.l10n.ch34xConnect
                                    : context.l10n.commonSave,
                                variant: FluentButtonVariant.accent,
                                onPressed: () {
                                  if (error != null) {
                                    setDialogState(() => error = null);
                                  }
                                  save();
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// 已保存的会话列表，包含尚未打开的会话。
class CommunicationSessionList extends StatefulWidget {
  const CommunicationSessionList({
    super.key,
    required this.sessions,
    required this.onCollapse,
    this.selectedId,
    this.selectedIdListenable,
    required this.onSelect,
    this.showHeader = true,
  });

  final CommunicationSessions sessions;
  final VoidCallback onCollapse;
  final String? selectedId;
  final ValueListenable<String?>? selectedIdListenable;
  final ValueChanged<String> onSelect;
  final bool showHeader;

  @override
  State<CommunicationSessionList> createState() =>
      CommunicationSessionListState();
}

class CommunicationSessionListState extends State<CommunicationSessionList> {
  String? _lastTapId;
  Duration _lastTapStamp = Duration.zero;
  Offset _lastTapPosition = Offset.zero;
  final TextEditingController _filterController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _filter = '';

  @override
  void dispose() {
    _filterController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// 供外部侧边栏顶栏「+」按钮调起新建会话弹窗。
  void openCreateDialog() => unawaited(_configure(context));

  CommunicationSessions get sessions => widget.sessions;
  VoidCallback get onCollapse => widget.onCollapse;
  String? get selectedId => widget.selectedId;
  ValueChanged<String> get onSelect => widget.onSelect;

  void _handlePointerDown(PointerDownEvent event, String id) {
    if ((event.buttons & kSecondaryMouseButton) != 0) return;
    onSelect(id);
    final elapsed = event.timeStamp - _lastTapStamp;
    final sameTarget =
        _lastTapId == id &&
        elapsed >= Duration.zero &&
        elapsed <= kDoubleTapTimeout &&
        (event.position - _lastTapPosition).distance <= kDoubleTapSlop;
    if (sameTarget) {
      _lastTapId = null;
      unawaited(_open(context, id));
      return;
    }
    _lastTapId = id;
    _lastTapStamp = event.timeStamp;
    _lastTapPosition = event.position;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final query = _filter.trim().toLowerCase();
    final savedSessions = sessions.connections.values
        .where((c) => query.isEmpty || c.name.toLowerCase().contains(query))
        .toList();
    return ColoredBox(
      key: const ValueKey('communication-session-list'),
      color: WorkspaceSurface.fill(context, tokens.bgSidebar),
      isAntiAlias: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showHeader) ...[
            SizedBox(
              height: 34,
              child: Row(
                children: [
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.l10n.commSidebarTabSessions,
                      style: fluentText(
                        size: FluentFontSizes.bodyMd,
                        weight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                  FluentButton.icon(
                    icon: FluentAppIcons.add,
                    tooltip: context.l10n.commNewSessionTooltip,
                    size: FluentButtonSize.sm,
                    onPressed: () => _configure(context),
                  ),
                  FluentButton.icon(
                    icon: FluentAppIcons.chevronRight,
                    tooltip: context.l10n.commCollapseSessionListTooltip,
                    size: FluentButtonSize.sm,
                    onPressed: onCollapse,
                  ),
                ],
              ),
            ),
            Container(height: 1, color: tokens.borderSubtle),
          ],
          // 筛选框
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: tokens.borderSubtle.withValues(alpha: 0.7),
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: FluentTextBox(
                    key: const ValueKey('session-list-filter'),
                    controller: _filterController,
                    expand: true,
                    height: 24,
                    fontSize: FluentFontSizes.bodySm,
                    placeholder: context.l10n.commFilterPlaceholder,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    suffix: _filter.isNotEmpty
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: FluentInteraction(
                              semanticsButton: true,
                              semanticsLabel:
                                  context.l10n.commClearFilterSemantics,
                              borderRadius: FluentRadius.smBorder,
                              onTap: () {
                                _filterController.clear();
                                setState(() => _filter = '');
                              },
                              child: Center(
                                child: Icon(
                                  FluentAppIcons.close,
                                  size: 12,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ),
                          )
                        : null,
                    onChanged: (v) => setState(() => _filter = v),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: GestureDetector(
              key: const ValueKey('session-list-body'),
              behavior: HitTestBehavior.opaque,
              onSecondaryTapUp: (event) =>
                  _showMenu(context, event.globalPosition),
              child: FluentScrollbar(
                controller: _scrollController,
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(
                    scrollbars: false,
                  ),
                  child: RepaintBoundary(
                    child: ListView.builder(
                      key: const PageStorageKey('session-list-scroll'),
                      controller: _scrollController,
                      primary: false,
                      itemExtent: 30,
                      addAutomaticKeepAlives: false,
                      padding: const EdgeInsets.fromLTRB(0, 4, 10, 4),
                      itemCount: savedSessions.length,
                      itemBuilder: (context, index) {
                        final connection = savedSessions[index];
                        return _SessionListRow(
                          key: ValueKey('session-list-row-${connection.id}'),
                          connection: connection,
                          sessions: sessions,
                          selectedId: selectedId,
                          selectedIdListenable: widget.selectedIdListenable,
                          onOpen: () =>
                              unawaited(_open(context, connection.id)),
                          onPointerDown: _handlePointerDown,
                          onSecondaryTapUp: (pos, conn) =>
                              _showMenu(context, pos, conn),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _open(BuildContext context, String id) async {
    onSelect(id);
    try {
      await sessions.connect(id, sessions.layout.groups.first);
    } catch (error) {
      if (context.mounted) {
        showFluentToast(error.toString(), kind: FluentToastKind.error);
      }
    }
  }

  Future<void> _showMenu(
    BuildContext context,
    Offset pointer, [
    ConnectionSnapshot? connection,
  ]) => showSessionContextMenu(
    context: context,
    sessions: sessions,
    globalPosition: pointer,
    connection: connection,
    onSelect: onSelect,
  );

  Future<void> _configure(
    BuildContext context, [
    ConnectionSnapshot? connection,
  ]) => showSessionConfigureDialog(
    context: context,
    sessions: sessions,
    connection: connection,
  );
}

/// 单行会话项：独立订阅选中状态与悬停态，点击切换选中时仅重绘受影响的两行。
class _SessionListRow extends StatefulWidget {
  const _SessionListRow({
    super.key,
    required this.connection,
    required this.sessions,
    required this.selectedId,
    required this.selectedIdListenable,
    required this.onOpen,
    required this.onPointerDown,
    required this.onSecondaryTapUp,
  });

  final ConnectionSnapshot connection;
  final CommunicationSessions sessions;
  final String? selectedId;
  final ValueListenable<String?>? selectedIdListenable;
  final VoidCallback onOpen;
  final void Function(PointerDownEvent event, String id) onPointerDown;
  final void Function(Offset globalPosition, ConnectionSnapshot connection)
  onSecondaryTapUp;

  @override
  State<_SessionListRow> createState() => _SessionListRowState();
}

class _SessionListRowState extends State<_SessionListRow> {
  bool _selected = false;
  bool _hovered = false;
  bool _showFocus = false;

  bool _resolveSelected() {
    final current = widget.selectedIdListenable != null
        ? widget.selectedIdListenable!.value
        : widget.selectedId;
    return current == widget.connection.id;
  }

  @override
  void initState() {
    super.initState();
    _selected = _resolveSelected();
    widget.selectedIdListenable?.addListener(_onSelectionChanged);
  }

  @override
  void didUpdateWidget(covariant _SessionListRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIdListenable != widget.selectedIdListenable) {
      oldWidget.selectedIdListenable?.removeListener(_onSelectionChanged);
      widget.selectedIdListenable?.addListener(_onSelectionChanged);
    }
    _selected = _resolveSelected();
  }

  @override
  void dispose() {
    widget.selectedIdListenable?.removeListener(_onSelectionChanged);
    super.dispose();
  }

  void _onSelectionChanged() {
    final next = _resolveSelected();
    if (next != _selected && mounted) {
      setState(() => _selected = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final connection = widget.connection;
    final sessions = widget.sessions;
    final tagIcon = sessions.tagIcon(connection.id);
    final tagColor = Color(sessions.tagColor(connection.id));

    return FocusableActionDetector(
      onShowFocusHighlight: (visible) => setState(() => _showFocus = visible),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onOpen();
            return null;
          },
        ),
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        child: ClipRRect(
          borderRadius: FluentRadius.mdBorder,
          child: ColoredBox(
            key: ValueKey('session-list-${connection.id}'),
            color: _showFocus || _selected
                ? Color.alphaBlend(tokens.accentSubtle, tokens.bgSidebar)
                : _hovered
                ? Color.alphaBlend(tokens.bgHover, tokens.bgSidebar)
                : tokens.bgSidebar,
            child: Semantics(
              container: true,
              excludeSemantics: true,
              label: connection.name,
              selected: _selected,
              button: true,
              onTap: widget.onOpen,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) {
                  if (!_hovered) setState(() => _hovered = true);
                },
                onExit: (_) {
                  if (_hovered) setState(() => _hovered = false);
                },
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (event) =>
                      widget.onPointerDown(event, connection.id),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onSecondaryTapUp: (event) =>
                        widget.onSecondaryTapUp(event.globalPosition, connection),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: SizedBox(
                        height: 28,
                        child: Row(
                          children: [
                            SizedBox.square(
                              dimension: 14,
                              child: Center(
                                child:
                                    tagIcon ==
                                        CommunicationSessions.defaultTagIcon
                                    ? SizedBox.square(
                                        dimension: 7,
                                        child: ColoredBox(
                                          key: ValueKey(
                                            'session-list-label-${connection.id}',
                                          ),
                                          color: tagColor,
                                        ),
                                      )
                                    : Icon(
                                        sessionTagIconData(tagIcon),
                                        key: ValueKey(
                                          'session-list-label-${connection.id}',
                                        ),
                                        size: 13,
                                        color: tagColor,
                                      ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                connection.name,
                                overflow: TextOverflow.ellipsis,
                                style: fluentText(
                                  size: FluentFontSizes.bodySm,
                                  color: tokens.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
