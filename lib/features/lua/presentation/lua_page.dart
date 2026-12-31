import 'dart:async';
import 'dart:convert';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:re_editor/re_editor.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../../../shared/platform/core_listenable_bridge.dart';
import '../../../shared/platform/file_dialogs.dart';
import '../../../shared/workbench/page_module_id.dart';
import '../../../shared/workbench/status_bar_service.dart';
import '../../../shared/workbench/window_chrome_insets.dart';
import '../lua.dart';
import 'lua_api_panel.dart';
import 'lua_code_editor_view.dart';

/// 独立的「Lua」开发工具页（纯 Fluent 2）。
class LuaPage extends StatefulWidget {
  const LuaPage({
    super.key,
    required this.workspaceService,
    this.statusBar,
  });

  final LuaWorkspaceService workspaceService;
  final StatusBarService? statusBar;

  @override
  State<LuaPage> createState() => _LuaPageState();
}

enum _CreateScriptChoice {
  general,
  interactionControl,
  interactionFileSend,
  interactionFileReceive;

  String label(AppLocalizations l10n) => switch (this) {
    _CreateScriptChoice.general => l10n.luaTemplateGeneral,
    _CreateScriptChoice.interactionControl =>
      l10n.luaTemplateInteractionControl,
    _CreateScriptChoice.interactionFileSend =>
      l10n.luaTemplateInteractionFileSend,
    _CreateScriptChoice.interactionFileReceive =>
      l10n.luaTemplateInteractionFileReceive,
  };
}

class _LuaPageState extends State<LuaPage> {
  LuaScriptCategory? _selectedCategory;
  String? _selectedId;
  bool _interactionGroupExpanded = true;
  bool _generalGroupExpanded = true;

  late final CodeLineEditingController _codeController =
      CodeLineEditingController();
  late final CodeFindController _findController = CodeFindController(
    _codeController,
  );
  final FocusNode _editorFocus = FocusNode();
  final FocusNode _consoleFocus = FocusNode();
  final _action = FluentDialogAction();

  Timer? _validationTimer;
  bool _syncingEditor = false;
  bool _showApi = false;
  double _apiHeightRatio = 0.5;
  int _bottomTab = 0; // 0=输出(仅通用), 1=诊断
  bool _bottomCollapsed = false;
  double _bottomHeight = 180;

  FileDialogFilter _luaFileType(AppLocalizations l10n) =>
      FileDialogFilter(l10n.luaFileFilterLabel, const ['lua']);

  bool get _busy => _action.busy;

  InteractionDraft? get _selectedInteraction =>
      _selectedCategory == LuaScriptCategory.interaction
      ? widget.workspaceService.interactionDrafts
            .where((d) => d.id == _selectedId)
            .firstOrNull
      : null;

  LuaGeneralDraft? get _selectedGeneral =>
      _selectedCategory == LuaScriptCategory.general
      ? widget.workspaceService.draftById(_selectedId ?? '')
      : null;

  @override
  void initState() {
    super.initState();
    _action.addListener(_onStateChanged);
    widget.workspaceService.addListener(_syncStatusBar);
    _selectInitialIfNeeded();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncStatusBar();
  }

  void _syncStatusBar() {
    if (!mounted) return;
    final l10n = context.l10n;
    final interactions = widget.workspaceService.interactionDrafts;
    final generals = widget.workspaceService.generalDrafts;
    final suffix = widget.workspaceService.isRunning
        ? ' · ${l10n.luaStateRunning}'
        : '';
    widget.statusBar?.update(
      PageModuleId.lua,
      StatusBarInfo(
        text: l10n.luaStatusSummary(interactions.length, generals.length, suffix),
        icon: FluentAppIcons.code,
      ),
    );
  }

  void _selectInitialIfNeeded() {
    if (_selectedId != null) return;
    final firstInteraction = widget.workspaceService.interactionDrafts.firstOrNull;
    if (firstInteraction != null) {
      _selectScript(
        LuaScriptCategory.interaction,
        firstInteraction.id,
        triggerValidation: false,
      );
      return;
    }
    final firstGeneral = widget.workspaceService.generalDrafts.firstOrNull;
    if (firstGeneral != null) {
      _selectScript(
        LuaScriptCategory.general,
        firstGeneral.id,
        triggerValidation: false,
      );
    }
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  void _selectScript(
    LuaScriptCategory category,
    String id, {
    bool triggerValidation = true,
  }) {
    _validationTimer?.cancel();
    _selectedCategory = category;
    _selectedId = id;
    _bottomTab = category == LuaScriptCategory.interaction ? 1 : 0;
    final source = category == LuaScriptCategory.interaction
        ? _selectedInteraction?.source ?? ''
        : _selectedGeneral?.source ?? '';
    _syncingEditor = true;
    _codeController.text = source;
    _syncingEditor = false;
    if (triggerValidation && category == LuaScriptCategory.interaction) {
      final draft = _selectedInteraction;
      if (draft != null && !draft.runnable) {
        unawaited(widget.workspaceService.validateInteraction(id));
      }
    }
    if (mounted) setState(() {});
  }

  void _onCodeChanged(CodeLineEditingValue value) {
    if (_syncingEditor) return;
    final text = value.codeLines.asString(TextLineBreak.lf);
    if (_selectedCategory == LuaScriptCategory.interaction) {
      final draft = _selectedInteraction;
      if (draft == null || draft.source == text) return;
      draft.setSource(text);
      _scheduleValidation();
    } else if (_selectedCategory == LuaScriptCategory.general) {
      final draft = _selectedGeneral;
      if (draft == null || draft.source == text) return;
      draft.setSource(text);
      _scheduleValidation();
    }
  }

  void _scheduleValidation() {
    _validationTimer?.cancel();
    _validationTimer = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      if (_selectedCategory == LuaScriptCategory.interaction &&
          _selectedInteraction != null) {
        unawaited(
          widget.workspaceService.validateInteraction(_selectedInteraction!.id),
        );
      } else if (_selectedCategory == LuaScriptCategory.general &&
          _selectedGeneral != null) {
        unawaited(
          widget.workspaceService.validateGeneralScript(_selectedGeneral!.id),
        );
      }
    });
  }

  Future<void> _perform(Future<void> Function() action) => _action.run(
    action,
    onFailed: (error) => showFluentToast('$error', kind: FluentToastKind.error),
  );

  Future<void> _saveCurrent() async {
    if (_selectedCategory == LuaScriptCategory.interaction &&
        _selectedInteraction != null) {
      await _perform(
        () => widget.workspaceService.saveInteraction(_selectedInteraction!.id),
      );
      if (mounted) {
        showFluentToast(
          context.l10n.luaToastInteractionSaved,
          kind: FluentToastKind.success,
        );
      }
    } else if (_selectedCategory == LuaScriptCategory.general &&
        _selectedGeneral != null) {
      await _perform(
        () => widget.workspaceService.saveGeneralScript(_selectedGeneral!.id),
      );
      if (mounted) {
        showFluentToast(
          context.l10n.luaToastGeneralSaved,
          kind: FluentToastKind.success,
        );
      }
    }
  }

  Future<void> _validateCurrentInteraction(InteractionDraft draft) async {
    _validationTimer?.cancel();
    try {
      final result = await widget.workspaceService.validateInteraction(draft.id);
      if (!mounted || _selectedId != draft.id) return;
      final l10n = context.l10n;
      switch (result.status) {
        case InteractionValidationStatus.superseded:
          showFluentToast(
            l10n.luaToastValidationStale,
            kind: FluentToastKind.warning,
          );
        case InteractionValidationStatus.passed:
          showFluentToast(
            l10n.luaToastValidationPassed,
            kind: FluentToastKind.success,
          );
        case InteractionValidationStatus.failed:
          setState(() {
            _bottomCollapsed = false;
            _bottomTab = 1;
          });
          showFluentToast(
            l10n.luaToastValidationFailed(result.diagnostics.length),
            kind: FluentToastKind.error,
          );
      }
    } catch (error) {
      if (mounted) {
        showFluentToast(
          context.l10n.luaToastValidationError(error.toString()),
          kind: FluentToastKind.error,
        );
      }
    }
  }

  Future<void> _runOrStopGeneral(LuaGeneralDraft draft) async {
    if (widget.workspaceService.isRunning) {
      await _perform(() => widget.workspaceService.stopRun());
      return;
    }
    setState(() {
      _bottomCollapsed = false;
      _bottomTab = 0;
    });
    await _perform(() => widget.workspaceService.runDraft(draft.id));
  }

  Future<void> _importScript() => _perform(() async {
    final l10n = context.l10n;
    final file = await FileDialogs.openFile(filter: _luaFileType(l10n));
    if (file == null || !mounted) return;
    final currentL10n = context.l10n;
    final source = await file.readAsString();
    final name = file.name.replaceFirst(
      RegExp(r'\.lua$', caseSensitive: false),
      '',
    );
    if (isInteractionLuaSource(source)) {
      final created = widget.workspaceService.createInteraction(
        name,
        InteractionPurpose.control,
        source: source,
      );
      _selectScript(LuaScriptCategory.interaction, created.id);
      showFluentToast(
        currentL10n.luaToastImportedInteraction,
        kind: FluentToastKind.success,
      );
    } else {
      final created = widget.workspaceService.createGeneralScript(
        name,
        source: source,
      );
      _selectScript(LuaScriptCategory.general, created.id);
      showFluentToast(
        currentL10n.luaToastImportedGeneral,
        kind: FluentToastKind.success,
      );
    }
  });

  Future<void> _exportScript() => _perform(() async {
    final l10n = context.l10n;
    String name;
    String source;
    if (_selectedCategory == LuaScriptCategory.interaction &&
        _selectedInteraction != null) {
      name = _selectedInteraction!.name;
      source = _selectedInteraction!.source;
    } else if (_selectedCategory == LuaScriptCategory.general &&
        _selectedGeneral != null) {
      name = _selectedGeneral!.name;
      source = _selectedGeneral!.source;
    } else {
      return;
    }
    final safeName = name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_');
    final target = await FileDialogs.savePath(
      suggestedName: '$safeName.lua',
      filter: _luaFileType(l10n),
    );
    if (target != null) {
      await XFile.fromData(utf8.encode(source)).saveTo(target);
      if (mounted) {
        showFluentToast(
          context.l10n.luaToastExported,
          kind: FluentToastKind.success,
        );
      }
    }
  });

  void _handleCreateChoice(_CreateScriptChoice choice) {
    final l10n = context.l10n;
    switch (choice) {
      case _CreateScriptChoice.general:
        final created = widget.workspaceService.createGeneralScript(
          l10n.luaDefaultGeneralName,
        );
        setState(() => _generalGroupExpanded = true);
        _selectScript(LuaScriptCategory.general, created.id);
      case _CreateScriptChoice.interactionControl:
        final created = widget.workspaceService.createInteraction(
          l10n.luaDefaultControlName,
          InteractionPurpose.control,
        );
        setState(() => _interactionGroupExpanded = true);
        _selectScript(LuaScriptCategory.interaction, created.id);
      case _CreateScriptChoice.interactionFileSend:
        final created = widget.workspaceService.createInteraction(
          l10n.luaDefaultFileSendName,
          InteractionPurpose.fileSend,
        );
        setState(() => _interactionGroupExpanded = true);
        _selectScript(LuaScriptCategory.interaction, created.id);
      case _CreateScriptChoice.interactionFileReceive:
        final created = widget.workspaceService.createInteraction(
          l10n.luaDefaultFileReceiveName,
          InteractionPurpose.fileReceive,
        );
        setState(() => _interactionGroupExpanded = true);
        _selectScript(LuaScriptCategory.interaction, created.id);
    }
  }

  void _renameInteraction(InteractionDraft target) {
    final l10n = context.l10n;
    showFluentDialog<void>(
      context: context,
      builder: (_) => FluentNameDialog(
        title: l10n.luaRenameInteractionTitle,
        initialName: target.name,
        onConfirm: target.rename,
      ),
    );
  }

  void _renameGeneral(LuaGeneralDraft target) {
    final l10n = context.l10n;
    showFluentDialog<void>(
      context: context,
      builder: (_) => FluentNameDialog(
        title: l10n.luaRenameGeneralTitle,
        initialName: target.name,
        onConfirm: target.rename,
      ),
    );
  }

  Future<void> _deleteInteraction(InteractionDraft draft) async {
    if (widget.workspaceService.isInteractionLeased(draft.id)) {
      await _perform(() => widget.workspaceService.deleteInteraction(draft.id));
      return;
    }
    if (widget.workspaceService.isInteractionReferenced(draft.id)) {
      final confirmed = await showFluentDialog<bool>(
        context: context,
        builder: (context) {
          final l10n = context.l10n;
          return FluentDialog(
            title: Text(l10n.luaDeleteInteractionTitle),
            content: Text(l10n.luaDeleteInteractionConfirm(draft.name)),
            actions: [
              FluentButton(
                label: l10n.commonCancel,
                onPressed: () => Navigator.pop(context, false),
              ),
              FluentButton(
                label: l10n.luaDeleteConfirmButton,
                variant: FluentButtonVariant.danger,
                onPressed: () => Navigator.pop(context, true),
              ),
            ],
          );
        },
      );
      if (confirmed != true || !mounted) return;
    }
    await _perform(() async {
      await widget.workspaceService.deleteInteraction(draft.id);
      if (_selectedCategory == LuaScriptCategory.interaction &&
          _selectedId == draft.id) {
        _selectedId = null;
        _selectedCategory = null;
        _selectInitialIfNeeded();
      }
    });
  }

  Future<void> _deleteGeneral(LuaGeneralDraft draft) async {
    await _perform(() async {
      await widget.workspaceService.deleteGeneralScript(draft.id);
      if (_selectedCategory == LuaScriptCategory.general &&
          _selectedId == draft.id) {
        _selectedId = null;
        _selectedCategory = null;
        _selectInitialIfNeeded();
      }
    });
  }

  void _jumpToLine(int? oneBasedLine) {
    if (oneBasedLine == null || oneBasedLine < 1) return;
    final index = (oneBasedLine - 1).clamp(
      0,
      (_codeController.lineCount - 1).clamp(0, 1 << 30),
    );
    _codeController.selectLine(index);
    _editorFocus.requestFocus();
  }

  @override
  void dispose() {
    _validationTimer?.cancel();
    widget.workspaceService.removeListener(_syncStatusBar);
    _action.removeListener(_onStateChanged);
    _action.dispose();
    _findController.dispose();
    _codeController.dispose();
    _editorFocus.dispose();
    _consoleFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: mergeListenables([widget.workspaceService, _action]),
      builder: (context, _) {
        final interactions = widget.workspaceService.interactionDrafts;
        final generals = widget.workspaceService.generalDrafts;
        final hasSelection =
            _selectedInteraction != null || _selectedGeneral != null;

        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyS, control: true):
                () => unawaited(_saveCurrent()),
            const SingleActivator(LogicalKeyboardKey.f5): () {
              final gen = _selectedGeneral;
              if (gen != null) unawaited(_runOrStopGeneral(gen));
            },
          },
          child: Row(
            key: const ValueKey('lua-workspace-page'),
            children: [
              _buildSidebar(context, interactions, generals, hasSelection),
              Expanded(child: _buildEditorArea(context)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSidebar(
    BuildContext context,
    List<InteractionDraft> interactions,
    List<LuaGeneralDraft> generals,
    bool hasSelection,
  ) {
    final width = Responsive.densityOf(context) == AppLayoutDensity.compact
        ? 220.0
        : 260.0;
    final l10n = context.l10n;
    final tokens = context.tokens;
    final chrome = WindowChromeInsets.of(context);

    return Container(
      key: const ValueKey('lua-script-sidebar'),
      width: width,
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(right: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: chrome.topBarHeight > 0 ? chrome.topBarHeight : null,
            child: Stack(
              children: [
                const Positioned.fill(child: WindowDragArea()),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    12 + chrome.leadingInset,
                    8,
                    12,
                    8,
                  ),
                  child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.luaFileFilterLabel,
                    style: fluentText(
                      size: FluentFontSizes.bodyCompact,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
                FluentMenuButton<_CreateScriptChoice>(
                  key: const ValueKey('lua-create-menu'),
                  enabled: !_busy,
                  tooltip: l10n.luaNewScript,
                  alignEnd: true,
                  entries: [
                    for (final choice in _CreateScriptChoice.values)
                      FluentMenuItem(value: choice, label: choice.label(l10n)),
                  ],
                  onSelected: _handleCreateChoice,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.controlFillDefault,
                      borderRadius: FluentRadius.controlBorder,
                      border: Border.all(color: tokens.controlStrokeDefault),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: SizedBox(
                        height: 24,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              FluentAppIcons.add,
                              size: 14,
                              color: tokens.textPrimary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              l10n.luaNewScript,
                              style: fluentText(
                                size: FluentFontSizes.bodyMd,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: FluentButton(
                    key: const ValueKey('lua-import-btn'),
                    label: l10n.luaImportScript,
                    tooltip: l10n.luaImportScriptTooltip,
                    icon: FluentAppIcons.upload,
                    size: FluentButtonSize.sm,
                    onPressed: _busy ? null : _importScript,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FluentButton(
                    key: const ValueKey('lua-export-btn'),
                    label: l10n.luaExportScript,
                    tooltip: l10n.luaExportScriptTooltip,
                    icon: FluentAppIcons.download,
                    size: FluentButtonSize.sm,
                    onPressed: _busy || !hasSelection ? null : _exportScript,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                _buildGroupHeader(
                  key: const ValueKey('lua-group-interaction'),
                  title: l10n.luaCategoryInteraction,
                  count: interactions.length,
                  expanded: _interactionGroupExpanded,
                  onToggle: () => setState(
                    () =>
                        _interactionGroupExpanded = !_interactionGroupExpanded,
                  ),
                ),
                if (_interactionGroupExpanded) ...[
                  if (interactions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 4, 8, 8),
                      child: Text(
                        l10n.luaEmptyInteractions,
                        style: fluentText(
                          size: FluentFontSizes.bodySm,
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  for (final d in interactions) _buildInteractionItem(d),
                ],
                const SizedBox(height: 8),
                _buildGroupHeader(
                  key: const ValueKey('lua-group-general'),
                  title: l10n.luaCategoryGeneral,
                  count: generals.length,
                  expanded: _generalGroupExpanded,
                  onToggle: () => setState(
                    () => _generalGroupExpanded = !_generalGroupExpanded,
                  ),
                ),
                if (_generalGroupExpanded) ...[
                  if (generals.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 4, 8, 8),
                      child: Text(
                        l10n.luaEmptyGenerals,
                        style: fluentText(
                          size: FluentFontSizes.bodySm,
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  for (final d in generals) _buildGeneralItem(d),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupHeader({
    required Key key,
    required String title,
    required int count,
    required bool expanded,
    required VoidCallback onToggle,
  }) {
    final tokens = context.tokens;
    return FluentInteraction(
      key: key,
      showBorder: false,
      borderRadius: FluentRadius.smBorder,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      onTap: onToggle,
      child: Row(
        children: [
          Icon(
            expanded
                ? FluentAppIcons.chevronDown
                : FluentAppIcons.chevronRight,
            size: 14,
            color: tokens.textSecondary,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              title,
              style: fluentText(
                size: FluentFontSizes.bodySm,
                weight: FontWeight.w600,
                color: tokens.textSecondary,
              ),
            ),
          ),
          Text(
            '$count',
            style: fluentText(
              size: FluentFontSizes.bodySm,
              color: tokens.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInteractionItem(InteractionDraft d) {
    final tokens = context.tokens;
    final selected =
        _selectedCategory == LuaScriptCategory.interaction &&
        _selectedId == d.id;
    final referenced = widget.workspaceService.isInteractionReferenced(d.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: FluentListDeleteMenu(
        onDelete: () => _deleteInteraction(d),
        child: FluentListItem(
          key: ValueKey('lua-interaction-item-${d.id}'),
          selected: selected,
          onTap: () => _selectScript(LuaScriptCategory.interaction, d.id),
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            children: [
              Icon(
                d.runnable ? FluentAppIcons.code : FluentAppIcons.warning,
                size: 15,
                color: d.runnable
                    ? (selected ? tokens.accentPrimary : tokens.textSecondary)
                    : tokens.statusWarning,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${d.name}${d.isDirty ? ' *' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentText(
                        size: FluentFontSizes.bodyCompact,
                        weight: selected ? FontWeight.w600 : FontWeight.w500,
                        color: tokens.textPrimary,
                      ),
                    ),
                    Text(
                      '${d.validating
                          ? context.l10n.luaStateValidating
                          : d.runnable
                          ? context.l10n.luaStateRunnable
                          : context.l10n.luaStatePendingValidation}${referenced ? context.l10n.luaStateReferencedSuffix : ''}',
                      style: fluentText(
                        size: FluentFontSizes.bodySm,
                        color: tokens.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              FluentButton.icon(
                icon: FluentAppIcons.edit,
                tooltip: context.l10n.luaRenameTooltip,
                size: FluentButtonSize.sm,
                onPressed: _busy ? null : () => _renameInteraction(d),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGeneralItem(LuaGeneralDraft d) {
    final tokens = context.tokens;
    final selected =
        _selectedCategory == LuaScriptCategory.general && _selectedId == d.id;
    final runningThis = widget.workspaceService.runningScriptId == d.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: FluentListDeleteMenu(
        onDelete: () => _deleteGeneral(d),
        child: FluentListItem(
          key: ValueKey('lua-general-item-${d.id}'),
          selected: selected,
          onTap: () => _selectScript(LuaScriptCategory.general, d.id),
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            children: [
              Icon(
                runningThis
                    ? FluentAppIcons.playCircleFilled
                    : (d.hasSyntaxErrors
                          ? FluentAppIcons.error
                          : FluentAppIcons.fileText),
                size: 15,
                color: runningThis
                    ? tokens.statusSuccess
                    : (d.hasSyntaxErrors
                          ? tokens.statusError
                          : (selected
                                ? tokens.accentPrimary
                                : tokens.textSecondary)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${d.name}${d.isDirty ? ' *' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: fluentText(
                        size: FluentFontSizes.bodyCompact,
                        weight: selected ? FontWeight.w600 : FontWeight.w500,
                        color: tokens.textPrimary,
                      ),
                    ),
                    Text(
                      runningThis
                          ? context.l10n.luaStateRunning
                          : (d.hasSyntaxErrors
                                ? context.l10n.luaStateSyntaxError(
                                    d.diagnostics.length,
                                  )
                                : context.l10n.luaCategoryGeneral),
                      style: fluentText(
                        size: FluentFontSizes.bodySm,
                        color: tokens.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              FluentButton.icon(
                icon: FluentAppIcons.edit,
                tooltip: context.l10n.luaRenameTooltip,
                size: FluentButtonSize.sm,
                onPressed: _busy ? null : () => _renameGeneral(d),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEditorArea(BuildContext context) {
    final tokens = context.tokens;
    final interaction = _selectedInteraction;
    final general = _selectedGeneral;

    if (interaction == null && general == null) {
      final chrome = WindowChromeInsets.of(context);
      return Column(
        children: [
          if (chrome.topBarHeight > 0)
            SizedBox(
              height: chrome.topBarHeight,
              child: const WindowDragArea(),
            ),
          Expanded(
            child: FluentEmptyState(
              icon: FluentAppIcons.code,
              title: context.l10n.luaEmptyWorkspaceTitle,
              description: context.l10n.luaEmptyWorkspaceDesc,
            ),
          ),
        ],
      );
    }

    final isGeneral = general != null;
    final title = isGeneral ? general.name : interaction!.name;
    final isDirty = isGeneral ? general.isDirty : interaction!.isDirty;
    final diagnostics = isGeneral
        ? general.diagnostics
        : interaction!.diagnostics;

    return Column(
      key: const ValueKey('lua-editor-workspace'),
      children: [
        _buildToolbar(
          context,
          title: title,
          isGeneral: isGeneral,
          isDirty: isDirty,
          interaction: interaction,
          general: general,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxApiHeight = (constraints.maxHeight - 28).clamp(
                160.0,
                constraints.maxHeight,
              );
              final apiHeight = (maxApiHeight * _apiHeightRatio).clamp(
                160.0,
                maxApiHeight,
              );
              return Stack(
                children: [
                  Positioned.fill(
                    child: LuaCodeEditorView(
                      controller: _codeController,
                      findController: _findController,
                      focusNode: _editorFocus,
                      onChanged: _onCodeChanged,
                    ),
                  ),
                  if (_showApi)
                    Positioned(
                      top: 12,
                      left: 16,
                      right: 16,
                      height: apiHeight,
                      child: LuaApiPanel(
                        onClose: () => setState(() => _showApi = false),
                        onResize: (delta) {
                          if (maxApiHeight <= 0 || delta == 0) return;
                          final minRatio = (160.0 / maxApiHeight).clamp(
                            0.15,
                            1.0,
                          );
                          setState(() {
                            final currentHeight =
                                (_apiHeightRatio * maxApiHeight).clamp(
                                  160.0,
                                  maxApiHeight,
                                );
                            _apiHeightRatio =
                                ((currentHeight + delta) / maxApiHeight).clamp(
                                  minRatio,
                                  1.0,
                                );
                          });
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        _buildBottomPanel(
          context,
          tokens: tokens,
          isGeneral: isGeneral,
          diagnostics: diagnostics,
        ),
      ],
    );
  }

  Widget _buildToolbar(
    BuildContext context, {
    required String title,
    required bool isGeneral,
    required bool isDirty,
    required InteractionDraft? interaction,
    required LuaGeneralDraft? general,
  }) {
    final tokens = context.tokens;
    final chrome = WindowChromeInsets.of(context);
    final isRunning = widget.workspaceService.isRunning;

    return Container(
      height: chrome.topBarHeight > 0 ? chrome.topBarHeight : 44,
      decoration: BoxDecoration(
        color: tokens.bgPanel,
        border: Border(bottom: BorderSide(color: tokens.borderDefault)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: WindowDragArea()),
          Padding(
            padding: EdgeInsets.only(left: 12, right: 12 + chrome.trailingInset),
            child: Row(
        children: [
          FluentTag(
            label: isGeneral
                ? context.l10n.luaCategoryGeneral
                : context.l10n.luaCategoryInteraction,
            variant: isGeneral ? FluentTagVariant.brand : FluentTagVariant.info,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$title${isDirty ? ' *' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: fluentText(
                size: FluentFontSizes.bodyCompact,
                weight: FontWeight.w600,
              ),
            ),
          ),
          FluentButton(
            key: const ValueKey('lua-save-btn'),
            label: context.l10n.commonSave,
            icon: FluentAppIcons.save,
            size: FluentButtonSize.sm,
            onPressed: _busy ? null : _saveCurrent,
          ),
          const SizedBox(width: 6),
          if (isGeneral)
            FluentButton(
              key: const ValueKey('lua-run-btn'),
              label: isRunning ? context.l10n.luaStop : context.l10n.luaRun,
              tooltip: isRunning
                  ? context.l10n.luaStopTooltip
                  : context.l10n.luaRunTooltip,
              icon: isRunning ? FluentAppIcons.stop : FluentAppIcons.play,
              variant: isRunning
                  ? FluentButtonVariant.danger
                  : FluentButtonVariant.accent,
              size: FluentButtonSize.sm,
              onPressed: _busy ? null : () => _runOrStopGeneral(general!),
            )
          else
            FluentButton(
              key: const ValueKey('lua-validate-btn'),
              label: interaction!.validating
                  ? context.l10n.luaValidating
                  : context.l10n.luaValidate,
              icon: FluentAppIcons.verified,
              size: FluentButtonSize.sm,
              onPressed: _busy || interaction.validating
                  ? null
                  : () => _validateCurrentInteraction(interaction),
            ),
          const SizedBox(width: 8),
          FluentButton.icon(
            icon: FluentAppIcons.undo,
            tooltip: context.l10n.luaUndoTooltip,
            size: FluentButtonSize.sm,
            onPressed: _codeController.canUndo ? _codeController.undo : null,
          ),
          const SizedBox(width: 2),
          FluentButton.icon(
            icon: FluentAppIcons.redo,
            tooltip: context.l10n.luaRedoTooltip,
            size: FluentButtonSize.sm,
            onPressed: _codeController.canRedo ? _codeController.redo : null,
          ),
          const SizedBox(width: 6),
          FluentButton.icon(
            key: const ValueKey('lua-find-toggle'),
            icon: FluentAppIcons.search,
            tooltip: context.l10n.luaFindReplaceTooltip,
            size: FluentButtonSize.sm,
            active: _findController.value != null,
            onPressed: () {
              if (_findController.value == null) {
                _findController.findMode();
              } else {
                _findController.close();
              }
              setState(() {});
            },
          ),
          const SizedBox(width: 6),
          FluentButton(
            key: const ValueKey('lua-api-toggle'),
            label: context.l10n.luaDocsTitle,
            icon: FluentAppIcons.book,
            size: FluentButtonSize.sm,
            active: _showApi,
            onPressed: () => setState(() => _showApi = !_showApi),
          ),
        ],
      ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomPanel(
    BuildContext context, {
    required FluentDesignTokens tokens,
    required bool isGeneral,
    required List<ScriptDiagnostic> diagnostics,
  }) {
    final effectiveTab = isGeneral ? _bottomTab : 1;

    return CoreListenableBuilder(
      listenable: widget.workspaceService.consoleChanges,
      builder: (context, _) {
        final consoleEntries = widget.workspaceService.consoleEntries;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
        if (!_bottomCollapsed)
          MouseRegion(
            cursor: SystemMouseCursors.resizeRow,
            child: GestureDetector(
              onVerticalDragUpdate: (details) {
                setState(() {
                  _bottomHeight = (_bottomHeight - details.delta.dy).clamp(
                    96.0,
                    420.0,
                  );
                });
              },
              child: Container(height: 4, color: tokens.borderDefault),
            ),
          )
        else
          FluentDivider(color: tokens.borderDefault),
        Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          color: tokens.bgPanel,
          child: Row(
            children: [
              if (isGeneral) ...[
                FluentButton(
                  key: const ValueKey('lua-tab-output'),
                  label: context.l10n.luaTabOutput(consoleEntries.length),
                  size: FluentButtonSize.sm,
                  active: effectiveTab == 0 && !_bottomCollapsed,
                  onPressed: () => setState(() {
                    _bottomTab = 0;
                    _bottomCollapsed = false;
                  }),
                ),
                const SizedBox(width: 6),
              ],
              FluentButton(
                key: const ValueKey('lua-tab-diagnostics'),
                label: context.l10n.luaTabDiagnostics(diagnostics.length),
                size: FluentButtonSize.sm,
                active: effectiveTab == 1 && !_bottomCollapsed,
                onPressed: () => setState(() {
                  _bottomTab = 1;
                  _bottomCollapsed = false;
                }),
              ),
              const Spacer(),
              if (isGeneral && effectiveTab == 0 && !_bottomCollapsed) ...[
                FluentButton.icon(
                  icon: FluentAppIcons.copyAll,
                  tooltip: context.l10n.luaCopyOutputTooltip,
                  size: FluentButtonSize.sm,
                  onPressed: consoleEntries.isEmpty
                      ? null
                      : () async {
                          final text = consoleEntries
                              .map(
                                (e) =>
                                    '[${_formatTime(e.timestamp)}] ${e.message}',
                              )
                              .join('\n');
                          await Clipboard.setData(ClipboardData(text: text));
                          if (context.mounted) {
                            showFluentToast(
                              context.l10n.luaCopiedOutputToast,
                              kind: FluentToastKind.success,
                            );
                          }
                        },
                ),
                const SizedBox(width: 4),
                FluentButton.icon(
                  icon: FluentAppIcons.deleteSweep,
                  tooltip: context.l10n.luaClearOutputTooltip,
                  size: FluentButtonSize.sm,
                  onPressed: consoleEntries.isEmpty
                      ? null
                      : widget.workspaceService.clearConsole,
                ),
                const SizedBox(width: 4),
              ],
              FluentButton.icon(
                icon: _bottomCollapsed
                    ? FluentAppIcons.chevronUp
                    : FluentAppIcons.chevronDown,
                tooltip: _bottomCollapsed
                    ? context.l10n.luaExpandPanelTooltip
                    : context.l10n.luaCollapsePanelTooltip,
                size: FluentButtonSize.sm,
                onPressed: () =>
                    setState(() => _bottomCollapsed = !_bottomCollapsed),
              ),
            ],
          ),
        ),
        if (!_bottomCollapsed)
          Container(
            height: _bottomHeight,
            width: double.infinity,
            color: tokens.bgCanvas,
            child: effectiveTab == 0
                ? _buildConsoleView(tokens, consoleEntries)
                : _buildDiagnosticsView(tokens, diagnostics),
          ),
          ],
        );
      },
    );
  }

  Widget _buildConsoleView(
    FluentDesignTokens tokens,
    List<LuaConsoleEntry> entries,
  ) {
    if (entries.isEmpty) {
      return Center(
        child: Text(
          context.l10n.luaOutputEmptyHint,
          style: fluentText(
            size: FluentFontSizes.bodySm,
            color: tokens.textMuted,
          ),
        ),
      );
    }
    return RepaintBoundary(
      child: SelectableRegion(
        focusNode: _consoleFocus,
        selectionControls: emptyTextSelectionControls,
        child: ListView.builder(
          key: const ValueKey('lua-console-list'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '[${_formatTime(entry.timestamp)}] ${entry.message}',
                style: fluentMono(
                  size: FluentFontSizes.bodySm,
                  height: 1.45,
                  color: entry.isError
                      ? tokens.statusError
                      : tokens.textPrimary,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildDiagnosticsView(
    FluentDesignTokens tokens,
    List<ScriptDiagnostic> diagnostics,
  ) {
    if (diagnostics.isEmpty) {
      return Center(
        child: Text(
          context.l10n.luaDiagnosticsEmptyHint,
          style: fluentText(
            size: FluentFontSizes.bodySm,
            color: tokens.textMuted,
          ),
        ),
      );
    }
    return ListView.separated(
      key: const ValueKey('lua-diagnostics-list'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: diagnostics.length,
      separatorBuilder: (_, _) => const SizedBox(height: 4),
      itemBuilder: (context, index) {
        final diag = diagnostics[index];
        return FluentInteraction(
          showBorder: false,
          borderRadius: FluentRadius.smBorder,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          onTap: diag.line == null ? null : () => _jumpToLine(diag.line),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(FluentAppIcons.error, size: 15, color: tokens.statusError),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$diag',
                  style: fluentMono(
                    size: FluentFontSizes.bodySm,
                    color: tokens.statusError,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _formatTime(DateTime t) {
    String p2(int v) => v.toString().padLeft(2, '0');
    String p3(int v) => v.toString().padLeft(3, '0');
    return '${p2(t.hour)}:${p2(t.minute)}:${p2(t.second)}.${p3(t.millisecond)}';
  }
}
