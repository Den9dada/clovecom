import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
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
  static const _fontSize = FluentFontSizes.monoCompact;

  final _protocolAnchorKey = GlobalKey();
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
    final l10n = context.l10n;
    final name = _nameCtrl.text.trim();
    final delayMs = int.tryParse(_delayCtrl.text.trim());
    if (delayMs == null || delayMs < 0 || delayMs > 3600000) {
      showFluentToast(l10n.qcDelayRangeError, kind: FluentToastKind.warning);
      return;
    }
    final repeatCount = int.tryParse(_repeatCtrl.text.trim());
    if (repeatCount == null || repeatCount < 1 || repeatCount > 999999) {
      showFluentToast(l10n.qcRepeatRangeError, kind: FluentToastKind.warning);
      return;
    }
    final preservedEnabled = widget.initial?.enabled ?? false;

    if (_kind == QuickCommandKind.file) {
      final filePath = _filePathCtrl.text.trim();
      if (filePath.isEmpty) {
        showFluentToast(l10n.qcFilePathRequired, kind: FluentToastKind.warning);
        return;
      }
      if (_protocolId == null || _protocolId!.isEmpty) {
        showFluentToast(
          l10n.qcFileProtocolRequired,
          kind: FluentToastKind.warning,
        );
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
        showFluentToast(
          l10n.qcHexFormatInvalid,
          kind: FluentToastKind.warning,
        );
        return;
      }
    }
    if (payload.isEmpty && !_appendCR && !_appendLF) {
      showFluentToast(
        l10n.qcPayloadOrEolRequired,
        kind: FluentToastKind.warning,
      );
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

  static String _kindLabel(QuickCommandKind kind, AppLocalizations l10n) =>
      switch (kind) {
        QuickCommandKind.text => l10n.qcKindText,
        QuickCommandKind.hex => 'HEX',
        QuickCommandKind.file => l10n.qcKindFile,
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
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final labelStyle = fluentText(size: _fontSize, color: tokens.textPrimary);
    final isEdit = widget.initial != null;
    final protocols = _protocolsOf(context);
    final selectedProtocolId = protocols.any((p) => p.id == _protocolId)
        ? _protocolId
        : null;

    return Container(
      key: const ValueKey('quick-command-inline-editor'),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: tokens.bgControl,
        border: Border(
          top: BorderSide(
            color: tokens.accentPrimary.withValues(alpha: 0.45),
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
                  isEdit
                      ? l10n.qcEditorEditTitle(widget.sequenceHint)
                      : l10n.qcEditorAddTitle,
                  style: labelStyle.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FluentComboBox<QuickCommandKind>(
                      key: const ValueKey('quick-command-kind-select'),
                      value: _kind,
                      height: _selectHeight,
                      items: [
                        for (final kind in QuickCommandKind.values)
                          FluentComboItem<QuickCommandKind>(
                            value: kind,
                            label: _kindLabel(kind, l10n),
                          ),
                      ],
                      onChanged: _selectKind,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    key: const ValueKey('quick-command-close'),
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onCancel,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        FluentAppIcons.close,
                        size: 14,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // 名称 / 备注（统一 26px 高度与 11.5 字号）
          FluentTextBox(
            key: const ValueKey('quick-command-name-input'),
            controller: _nameCtrl,
            expand: true,
            height: _fieldHeight,
            fontSize: _fontSize,
            placeholder: l10n.qcEditorNamePlaceholder,
            padding: const EdgeInsets.symmetric(horizontal: 6),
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
                            child: FluentTextBox(
                              key: const ValueKey(
                                'quick-command-file-path-input',
                              ),
                              controller: _filePathCtrl,
                              expand: true,
                              height: _fieldHeight,
                              mono: true,
                              fontSize: _fontSize,
                              placeholder: l10n.qcEditorFilePathPlaceholder,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            height: _fieldHeight,
                            child: FluentButton(
                              key: const ValueKey('quick-command-pick-file'),
                              label: l10n.commonBrowse,
                              size: FluentButtonSize.sm,
                              onPressed: () => unawaited(_pickFile()),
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
                          final menuWidth = constraints.hasBoundedWidth
                              ? constraints.maxWidth
                              : 180.0;
                          return FluentMenuButton<String>(
                            key: const ValueKey(
                              'quick-command-protocol-dropdown',
                            ),
                            anchorKey: _protocolAnchorKey,
                            enabled: protocols.isNotEmpty,
                            minWidth: menuWidth,
                            maxWidth: menuWidth,
                            onSelected: (v) => setState(() => _protocolId = v),
                            entries: [
                              for (final proto in protocols)
                                FluentMenuItem<String>(
                                  value: proto.id,
                                  label: proto.name,
                                  selected: proto.id == selectedProtocolId,
                                ),
                            ],
                            child: Container(
                              key: _protocolAnchorKey,
                              height: _fieldHeight,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              decoration: BoxDecoration(
                                color: tokens.bgInput,
                                borderRadius: FluentRadius.controlBorder,
                                border: Border.all(color: tokens.borderSubtle),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      selectedProto?.name ??
                                          (protocols.isEmpty
                                              ? l10n.qcEditorNoFileProtocols
                                              : l10n.qcEditorProtocolDeleted),
                                      overflow: TextOverflow.ellipsis,
                                      style: selectedProto != null
                                          ? labelStyle
                                          : labelStyle.copyWith(
                                              color: tokens.statusError,
                                            ),
                                    ),
                                  ),
                                  Icon(
                                    FluentAppIcons.chevronDown,
                                    size: 13,
                                    color: protocols.isNotEmpty
                                        ? tokens.textSecondary
                                        : tokens.textDisabled,
                                  ),
                                ],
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
                        child: LayoutBuilder(
                          builder: (context, constraints) => FluentTextBox(
                            key: const ValueKey('quick-command-payload-input'),
                            controller: _payloadCtrl,
                            expand: true,
                            height: constraints.maxHeight,
                            maxLines: null,
                            mono: true,
                            fontSize: _fontSize,
                            placeholder: _kind == QuickCommandKind.hex
                                ? l10n.qcEditorHexPlaceholder
                                : l10n.qcEditorTextPlaceholder,
                            padding: const EdgeInsets.all(6),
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
                              child: FluentComboBox<SessionSendChecksum>(
                                key: const ValueKey(
                                  'quick-command-checksum-select',
                                ),
                                value: _checksum,
                                expand: true,
                                height: _selectHeight,
                                items: [
                                  for (final c in SessionSendChecksum.values)
                                    FluentComboItem<SessionSendChecksum>(
                                      value: c,
                                      label: c == SessionSendChecksum.none
                                          ? l10n.commChecksumNone
                                          : c.label,
                                    ),
                                ],
                                onChanged: (v) => setState(() => _checksum = v),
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
                          FluentTooltip(
                            message: l10n.qcEditorDelayUnitTooltip,
                            child: Text(l10n.qcColDelay, style: labelStyle),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: FluentTextBox(
                              key: const ValueKey('quick-command-delay-input'),
                              controller: _delayCtrl,
                              expand: true,
                              height: _compactFieldHeight,
                              mono: true,
                              fontSize: _fontSize,
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              padding: const EdgeInsets.symmetric(horizontal: 6),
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
                          Text(l10n.qcColRepeat, style: labelStyle),
                          const SizedBox(width: 6),
                          Expanded(
                            child: FluentTextBox(
                              key: const ValueKey('quick-command-repeat-input'),
                              controller: _repeatCtrl,
                              expand: true,
                              height: _compactFieldHeight,
                              mono: true,
                              fontSize: _fontSize,
                              textAlign: TextAlign.center,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              padding: const EdgeInsets.symmetric(horizontal: 6),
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
                child: FluentButton(
                  key: const ValueKey('quick-command-save'),
                  label: l10n.commonSave,
                  variant: FluentButtonVariant.accent,
                  size: FluentButtonSize.sm,
                  expand: true,
                  onPressed: _submit,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
