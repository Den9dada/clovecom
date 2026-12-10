import 'package:material_ui/material_ui.dart';

import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../shared/design_system/widgets/ds_widgets.dart';
import 'package:clovecom_core/features/protocol_editor/application/drafts.dart';
import '../protocol_editor.dart';
import '../../../shared/design_system/layout/responsive.dart';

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
    // 紧凑密度下属性面板收窄，为帧结构编辑区保留空间。
    final width = Responsive.densityOf(context) == AppLayoutDensity.compact
        ? 240.0
        : 280.0;
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(left: BorderSide(color: colors.outlineVariant)),
      ),
      child: selectedIndex == null || selectedIndex! >= draft.fieldCount
          ? ListView(
              padding: const EdgeInsets.all(28),
              children: [
                _empty(context, '选择字段查看属性'),
                const SizedBox(height: 24),
                _ProtocolSettings(draft: draft),
              ],
            )
          : _FieldProps(
              // 切换字段只更新数据，保留表单和滚动容器的语义节点。
              key: ObjectKey(draft),
              draft: draft,
              index: selectedIndex!,
            ),
    );
  }

  Widget _empty(BuildContext context, String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(TraeWorkSpacers.s16),
        child: Text(
          message,
          style: traeworkText(
            size: TraeWorkFontSizes.bodySm,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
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
    final coverage = widget.draft.coverageOf(widget.index);
    final derived = coverage?.derivedField == _field['name'];
    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.all(28),
      children: [
        _sectionTitle('字段属性'),
        if (_editError != null)
          Text(
            _editError!,
            style: traeworkText(
              size: TraeWorkFontSizes.bodyMd,
              color: context.tokens.statusError,
            ),
          ),
        Text(
          '字节偏移：${widget.draft.tryByteOffset(widget.index) ?? '待完善'}',
          style: traeworkMono(size: TraeWorkFontSizes.bodyMd),
        ),
        const SizedBox(height: 12),
        _formRow(
          '字段名称',
          DsInput(
            key: const ValueKey('protocol-field-name'),
            controller: _nameController,
            expand: true,
            onChanged: (v) => _update('name', v),
          ),
        ),
        _formRow(
          '数据类型',
          DsSelect<String>(
            key: const ValueKey('protocol-field-type'),
            value: _field['type'] as String? ?? 'uint',
            items: const [
              DropdownMenuItem(value: 'uint', child: Text('uint')),
              DropdownMenuItem(value: 'sint', child: Text('sint')),
              DropdownMenuItem(value: 'float', child: Text('float')),
              DropdownMenuItem(value: 'bytes', child: Text('bytes')),
            ],
            onChanged: (v) => v != null ? _update('type', v) : null,
            expand: true,
          ),
        ),
        _formRow(
          '字段角色',
          DsSelect<String>(
            key: const ValueKey('protocol-field-role'),
            value: _field['role'] as String? ?? 'data',
            items: const [
              DropdownMenuItem(value: 'data', child: Text('data')),
              DropdownMenuItem(value: 'header', child: Text('header')),
              DropdownMenuItem(value: 'frameId', child: Text('frameId')),
              DropdownMenuItem(value: 'length', child: Text('length')),
              DropdownMenuItem(value: 'checksum', child: Text('checksum')),
              DropdownMenuItem(value: 'tail', child: Text('tail')),
              DropdownMenuItem(value: 'skip', child: Text('skip')),
            ],
            onChanged: (v) => v != null ? _update('role', v) : null,
            expand: true,
          ),
        ),
        _formRow(
          '长度（字节）',
          DsInput(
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
              '自动长度：${widget.draft.lengthFormula(coverage!)}',
              style: traeworkText(
                size: TraeWorkFontSizes.bodyMd,
                color: context.tokens.accentPrimary,
              ),
            ),
          ),
        if (widget.draft.usesLengthCoverage && _field['role'] == 'length')
          _LengthCoverageEditor(
            draft: widget.draft,
            source: _field['name'] as String,
          ),
        _formRow(
          '样例值',
          DsInput(
            controller: _sampleController,
            expand: true,
            onChanged: (v) => _update('sampleValue', v),
          ),
        ),
        if (_field['role'] == 'header' || _field['role'] == 'tail')
          _formRow(
            '固定字节（HEX）',
            DsInput(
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
        const SizedBox(height: TraeWorkSpacers.s8),
        Text(
          '字节序',
          style: traeworkText(
            size: TraeWorkFontSizes.bodySm,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        Row(
          children: [
            _radio('little', '小端', _field['littleEndian'] == true),
            _radio('big', '大端', _field['littleEndian'] != true),
          ],
        ),
        const SizedBox(height: TraeWorkSpacers.s12),
        if (!widget.draft.usesLengthCoverage)
          Row(
            children: [
              const Expanded(child: Text('从帧末尾定位')),
              DsSwitch(
                value: _field['fromEnd'] == true,
                onChanged: (value) => _update('fromEnd', value),
              ),
            ],
          ),
        for (final item in [('scale', '缩放'), ('bias', '偏移量')])
          _formRow(
            item.$2,
            DsInput(
              initialValue: '${_field[item.$1]}',
              expand: true,
              onChanged: (value) => _update(item.$1, value),
            ),
          ),
        Text(
          '描述',
          style: traeworkText(
            size: TraeWorkFontSizes.bodySm,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: TraeWorkSpacers.s4),
        DsInput(
          controller: _descController,
          expand: true,
          maxLines: 3,
          onChanged: (value) => _update('description', value),
        ),
        const SizedBox(height: 24),
        const DsDivider(),
        const SizedBox(height: 20),
        _ProtocolSettings(draft: widget.draft),
      ],
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: TraeWorkSpacers.s8),
      child: Text(
        title,
        style: traeworkText(
          size: TraeWorkFontSizes.bodySm,
          weight: FontWeight.w600,
          color: context.tokens.textPrimary,
        ),
      ),
    );
  }

  Widget _formRow(String label, Widget input) {
    return Padding(
      padding: const EdgeInsets.only(bottom: TraeWorkSpacers.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: TraeWorkSpacers.s4),
            child: Text(
              label,
              style: traeworkText(
                size: TraeWorkFontSizes.bodySm,
                color: context.tokens.textMuted,
              ),
            ),
          ),
          input,
        ],
      ),
    );
  }

  Widget _radio(String value, String label, bool selected) {
    return DsRadioChoice(
      label: label,
      selected: selected,
      onTap: () => _update('littleEndian', value == 'little'),
    );
  }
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
            Text(label, style: traeworkText(size: TraeWorkFontSizes.bodyMd)),
            const SizedBox(height: 6),
            DsSelect<String?>(
              key: ValueKey('coverage-$key'),
              value: key == 'derived'
                  ? value ?? ''
                  : (value?.isEmpty == true ? null : value),
              expand: true,
              items: [
                for (final option in options)
                  DropdownMenuItem(
                    value: option.name,
                    child: Text(
                      option.name.isEmpty ? '无需自动计算（全部定长）' : option.label,
                    ),
                  ),
              ],
              onChanged: (v) {
                if (v != null) update(v);
              },
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('长度覆盖范围', style: traeworkText(size: TraeWorkFontSizes.bodyBase)),
        const SizedBox(height: 12),
        for (final issue in state.issues)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              issue.message,
              style: traeworkText(
                size: TraeWorkFontSizes.bodySm,
                color: context.tokens.statusError,
              ),
            ),
          ),
        select(
          'start',
          '覆盖起始字段',
          rule?.startField,
          (v) => draft.setLengthCoverage(source, startField: v),
        ),
        select(
          'end',
          '覆盖结束字段',
          rule?.endField,
          (v) => draft.setLengthCoverage(source, endField: v),
        ),
        select(
          'derived',
          '自动长度字段（bytes，可选）',
          rule?.derivedField,
          (v) => draft.setLengthCoverage(source, derivedField: v),
        ),
        Text(
          '全部定长时无需自动计算；选择一个变长数据段后，其类型设为 bytes，长度由 Length 减去范围内其余字段长度得到。样例值填写 HEX 字节。',
          style: traeworkText(size: TraeWorkFontSizes.bodySm),
        ),
        if (rule != null) ...[
          Text(
            state.formula,
            style: traeworkText(size: TraeWorkFontSizes.bodyMd),
          ),
          DsButton(
            label: '移除覆盖规则',
            size: DsButtonSize.sm,
            variant: DsButtonVariant.secondary,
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
          Text(label, style: traeworkText(size: TraeWorkFontSizes.bodyMd)),
          const SizedBox(height: 6),
          input,
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('协议设置', style: traeworkText(size: TraeWorkFontSizes.bodyBase)),
        const SizedBox(height: 16),
        form(
          '帧类型',
          DsSelect<String>(
            key: const ValueKey('protocol-frame-mode'),
            value: mode,
            expand: true,
            items: const [
              DropdownMenuItem(value: 'fixed', child: Text('固定长度')),
              DropdownMenuItem(value: 'length', child: Text('长度字段')),
              DropdownMenuItem(value: 'tail', child: Text('帧尾定界')),
              DropdownMenuItem(value: 'coverage', child: Text('按长度覆盖范围确定帧长')),
            ],
            onChanged: (value) {
              if (value != null) {
                draft.setFrameMode(ProtocolFrameMode.values.byName(value));
              }
            },
          ),
        ),
        if (mode == 'fixed')
          form(
            '长度（字节）',
            DsInput(
              initialValue: '${values['fixedLength'] ?? ''}',
              expand: true,
              onChanged: (v) => draft.set('fixedLength', v),
            ),
          )
        else if (variable) ...[
          form(
            '长度字段',
            DsSelect<String>(
              value: values['lengthField'] as String,
              expand: true,
              items: [
                for (var i = 0; i < draft.fieldCount; i++)
                  if (draft.field(i)['role'] == 'length')
                    DropdownMenuItem(
                      value: draft.field(i)['name'] as String,
                      child: Text(draft.field(i)['name'] as String),
                    ),
              ],
              onChanged: (v) => draft.set('lengthField', v),
            ),
          ),
          for (final item in [
            ('lengthMultiplier', '长度乘数'),
            ('lengthAdjustment', '长度调整'),
          ])
            form(
              item.$2,
              DsInput(
                initialValue: '${values[item.$1]}',
                expand: true,
                onChanged: (v) => draft.set(item.$1, v),
              ),
            ),
        ],
        if (draft.usesLengthCoverage) ...[
          Text(
            '选中 length 字段配置各自的覆盖范围；其他字段保持固定长度。',
            style: traeworkText(size: TraeWorkFontSizes.bodyMd),
          ),
          for (final rule in draft.lengthCoverages)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${rule.lengthField}：${rule.startField} → ${rule.endField}',
                      style: traeworkText(size: TraeWorkFontSizes.bodySm),
                    ),
                  ),
                  DsButton.icon(
                    icon: Icons.close,
                    tooltip: '移除 ${rule.lengthField} 覆盖规则',
                    size: DsButtonSize.sm,
                    onPressed: () =>
                        draft.removeLengthCoverage(rule.lengthField),
                  ),
                ],
              ),
            ),
        ],
        form(
          '最大帧长（字节）',
          DsInput(
            key: const ValueKey('protocol-max-frame-length'),
            initialValue: '${values['maxFrameLength']}',
            expand: true,
            keyboardType: TextInputType.number,
            onChanged: (v) => draft.set('maxFrameLength', v),
          ),
        ),
        form(
          '校验规则',
          DsSelect<String?>(
            value: values['checksum'] as String?,
            expand: true,
            items: const [
              DropdownMenuItem<String?>(value: null, child: Text('无')),
              DropdownMenuItem(value: 'sum8', child: Text('SUM8')),
              DropdownMenuItem(value: 'xor8', child: Text('XOR8')),
              DropdownMenuItem(
                value: 'crc16Modbus',
                child: Text('CRC16 Modbus'),
              ),
            ],
            onChanged: (v) => draft.set('checksum', v),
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
