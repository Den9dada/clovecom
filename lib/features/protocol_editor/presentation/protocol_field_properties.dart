import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../protocol_editor.dart';

class ProtocolFieldProperties extends StatelessWidget {
  const ProtocolFieldProperties({
    super.key,
    required this.draft,
    required this.selectedIndex,
  });

  final ProtocolDraft draft;
  final int? selectedIndex;

  @override
  Widget build(BuildContext context) {
    final width = Responsive.densityOf(context) == AppLayoutDensity.compact
        ? 240.0
        : 280.0;
    final tokens = context.tokens;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: tokens.bgPanel,
        border: Border(left: BorderSide(color: tokens.borderSubtle)),
      ),
      child: selectedIndex == null || selectedIndex! >= draft.fieldCount
          ? ListView(
              padding: const EdgeInsets.all(24),
              children: [
                _empty(context, context.l10n.protocolSelectFieldHint),
                const SizedBox(height: 20),
                _ProtocolSettings(draft: draft),
              ],
            )
          : _FieldProps(
              key: ObjectKey(draft),
              draft: draft,
              index: selectedIndex!,
            ),
    );
  }

  Widget _empty(BuildContext context, String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(FluentSpacing.s16),
        child: Text(
          message,
          style: fluentText(
            size: FluentFontSizes.bodySm,
            color: context.tokens.textSecondary,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _FieldProps extends StatefulWidget {
  const _FieldProps({super.key, required this.draft, required this.index});
  final ProtocolDraft draft;
  final int index;

  @override
  State<_FieldProps> createState() => _FieldPropsState();
}

class _FieldPropsState extends State<_FieldProps> {
  final ScrollController _scrollController = ScrollController();
  late Map<String, dynamic> _field;
  late TextEditingController _nameController;
  late TextEditingController _sizeController;
  late TextEditingController _sampleController;
  late TextEditingController _descController;
  late TextEditingController _fixedController;
  String? _editError;

  @override
  void initState() {
    super.initState();
    _field = widget.draft.field(widget.index);
    _nameController = TextEditingController(
      text: _field['name'] as String? ?? '',
    );
    _sizeController = TextEditingController(text: '${_field['size'] ?? 1}');
    _sampleController = TextEditingController(
      text: _field['sampleValue'] as String? ?? '',
    );
    _descController = TextEditingController(
      text: _field['description'] as String? ?? '',
    );
    _fixedController = TextEditingController(text: _fixedHex(_field));
  }

  @override
  void didUpdateWidget(covariant _FieldProps oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _editError = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients) {
          _scrollController.jumpTo(0);
        }
      });
    }
    if (oldWidget.index != widget.index ||
        _field.toString() != widget.draft.field(widget.index).toString()) {
      _field = widget.draft.field(widget.index);
      for (final pair in [
        (_nameController, '${_field['name'] ?? ''}'),
        (_sizeController, '${_field['size'] ?? 1}'),
        (_sampleController, '${_field['sampleValue'] ?? ''}'),
        (_descController, '${_field['description'] ?? ''}'),
        (_fixedController, _fixedHex(_field)),
      ]) {
        if (pair.$1.text != pair.$2) pair.$1.text = pair.$2;
      }
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _fixedController.dispose();
    _nameController.dispose();
    _sizeController.dispose();
    _sampleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _update(String key, Object? value) {
    try {
      widget.draft.updateField(widget.index, {key: value});
      setState(() {
        _field = widget.draft.field(widget.index);
        _editError = null;
      });
    } catch (error) {
      setState(() => _editError = error.toString());
      if (key == 'name') _nameController.text = '${_field['name']}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final coverage = widget.draft.coverageOf(widget.index);
    final derived = coverage?.derivedField == _field['name'];
    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.all(24),
      children: [
        _sectionTitle(l10n.protocolFieldPropertiesTitle),
        if (_editError != null)
          Text(
            _editError!,
            style: fluentText(
              size: FluentFontSizes.bodyMd,
              color: tokens.statusError,
            ),
          ),
        Text(
          l10n.protocolByteOffsetValue(
            widget.draft.tryByteOffset(widget.index)?.toString() ??
                l10n.protocolByteOffsetPending,
          ),
          style: fluentMono(size: FluentFontSizes.bodyMd),
        ),
        const SizedBox(height: 12),
        _formRow(
          l10n.protocolFieldNameLabel,
          FluentTextBox(
            key: const ValueKey('protocol-field-name'),
            controller: _nameController,
            expand: true,
            onChanged: (v) => _update('name', v),
          ),
        ),
        _formRow(
          l10n.protocolDataTypeLabel,
          FluentComboBox<String>(
            key: const ValueKey('protocol-field-type'),
            value: _field['type'] as String? ?? 'uint',
            expand: true,
            items: const [
              FluentComboItem(value: 'uint', label: 'uint'),
              FluentComboItem(value: 'sint', label: 'sint'),
              FluentComboItem(value: 'float', label: 'float'),
              FluentComboItem(value: 'bytes', label: 'bytes'),
            ],
            onChanged: (v) => _update('type', v),
          ),
        ),
        _formRow(
          l10n.protocolFieldRoleLabel,
          FluentComboBox<String>(
            key: const ValueKey('protocol-field-role'),
            value: _field['role'] as String? ?? 'data',
            expand: true,
            items: const [
              FluentComboItem(value: 'data', label: 'data'),
              FluentComboItem(value: 'header', label: 'header'),
              FluentComboItem(value: 'frameId', label: 'frameId'),
              FluentComboItem(value: 'length', label: 'length'),
              FluentComboItem(value: 'checksum', label: 'checksum'),
              FluentComboItem(value: 'tail', label: 'tail'),
              FluentComboItem(value: 'skip', label: 'skip'),
            ],
            onChanged: (v) => _update('role', v),
          ),
        ),
        _formRow(
          l10n.protocolLengthBytesLabel,
          FluentTextBox(
            key: const ValueKey('protocol-field-size'),
            controller: _sizeController,
            enabled: !derived,
            keyboardType: TextInputType.number,
            expand: true,
            onChanged: (v) {
              final n = int.tryParse(v);
              _update('size', n ?? v);
            },
          ),
        ),
        if (derived)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              l10n.protocolAutoLengthValue(
                widget.draft.lengthFormula(coverage!),
              ),
              style: fluentText(
                size: FluentFontSizes.bodyMd,
                color: tokens.accentPrimary,
              ),
            ),
          ),
        if (widget.draft.usesLengthCoverage && _field['role'] == 'length')
          _LengthCoverageEditor(
            draft: widget.draft,
            source: _field['name'] as String,
          ),
        _formRow(
          l10n.protocolSampleValueLabel,
          FluentTextBox(
            controller: _sampleController,
            expand: true,
            onChanged: (v) => _update('sampleValue', v),
          ),
        ),
        if (_field['role'] == 'header' || _field['role'] == 'tail')
          _formRow(
            l10n.protocolFixedBytesHexLabel,
            FluentTextBox(
              key: const ValueKey('protocol-field-fixed'),
              controller: _fixedController,
              expand: true,
              placeholder: '55 AA',
              onChanged: (value) {
                try {
                  final bytes = parseHexBytes(value);
                  _update('fixed', bytes.isEmpty ? null : bytes);
                } on FormatException {
                  _update('fixed', null);
                }
              },
            ),
          ),
        const SizedBox(height: FluentSpacing.s8),
        Text(
          l10n.protocolEndianLabel,
          style: fluentText(
            size: FluentFontSizes.bodySm,
            color: tokens.textSecondary,
          ),
        ),
        Row(
          children: [
            _radio('little', l10n.protocolEndianLittle, _field['littleEndian'] == true),
            _radio('big', l10n.protocolEndianBig, _field['littleEndian'] != true),
          ],
        ),
        const SizedBox(height: FluentSpacing.s12),
        if (!widget.draft.usesLengthCoverage)
          Row(
            children: [
              Expanded(child: Text(l10n.protocolPositionFromEnd)),
              FluentToggleSwitch(
                value: _field['fromEnd'] == true,
                onChanged: (value) => _update('fromEnd', value),
              ),
            ],
          ),
        for (final item in [
          ('scale', l10n.protocolScaleLabel),
          ('bias', l10n.protocolBiasLabel),
        ])
          _formRow(
            item.$2,
            FluentTextBox(
              initialValue: '${_field[item.$1]}',
              expand: true,
              onChanged: (value) => _update(item.$1, value),
            ),
          ),
        Text(
          l10n.protocolDescriptionLabel,
          style: fluentText(
            size: FluentFontSizes.bodySm,
            color: tokens.textSecondary,
          ),
        ),
        const SizedBox(height: FluentSpacing.s4),
        FluentTextBox(
          controller: _descController,
          expand: true,
          maxLines: 3,
          onChanged: (value) => _update('description', value),
        ),
        const SizedBox(height: 24),
        const FluentDivider(),
        const SizedBox(height: 20),
        _ProtocolSettings(draft: widget.draft),
      ],
    );
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.only(bottom: FluentSpacing.s8),
    child: Text(
      title,
      style: fluentText(
        size: FluentFontSizes.bodySm,
        weight: FontWeight.w600,
        color: context.tokens.textPrimary,
      ),
    ),
  );

  Widget _formRow(String label, Widget input) => Padding(
    padding: const EdgeInsets.only(bottom: FluentSpacing.s8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: FluentSpacing.s4),
          child: Text(
            label,
            style: fluentText(
              size: FluentFontSizes.bodySm,
              color: context.tokens.textMuted,
            ),
          ),
        ),
        input,
      ],
    ),
  );

  Widget _radio(String value, String label, bool selected) => FluentRadioChoice(
    label: label,
    selected: selected,
    onTap: () => _update('littleEndian', value == 'little'),
  );
}

class _LengthCoverageEditor extends StatelessWidget {
  const _LengthCoverageEditor({required this.draft, required this.source});
  final ProtocolDraft draft;
  final String source;

  @override
  Widget build(BuildContext context) {
    final state = draft.coverageEditor(source);
    final rule = draft.lengthCoverages
        .where((r) => r.lengthField == source)
        .firstOrNull;
    Widget select(
      String key,
      String label,
      String? value,
      ValueChanged<String> update,
    ) {
      final options = switch (key) {
        'start' => state.startOptions,
        'end' => state.endOptions,
        _ => [const CoverageOption(''), ...state.derivedOptions],
      };
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: fluentText(size: FluentFontSizes.bodyMd)),
            const SizedBox(height: 6),
            FluentComboBox<String>(
              key: ValueKey('coverage-$key'),
              value: key == 'derived'
                  ? value ?? ''
                  : (value?.isEmpty == true ? null : value),
              expand: true,
              items: [
                for (final option in options)
                  FluentComboItem(
                    value: option.name,
                    label: option.name.isEmpty
                        ? context.l10n.protocolCoverageNoAuto
                        : option.label,
                  ),
              ],
              onChanged: update,
            ),
          ],
        ),
      );
    }

    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.protocolCoverageTitle,
          style: fluentText(size: FluentFontSizes.bodyBase),
        ),
        const SizedBox(height: 12),
        for (final issue in state.issues)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              issue.message,
              style: fluentText(
                size: FluentFontSizes.bodySm,
                color: context.tokens.statusError,
              ),
            ),
          ),
        select(
          'start',
          l10n.protocolCoverageStart,
          rule?.startField,
          (v) => draft.setLengthCoverage(source, startField: v),
        ),
        select(
          'end',
          l10n.protocolCoverageEnd,
          rule?.endField,
          (v) => draft.setLengthCoverage(source, endField: v),
        ),
        select(
          'derived',
          l10n.protocolCoverageAutoField,
          rule?.derivedField,
          (v) => draft.setLengthCoverage(source, derivedField: v),
        ),
        Text(
          l10n.protocolCoverageHint,
          style: fluentText(size: FluentFontSizes.bodySm),
        ),
        if (rule != null) ...[
          Text(
            state.formula,
            style: fluentText(size: FluentFontSizes.bodyMd),
          ),
          const SizedBox(height: 6),
          FluentButton(
            label: l10n.protocolCoverageRemove,
            size: FluentButtonSize.sm,
            onPressed: () => draft.removeLengthCoverage(source),
          ),
        ],
        const SizedBox(height: 12),
      ],
    );
  }
}

class _ProtocolSettings extends StatelessWidget {
  const _ProtocolSettings({required this.draft});
  final ProtocolDraft draft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final values = draft.values;
    final variable = !draft.usesLengthCoverage && values['lengthField'] != null;
    final mode = draft.usesLengthCoverage
        ? 'coverage'
        : variable
        ? 'length'
        : values['fixedLength'] != null
        ? 'fixed'
        : 'tail';
    Widget form(String label, Widget input) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: fluentText(size: FluentFontSizes.bodyMd)),
          const SizedBox(height: 6),
          input,
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.protocolSettingsTitle,
          style: fluentText(size: FluentFontSizes.bodyBase),
        ),
        const SizedBox(height: 16),
        form(
          l10n.protocolFrameTypeLabel,
          FluentComboBox<String>(
            key: const ValueKey('protocol-frame-mode'),
            value: mode,
            expand: true,
            items: [
              FluentComboItem(
                value: 'fixed',
                label: l10n.protocolFrameTypeFixed,
              ),
              FluentComboItem(
                value: 'length',
                label: l10n.protocolFrameTypeLength,
              ),
              FluentComboItem(
                value: 'tail',
                label: l10n.protocolFrameTypeTail,
              ),
              FluentComboItem(
                value: 'coverage',
                label: l10n.protocolFrameTypeCoverage,
              ),
            ],
            onChanged: (value) {
              draft.setFrameMode(ProtocolFrameMode.values.byName(value));
            },
          ),
        ),
        if (mode == 'fixed')
          form(
            l10n.protocolLengthBytesLabel,
            FluentTextBox(
              initialValue: '${values['fixedLength'] ?? ''}',
              expand: true,
              onChanged: (v) => draft.set('fixedLength', v),
            ),
          )
        else if (variable) ...[
          form(
            l10n.protocolLengthFieldLabel,
            FluentComboBox<String>(
              value: values['lengthField'] as String,
              expand: true,
              items: [
                for (var i = 0; i < draft.fieldCount; i++)
                  if (draft.field(i)['role'] == 'length')
                    FluentComboItem(
                      value: draft.field(i)['name'] as String,
                      label: draft.field(i)['name'] as String,
                    ),
              ],
              onChanged: (v) => draft.set('lengthField', v),
            ),
          ),
          for (final item in [
            ('lengthMultiplier', l10n.protocolLengthMultiplierLabel),
            ('lengthAdjustment', l10n.protocolLengthAdjustmentLabel),
          ])
            form(
              item.$2,
              FluentTextBox(
                initialValue: '${values[item.$1]}',
                expand: true,
                onChanged: (v) => draft.set(item.$1, v),
              ),
            ),
        ],
        if (draft.usesLengthCoverage) ...[
          Text(
            l10n.protocolCoverageConfigHint,
            style: fluentText(size: FluentFontSizes.bodyMd),
          ),
          for (final rule in draft.lengthCoverages)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${rule.lengthField}：${rule.startField} → ${rule.endField}',
                      style: fluentText(size: FluentFontSizes.bodySm),
                    ),
                  ),
                  FluentButton.icon(
                    icon: FluentAppIcons.close,
                    tooltip: l10n.protocolRemoveCoverageTooltip(
                      rule.lengthField,
                    ),
                    size: FluentButtonSize.sm,
                    onPressed: () =>
                        draft.removeLengthCoverage(rule.lengthField),
                  ),
                ],
              ),
            ),
        ],
        form(
          l10n.protocolMaxFrameLengthLabel,
          FluentTextBox(
            key: const ValueKey('protocol-max-frame-length'),
            initialValue: '${values['maxFrameLength']}',
            expand: true,
            keyboardType: TextInputType.number,
            onChanged: (v) => draft.set('maxFrameLength', v),
          ),
        ),
        form(
          l10n.protocolChecksumRuleLabel,
          FluentComboBox<String>(
            value: (values['checksum'] as String?) ?? '',
            expand: true,
            items: [
              FluentComboItem(value: '', label: l10n.protocolChecksumNone),
              const FluentComboItem(value: 'sum8', label: 'SUM8'),
              const FluentComboItem(value: 'xor8', label: 'XOR8'),
              const FluentComboItem(value: 'crc16Modbus', label: 'CRC16 Modbus'),
            ],
            onChanged: (v) => draft.set('checksum', v.isEmpty ? null : v),
          ),
        ),
      ],
    );
  }
}

String _fixedHex(Map<String, dynamic> field) =>
    ((field['fixed'] as List<dynamic>?) ?? [])
        .map(
          (value) =>
              (value as int).toRadixString(16).padLeft(2, '0').toUpperCase(),
        )
        .join(' ');
