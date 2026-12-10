import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../shared/design_system/widgets/app_dropdown.dart';
import '../../../shared/design_system/widgets/ds_toast.dart';
import '../../../shared/design_system/widgets/ds_widgets.dart';
import '../../../shared/platform/file_dialogs.dart';
import '../../protocol_editor/protocol_editor.dart';
import '../application/communication_sessions.dart';
import '../application/session_send_codec.dart';
import 'quick_command_checkbox.dart';

/// 融入快捷指令栏底部的内嵌新建/编辑区（参考串口助手「添加数据项」面板）。
class QuickCommandEditor extends StatefulWidget {
  const QuickCommandEditor({
    super.key,
    this.initial,
    this.initialKind,
    required this.sequenceHint,
    required this.onSave,
    required this.onCancel,
  });

  final SessionQuickCommand? initial;
  final QuickCommandKind? initialKind;
  final String sequenceHint;
  final ValueChanged<SessionQuickCommand> onSave;
  final VoidCallback onCancel;

  @override
  State<QuickCommandEditor> createState() => _QuickCommandEditorState();
}

class _QuickCommandEditorState extends State<QuickCommandEditor> {
  static const _fieldHeight = 26.0;
  static const _selectHeight = 24.0;
  static const _compactFieldHeight = 24.0;
  static const _actionButtonWidth = 48.0;
  static const _actionButtonHeight = 36.0;
  static const _fontSize = TraeWorkFontSizes.monoCompact;

  late final TextEditingController _nameCtrl;
  late final TextEditingController _payloadCtrl;
  late final TextEditingController _filePathCtrl;
  late final TextEditingController _delayCtrl;
  late final TextEditingController _repeatCtrl;
  late QuickCommandKind _kind;
  late bool _appendCR;
  late bool _appendLF;
  late SessionSendChecksum _checksum;
  String? _protocolId;
  ProtocolLibrary? _library;

  List<InteractionProtocol> _protocolsOf(BuildContext context) {
    final library = _library ?? context.read<ProtocolLibrary?>();
    if (library == null) return const [];
    return library.interactionsFor(
      purposes: const {InteractionPurpose.fileSend},
    );
  }

  void _syncSelectedProtocol() {
    final library = _library;
    if (library == null) return;
    final protocols = library.interactionsFor(
      purposes: const {InteractionPurpose.fileSend},
    );
    if (_protocolId != null && !protocols.any((e) => e.id == _protocolId)) {
      _protocolId = null;
    }
    if (_protocolId == null && widget.initial == null && protocols.isNotEmpty) {
      _protocolId = library.resolveInteractionId(
        purposes: const {InteractionPurpose.fileSend},
        fallbackName: rawBinaryProtocolName,
      );
    }
  }

  void _onCatalogChanged() {
    if (!mounted) return;
    setState(_syncSelectedProtocol);
  }

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    _nameCtrl = TextEditingController(text: init?.name ?? '');
    _payloadCtrl = TextEditingController(
      text: init != null && !init.isFile ? init.payload : '',
    );
    _filePathCtrl = TextEditingController(
      text: init?.filePath ?? (init?.isFile == true ? init!.payload : ''),
    );
    _delayCtrl = TextEditingController(text: '${init?.delayMs ?? 500}');
    _repeatCtrl = TextEditingController(text: '${init?.repeatCount ?? 1}');
    _kind = init?.kind ?? widget.initialKind ?? QuickCommandKind.text;
    _appendCR = init?.appendCR ?? false;
    _appendLF = init?.appendLF ?? false;
    _checksum = init?.checksum ?? SessionSendChecksum.none;
    _protocolId = init?.protocolId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.read<ProtocolLibrary?>();
    if (!identical(next, _library)) {
      _library?.catalogChanges.removeListener(_onCatalogChanged);
      _library = next;
      _library?.catalogChanges.addListener(_onCatalogChanged);
    }
    _syncSelectedProtocol();
  }

  @override
  void dispose() {
    _library?.catalogChanges.removeListener(_onCatalogChanged);
    _library = null;
    _nameCtrl.dispose();
    _payloadCtrl.dispose();
    _filePathCtrl.dispose();
    _delayCtrl.dispose();
    _repeatCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final picked = await FileDialogs.openFile();
    final path = picked?.path;
    if (path == null || path.isEmpty || !mounted) return;
    setState(() => _filePathCtrl.text = path);
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final delayMs = int.tryParse(_delayCtrl.text.trim());
    if (delayMs == null || delayMs < 0 || delayMs > 3600000) {
      showDsToast('延时需为 0 ~ 3600000 之间的整数', kind: DsToastKind.warning);
      return;
    }
    final repeatCount = int.tryParse(_repeatCtrl.text.trim());
    if (repeatCount == null || repeatCount < 1 || repeatCount > 999999) {
      showDsToast('重复次数需为不小于 1 的整数', kind: DsToastKind.warning);
      return;
    }
    final preservedEnabled = widget.initial?.enabled ?? false;

    if (_kind == QuickCommandKind.file) {
      final filePath = _filePathCtrl.text.trim();
      if (filePath.isEmpty) {
        showDsToast('请选择或输入本地文件路径', kind: DsToastKind.warning);
        return;
      }
      if (_protocolId == null || _protocolId!.isEmpty) {
        showDsToast('请从协议库中选择文件发送协议', kind: DsToastKind.warning);
        return;
      }
      widget.onSave(
        SessionQuickCommand(
          name: name,
          payload: filePath,
          kind: QuickCommandKind.file,
          filePath: filePath,
          protocolId: _protocolId,
          enabled: preservedEnabled,
          delayMs: delayMs,
          repeatCount: repeatCount,
        ),
      );
      return;
    }

    var payload = _payloadCtrl.text;
    if (_kind == QuickCommandKind.hex) {
      payload = normalizeHexInput(payload);
      if (tryParseHexBytes(payload) == null) {
        showDsToast('HEX 格式不合法，请输入有效的十六进制字符（0-9、A-F）', kind: DsToastKind.warning);
        return;
      }
    }
    if (payload.isEmpty && !_appendCR && !_appendLF) {
      showDsToast('请输入发送数据或勾选行尾', kind: DsToastKind.warning);
      return;
    }
    widget.onSave(
      SessionQuickCommand(
        name: name,
        payload: payload,
        kind: _kind,
        appendCR: _appendCR,
        appendLF: _appendLF,
        checksum: _checksum,
        enabled: preservedEnabled,
        delayMs: delayMs,
        repeatCount: repeatCount,
      ),
    );
  }

  InputDecoration _singleLineDecoration({
    String? hintText,
    required ColorScheme colors,
    required Color borderColor,
  }) => InputDecoration(
    hintText: hintText,
    hintStyle: TextStyle(
      color: colors.onSurfaceVariant.withValues(alpha: 0.65),
      fontSize: _fontSize,
    ),
    filled: true,
    fillColor: colors.surfaceContainerLow,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(color: borderColor),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(color: borderColor),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(4),
      borderSide: BorderSide(color: colors.primary),
    ),
  );

  static String _kindLabel(QuickCommandKind kind) => switch (kind) {
    QuickCommandKind.text => '文本(T)',
    QuickCommandKind.hex => 'HEX(H)',
    QuickCommandKind.file => '文件(F)',
  };

  void _selectKind(QuickCommandKind kind) {
    if (_kind == kind) return;
    setState(() {
      _kind = kind;
      if (_kind == QuickCommandKind.file && _protocolId == null) {
        _protocolId = _library?.resolveInteractionId(
          purposes: const {InteractionPurpose.fileSend},
          fallbackName: rawBinaryProtocolName,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final borderColor = colors.outlineVariant.withValues(alpha: 0.6);
    final labelStyle = TextStyle(fontSize: _fontSize, color: colors.onSurface);
    final monoStyle = TextStyle(
      fontFamily: DesktopTokens.monoFamily,
      fontSize: _fontSize,
      color: colors.onSurface,
    );
    final isEdit = widget.initial != null;
    final protocols = _protocolsOf(context);
    final selectedProtocolId = protocols.any((p) => p.id == _protocolId)
        ? _protocolId
        : null;

    return Container(
      key: const ValueKey('quick-command-inline-editor'),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        border: Border(
          top: BorderSide(
            color: colors.primary.withValues(alpha: 0.45),
            width: 1.2,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 标题 + 类型下拉选择
          SizedBox(
            height: _selectHeight,
            child: Row(
              children: [
                Text(
                  isEdit ? '编辑 · ${widget.sequenceHint}' : '添加数据项',
                  style: labelStyle.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: DsSelect<QuickCommandKind>(
                      key: const ValueKey('quick-command-kind-select'),
                      value: _kind,
                      height: _selectHeight,
                      fontSize: _fontSize,
                      items: [
                        for (final kind in QuickCommandKind.values)
                          DropdownMenuItem(
                            value: kind,
                            child: Text(_kindLabel(kind)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) _selectKind(value);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                InkWell(
                  key: const ValueKey('quick-command-close'),
                  onTap: widget.onCancel,
                  borderRadius: BorderRadius.circular(3),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      Icons.close,
                      size: 14,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // 名称 / 备注（统一 26px 高度与 11.5 字号）
          SizedBox(
            height: _fieldHeight,
            child: TextField(
              key: const ValueKey('quick-command-name-input'),
              controller: _nameCtrl,
              textAlignVertical: TextAlignVertical.center,
              style: labelStyle,
              decoration: _singleLineDecoration(
                hintText: '名称（选填，留空显示发送图标）',
                colors: colors,
                borderColor: borderColor,
              ),
            ),
          ),
          const SizedBox(height: 6),

          // 中部数据区（撑满固定面板剩余空间，切换 T/H/F 时面板高度不变）
          Expanded(
            child: _kind == QuickCommandKind.file
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: _fieldHeight,
                              child: TextField(
                                key: const ValueKey(
                                  'quick-command-file-path-input',
                                ),
                                controller: _filePathCtrl,
                                textAlignVertical: TextAlignVertical.center,
                                style: monoStyle,
                                decoration: _singleLineDecoration(
                                  hintText: '本地文件路径',
                                  colors: colors,
                                  borderColor: borderColor,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            height: _fieldHeight,
                            child: OutlinedButton(
                              key: const ValueKey('quick-command-pick-file'),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                minimumSize: Size.zero,
                              ),
                              onPressed: () => unawaited(_pickFile()),
                              child: const Text(
                                '浏览',
                                style: TextStyle(fontSize: _fontSize),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final selectedProto = protocols
                              .where((p) => p.id == selectedProtocolId)
                              .firstOrNull;
                          return AppPopupMenuButton<String>(
                            key: const ValueKey(
                              'quick-command-protocol-dropdown',
                            ),
                            enabled: protocols.isNotEmpty,
                            initialValue: selectedProtocolId,
                            menuWidth: constraints.hasBoundedWidth
                                ? constraints.maxWidth
                                : null,
                            onSelected: (v) => setState(() => _protocolId = v),
                            itemBuilder: (_) => [
                              for (final proto in protocols)
                                PopupMenuItem<String>(
                                  value: proto.id,
                                  height: 30,
                                  child: Text(
                                    proto.name,
                                    overflow: TextOverflow.ellipsis,
                                    style: labelStyle,
                                  ),
                                ),
                            ],
                            anchorBuilder: (context, toggle, focusNode) =>
                                SizedBox(
                                  height: _fieldHeight,
                                  child: InkWell(
                                    focusNode: focusNode,
                                    canRequestFocus: protocols.isNotEmpty,
                                    borderRadius: BorderRadius.circular(4),
                                    onTap: protocols.isNotEmpty ? toggle : null,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.surfaceContainerLow,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(color: borderColor),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              selectedProto?.name ??
                                                  (protocols.isEmpty
                                                      ? '协议库中暂无可用文件发送协议'
                                                      : '原协议已删除，请重新选择'),
                                              overflow: TextOverflow.ellipsis,
                                              style: selectedProto != null
                                                  ? labelStyle
                                                  : labelStyle.copyWith(
                                                      color: colors.error,
                                                    ),
                                            ),
                                          ),
                                          Icon(
                                            Icons.arrow_drop_down,
                                            size: 16,
                                            color: protocols.isNotEmpty
                                                ? colors.onSurfaceVariant
                                                : Theme.of(
                                                    context,
                                                  ).disabledColor,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                          );
                        },
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('quick-command-payload-input'),
                          controller: _payloadCtrl,
                          expands: true,
                          minLines: null,
                          maxLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          style: monoStyle,
                          decoration: InputDecoration(
                            hintText: _kind == QuickCommandKind.hex
                                ? 'HEX 字节（如 42 4C 20 24）'
                                : '发送文本数据',
                            hintStyle: TextStyle(
                              color: colors.onSurfaceVariant.withValues(
                                alpha: 0.65,
                              ),
                              fontSize: _fontSize,
                            ),
                            filled: true,
                            fillColor: colors.surfaceContainerLow,
                            isDense: true,
                            contentPadding: const EdgeInsets.all(6),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(4),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(4),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(4),
                              borderSide: BorderSide(color: colors.primary),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: _selectHeight,
                        child: Row(
                          children: [
                            QuickCommandCheckbox(
                              checked: _appendCR,
                              onChanged: () =>
                                  setState(() => _appendCR = !_appendCR),
                            ),
                            const SizedBox(width: 4),
                            Text('CR', style: labelStyle),
                            const SizedBox(width: 10),
                            QuickCommandCheckbox(
                              checked: _appendLF,
                              onChanged: () =>
                                  setState(() => _appendLF = !_appendLF),
                            ),
                            const SizedBox(width: 4),
                            Text('LF', style: labelStyle),
                            const SizedBox(width: 10),
                            Expanded(
                              child: DsSelect<SessionSendChecksum>(
                                key: const ValueKey(
                                  'quick-command-checksum-select',
                                ),
                                value: _checksum,
                                expand: true,
                                height: _selectHeight,
                                fontSize: _fontSize,
                                items: [
                                  for (final c in SessionSendChecksum.values)
                                    DropdownMenuItem(
                                      value: c,
                                      child: Text(
                                        c.label,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (v) {
                                  if (v != null) {
                                    setState(() => _checksum = v);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 6),

          // 底行：左侧延时/重复纵向排列 + 右侧保存按键
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: _compactFieldHeight,
                      child: Row(
                        children: [
                          Tooltip(
                            message: '单位：ms',
                            child: Text('延时', style: labelStyle),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: SizedBox(
                              height: _compactFieldHeight,
                              child: TextField(
                                key: const ValueKey(
                                  'quick-command-delay-input',
                                ),
                                controller: _delayCtrl,
                                textAlign: TextAlign.center,
                                textAlignVertical: TextAlignVertical.center,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                style: monoStyle,
                                decoration: _singleLineDecoration(
                                  colors: colors,
                                  borderColor: borderColor,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: _compactFieldHeight,
                      child: Row(
                        children: [
                          Text('重复', style: labelStyle),
                          const SizedBox(width: 6),
                          Expanded(
                            child: SizedBox(
                              height: _compactFieldHeight,
                              child: TextField(
                                key: const ValueKey(
                                  'quick-command-repeat-input',
                                ),
                                controller: _repeatCtrl,
                                textAlign: TextAlign.center,
                                textAlignVertical: TextAlignVertical.center,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                style: monoStyle,
                                decoration: _singleLineDecoration(
                                  colors: colors,
                                  borderColor: borderColor,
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
              const SizedBox(width: 8),
              SizedBox(
                width: _actionButtonWidth,
                height: _actionButtonHeight,
                child: FilledButton(
                  key: const ValueKey('quick-command-save'),
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppRadius.mdBorder,
                    ),
                  ),
                  onPressed: _submit,
                  child: const Text(
                    '保存',
                    style: TextStyle(fontSize: _fontSize),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
