/// 协议编辑器页：协议列表 + 字段库 + 帧结构 + 属性面板 + 二进制预览。
///
/// 设计稿：`.design/clovertls-ui/pages/protocol-editor.html` 的 workspace 区域。
/// 后端：[ProtocolDraft] 提供 set/addField/updateField/removeField/moveField
/// 与 testHex/generateSampleHex；通过 [ProtocolLibrary] 持久化。
library;

import 'dart:convert';

import 'interaction_editor.dart';
import 'protocol_message_editor.dart';
import 'protocol_tree_panel.dart';
import 'protocol_field_library.dart';

import 'package:cross_file/cross_file.dart';
import 'package:provider/provider.dart';
import 'package:material_ui/material_ui.dart';

import '../application/drafts.dart';
import '../protocol_editor.dart';
import '../../../shared/workbench/status_bar_service.dart';
import '../../../shared/workbench/page_module_id.dart';
import '../../../shared/platform/file_dialogs.dart';
import '../../../shared/design_system/widgets/ds_toast.dart';
import '../../../shared/design_system/widgets/ds_widgets.dart';

/// 协议编辑器页面：直接面向应用级 [ProtocolLibrary] 深模块。
class ProtocolEditorPage extends StatefulWidget {
  const ProtocolEditorPage({super.key, this.library});

  final ProtocolLibrary? library;

  @override
  State<ProtocolEditorPage> createState() => _ProtocolEditorPageState();
}

class _ProtocolEditorPageState extends State<ProtocolEditorPage> {
  bool _interactionMode = false;
  int _panelTab = 0; // 0=帧结构 1=二进制预览
  Object? _selectedFieldIdentity;
  String? _selectedProtocolId;
  String? _activeDraftId;
  bool _fieldLibraryCollapsed = false;
  bool _transferring = false;
  final Set<String> _collapsedProtocols = {};
  final _action = DsDialogAction();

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
    _selectedProtocolId ??= _library.protocolDrafts.firstOrNull?.id;
  }

  void _onActionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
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
    onFailed: (error) => showDsToast('$error', kind: DsToastKind.error),
  );

  Future<void> _saveProtocol(String id) =>
      _perform(() => _library.saveProtocol(id));

  Future<void> _deleteProtocol(ProtocolDraft draft) async {
    if (_library.isReferenced(draft.id)) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => DsDialog(
          title: const Text('确认删除协议'),
          content: Text(
            '解析协议「${draft.values['name'] ?? draft.id}」正在被通信会话引用，删除后相关会话将自动恢复默认显示，是否继续删除？',
          ),
          actions: [
            DsButton(
              label: '取消',
              onPressed: () => Navigator.pop(context, false),
            ),
            DsButton(
              label: '确认删除',
              variant: DsButtonVariant.danger,
              onPressed: () => Navigator.pop(context, true),
            ),
          ],
        ),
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

  static const _protocolFileType = FileDialogFilter(
    '协议 JSON',
    ['json'],
    uniformTypeIdentifiers: ['public.json'],
  );

  Future<void> _importProtocol() async {
    setState(() => _transferring = true);
    try {
      final file = await FileDialogs.openFile(filter: _protocolFileType);
      if (file == null || !mounted) return;
      final content = await file.readAsString();
      if (!mounted) return;
      final draft = _library.importProtocol(content);
      _selectProtocol(draft.id);
      showDsToast('协议已导入为新草稿，请保存后生效', kind: DsToastKind.success);
    } catch (error) {
      if (mounted) showDsToast('导入协议失败：$error', kind: DsToastKind.error);
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  Future<void> _exportProtocol() async {
    final draft = _draft;
    if (draft == null) return;
    setState(() => _transferring = true);
    try {
      // 在打开文件对话框前校验并固定导出快照。
      final content = _library.exportProtocol(draft.id);
      final name = (draft.values['name'] as String).replaceAll(
        RegExp(r'[<>:"/\\|?*\x00-\x1F]'),
        '_',
      );
      final path = await FileDialogs.savePath(
        suggestedName: '$name.json',
        filter: _protocolFileType,
      );
      if (path == null || !mounted) return;
      await XFile.fromData(
        utf8.encode(content),
        mimeType: 'application/json',
        name: '$name.json',
      ).saveTo(path);
      if (mounted) showDsToast('协议导出成功', kind: DsToastKind.success);
    } catch (error) {
      if (mounted) showDsToast('导出协议失败：$error', kind: DsToastKind.error);
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = _library;
    return ListenableBuilder(
      listenable: Listenable.merge([library, _action]),
      builder: (context, _) {
        context.read<StatusBarService?>()?.update(
          PageModuleId.protocolEditor,
          StatusBarInfo(
            text:
                '协议库：${library.savedProtocols.length} 个解析协议 · ${library.savedInteractions.length} 个交互协议',
            icon: Icons.schema_outlined,
          ),
        );
        final selector = DsSubTabBar(
          selectedIndex: _interactionMode ? 1 : 0,
          onSelected: (index) => setState(() => _interactionMode = index == 1),
          tabs: const [
            DsSubTabItem(label: '解析协议编辑', icon: Icons.schema_outlined),
            DsSubTabItem(label: '交互协议编辑', icon: Icons.code_rounded),
          ],
        );
        if (_interactionMode) {
          return InteractionEditor(
            application: library,
            subTabs: const [
              DsSubTabItem(label: '解析协议编辑', icon: Icons.schema_outlined),
              DsSubTabItem(label: '交互协议编辑', icon: Icons.code_rounded),
            ],
            selectedSubTab: 1,
            onSelectSubTab: (index) =>
                setState(() => _interactionMode = index == 1),
          );
        }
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
            selector,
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
                        ? _emptyState()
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
                              Tooltip.dismissAllToolTips();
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

  Widget _emptyState() => const DsEmptyState(
    icon: Icons.article_outlined,
    title: '暂无协议',
    subtitle: '点击左侧新建或导入解析协议',
  );
}
