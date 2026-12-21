// 位域行组件
//
// 单行位域显示和编辑：位范围、字段名、权限、物理值解读、编辑输入框

import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../domain/i2c_register_map.dart';

class I2cBitFieldRow extends StatefulWidget {
  final I2cRegisterBitField bitField;
  final int currentFullValue; // 完整的寄存器值（用于解码位域）
  final int? readValue; // 芯片读取值（null=未读）
  final void Function(int value)? onChanged; // 位域值修改回调

  const I2cBitFieldRow({
    super.key,
    required this.bitField,
    required this.currentFullValue,
    this.readValue,
    this.onChanged,
  });

  @override
  State<I2cBitFieldRow> createState() => _I2cBitFieldRowState();
}

class _I2cBitFieldRowState extends State<I2cBitFieldRow> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  int _lastValue = 0;

  @override
  void initState() {
    super.initState();
    _lastValue = widget.bitField.extract(widget.currentFullValue);
    _controller = TextEditingController(text: _formatValue(_lastValue));
    _focusNode = FocusNode()..addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus) _onEditingComplete();
  }

  @override
  void didUpdateWidget(I2cBitFieldRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newVal = widget.bitField.extract(widget.currentFullValue);
    if (newVal != _lastValue) {
      _lastValue = newVal;
      _controller.text = _formatValue(newVal);
    }
  }

  String _formatValue(int v) => widget.bitField.toPhysical(v) != null
      ? widget.bitField.toPhysical(v)!.toStringAsFixed(1)
      : v.toString();

  void _onEditingComplete() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    final parsed = double.tryParse(text);
    if (parsed == null) return;

    int rawValue;
    if (widget.bitField.gain != null || widget.bitField.offsetValue != null) {
      // 物理值 → 位域值
      final raw = widget.bitField.fromPhysical(parsed);
      if (raw == null) return;
      rawValue = raw;
    } else {
      rawValue = parsed.toInt();
    }

    rawValue = rawValue.clamp(0, (1 << widget.bitField.width) - 1);
    _lastValue = rawValue;
    _controller.text = _formatValue(rawValue);
    widget.onChanged?.call(rawValue);
  }

  String? get _unit {
    final desc = widget.bitField.description.toLowerCase();
    if (desc.contains('ma')) return 'mA';
    if (desc.contains('v')) return 'V';
    if (desc.contains('mv')) return 'mV';
    if (desc.contains('℃')) return '℃';
    if (desc.contains('khz')) return 'kHz';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final bf = widget.bitField;
    final tokens = context.fluentTokens;
    final isReadOnly = bf.isReadOnly;
    final bitStr = bf.msb == bf.lsb ? '${bf.msb}' : '${bf.msb}:${bf.lsb}';
    final unit = _unit;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 位范围
          Container(
            width: 42,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 2),
            decoration: BoxDecoration(
              color: tokens.bgHover,
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              bitStr,
              style: fluentMono(
                size: FluentFontSizes.bodyMd,
                weight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // 字段名 + 权限
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      bf.fieldName,
                      style: fluentText(
                        size: FluentFontSizes.bodyMd,
                        weight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    _accessChip(bf.access),
                  ],
                ),
                if (bf.description.isNotEmpty)
                  Text(
                    _firstLine(bf.description),
                    style: fluentText(
                      size: FluentFontSizes.bodySm,
                      color: tokens.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // 编辑输入框
          if (isReadOnly)
            Container(
              width: 80,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: tokens.bgHover,
                borderRadius: FluentRadius.controlBorder,
              ),
              child: Text(
                _formatValue(bf.extract(widget.currentFullValue)),
                style: fluentMono(
                  size: FluentFontSizes.bodyMd,
                  color: tokens.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            )
          else
            SizedBox(
              width: 110,
              child: FluentTextBox(
                controller: _controller,
                focusNode: _focusNode,
                height: 30,
                mono: true,
                textAlign: TextAlign.center,
                fontSize: FluentFontSizes.bodyMd,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                suffix: unit != null
                    ? Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text(
                          unit,
                          style: fluentText(
                            size: FluentFontSizes.bodyXs,
                            color: tokens.textSecondary,
                          ),
                        ),
                      )
                    : null,
                onSubmitted: (_) => _onEditingComplete(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _accessChip(String access) {
    final isRO = access == 'R';
    return FluentTag(
      label: access,
      variant: isRO ? FluentTagVariant.warning : FluentTagVariant.info,
    );
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  String _firstLine(String s) {
    final idx = s.indexOf('\n');
    return idx > 0 ? s.substring(0, idx) : s;
  }
}
