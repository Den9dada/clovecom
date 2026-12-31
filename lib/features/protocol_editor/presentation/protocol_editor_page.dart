/// 协议编辑器页（纯 Fluent 2）。
library;

import 'dart:convert';

import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import 'package:cross_file/cross_file.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../../../shared/platform/core_listenable_bridge.dart';
import '../../../shared/platform/file_dialogs.dart';
import '../../../shared/workbench/page_module_id.dart';
import '../../../shared/workbench/status_bar_service.dart';
import '../protocol_editor.dart';
import 'protocol_field_library.dart';
import 'protocol_message_editor.dart';
import 'protocol_tree_panel.dart';

/// 协议编辑器页面：直接面向应用级 [ProtocolLibrary] 深模块。
class ProtocolEditorPage extends StatefulWidget {
  const ProtocolEditorPage({super.key, this.library});

  final ProtocolLibrary? library;

  @override
  State<ProtocolEditorPage> createState() => _ProtocolEditorPageState();
}

class _ProtocolEditorPageState extends State<ProtocolEditorPage> {
  int _panelTab = 0; // 0=帧结构 1=二进制预览
  Object? _selectedFieldIdentity;
  String? _selectedProtocolId;
  String? _activeDraftId;
  bool _fieldLibraryCollapsed = false;
  bool _transferring = false;
  final Set<String> _collapsedProtocols = {};
  final _action = FluentDialogAction();
  ProtocolLibrary? _boundLibrary;
  StatusBarService? _statusBar;

  ProtocolLibrary get _library =>
      widget.library ?? context.read<ProtocolLibrary>();

  ProtocolDraft? get _draft => _library.protocolDrafts
      .where((d) => d.id == _selectedProtocolId)
      .firstOrNull;

  @override
  void initState() {
    super.initState();
    _action.addListener(_onActionChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _statusBar = context.read<StatusBarService?>();
    final lib = _library;
    if (!identical(_boundLibrary, lib)) {
      _boundLibrary?.removeListener(_syncStatusBar);
      _boundLibrary = lib;
      lib.addListener(_syncStatusBar);
    }
    _selectedProtocolId ??= lib.protocolDrafts.firstOrNull?.id;
    _syncStatusBar();
  }

  void _syncStatusBar() {
    final lib = _boundLibrary;
    if (lib == null || !mounted) return;
    _statusBar?.update(
      PageModuleId.protocolEditor,
      StatusBarInfo(
        text: context.l10n.protocolStatusSummary(lib.savedProtocols.length),
        icon: FluentAppIcons.schema,
      ),
    );
  }

  void _onActionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _boundLibrary?.removeListener(_syncStatusBar);
    _action.removeListener(_onActionChanged);
    _action.dispose();
    super.dispose();
  }

  void _selectProtocol(String id) {
    if (_selectedProtocolId == id) return;
    setState(() => _selectedProtocolId = id);
  }

  Future<void> _perform(Future<void> Function() action) => _action.run(
    action,
    onFailed: (error) => showFluentToast(
      localizeCoreError(context, error),
      kind: FluentToastKind.error,
    ),
  );

  Future<void> _saveProtocol(String id) =>
      _perform(() => _library.saveProtocol(id));

  Future<void> _deleteProtocol(ProtocolDraft draft) async {
    if (_library.isReferenced(draft.id)) {
      final confirmed = await showFluentDialog<bool>(
        context: context,
        builder: (context) {
          final l10n = context.l10n;
          return FluentDialog(
            title: Text(l10n.protocolDeleteTitle),
            content: Text(
              l10n.protocolDeleteReferencedConfirm(
                '${draft.values['name'] ?? draft.id}',
              ),
            ),
            actions: [
              FluentButton(
                label: l10n.commonCancel,
                onPressed: () => Navigator.pop(context, false),
              ),
              FluentButton(
                label: l10n.commonDelete,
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
      await _library.deleteProtocol(draft.id);
      if (_selectedProtocolId == draft.id && mounted) {
        setState(() {
          _selectedProtocolId = _library.protocolDrafts.firstOrNull?.id;
        });
      }
    });
  }

  FileDialogFilter _protocolFileType(AppLocalizations l10n) => FileDialogFilter(
    l10n.protocolJsonFilter,
    const ['json'],
    uniformTypeIdentifiers: const ['public.json'],
  );

  Future<void> _importProtocol() async {
    final l10n = context.l10n;
    setState(() => _transferring = true);
    try {
      final file = await FileDialogs.openFile(filter: _protocolFileType(l10n));
      if (file == null || !mounted) return;
      final content = await file.readAsString();
      if (!mounted) return;
      final draft = _library.importProtocol(content);
      _selectProtocol(draft.id);
      showFluentToast(
        context.l10n.protocolImportSuccess,
        kind: FluentToastKind.success,
      );
    } catch (error) {
      if (mounted) {
        showFluentToast(
          context.l10n.protocolImportFailed(localizeCoreError(context, error)),
          kind: FluentToastKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  Future<void> _exportProtocol() async {
    final draft = _draft;
    if (draft == null) return;
    final l10n = context.l10n;
    setState(() => _transferring = true);
    try {
      final content = _library.exportProtocol(draft.id);
      final name = (draft.values['name'] as String).replaceAll(
        RegExp(r'[<>:"/\\|?*\x00-\x1F]'),
        '_',
      );
      final path = await FileDialogs.savePath(
        suggestedName: '$name.json',
        filter: _protocolFileType(l10n),
      );
      if (path == null || !mounted) return;
      await XFile.fromData(
        utf8.encode(content),
        mimeType: 'application/json',
        name: '$name.json',
      ).saveTo(path);
      if (mounted) {
        showFluentToast(
          context.l10n.protocolExportSuccess,
          kind: FluentToastKind.success,
        );
      }
    } catch (error) {
      if (mounted) {
        showFluentToast(
          context.l10n.protocolExportFailed(localizeCoreError(context, error)),
          kind: FluentToastKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = _library;
    return ListenableBuilder(
      listenable: mergeListenables([library, _action]),
      builder: (context, _) {
        if (_activeDraftId != _draft?.id) {
          _activeDraftId = _draft?.id;
          _selectedFieldIdentity = null;
        }
        final selectedIndex = _draft == null || _selectedFieldIdentity == null
            ? -1
            : List.generate(
                _draft!.fieldCount,
                _draft!.fieldIdentity,
              ).indexOf(_selectedFieldIdentity!);
        return Column(
          children: [
            ProtocolFieldLibrary(
              draft: _draft,
              collapsed: _fieldLibraryCollapsed,
              onToggle: () => setState(
                () => _fieldLibraryCollapsed = !_fieldLibraryCollapsed,
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  ProtocolTreePanel(
                    library: library,
                    selectedProtocolId: _selectedProtocolId,
                    onSelectProtocol: _selectProtocol,
                    onDeleteProtocol: _deleteProtocol,
                    onImport: _transferring ? null : _importProtocol,
                    onExport: _transferring || _draft == null
                        ? null
                        : _exportProtocol,
                    collapsedProtocols: _collapsedProtocols,
                    onToggle: (id) => setState(() {
                      if (!_collapsedProtocols.add(id)) {
                        _collapsedProtocols.remove(id);
                      }
                    }),
                  ),
                  Expanded(
                    child: _draft == null
                        ? FluentEmptyState(
                            icon: FluentAppIcons.fileText,
                            title: context.l10n.protocolEmptyTitle,
                            description: context.l10n.protocolEmptyDesc,
                          )
                        : ProtocolMessageEditor(
                            key: ValueKey(
                              '${_draft!.id}:${_draft!.selectedMessageIndex}',
                            ),
                            library: library,
                            lastError: _action.error,
                            onSaveProtocol: _saveProtocol,
                            onSelectProtocol: _selectProtocol,
                            draft: _draft!,
                            panelTab: _panelTab,
                            selectedFieldIndex: selectedIndex < 0
                                ? null
                                : selectedIndex,
                            onPanelTab: (index) =>
                                setState(() => _panelTab = index),
                            onSelectField: (index) {
                              FocusManager.instance.primaryFocus?.unfocus();
                              setState(
                                () => _selectedFieldIdentity = index == null
                                    ? null
                                    : _draft!.fieldIdentity(index),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
