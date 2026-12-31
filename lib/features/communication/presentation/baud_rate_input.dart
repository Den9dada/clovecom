import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';

/// 支持直接输入及常用值选择；有效输入立即同步至串口配置。
class BaudRateInput extends StatefulWidget {
  const BaudRateInput({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int value;
  final ValueChanged<int>? onChanged;

  @override
  State<BaudRateInput> createState() => _BaudRateInputState();
}

class _BaudRateInputState extends State<BaudRateInput> {
  final _anchorKey = GlobalKey();
  late final _controller = TextEditingController(text: '${widget.value}');
  final _focusNode = FocusNode();
  static const _presets = [
    1200,
    2400,
    4800,
    9600,
    19200,
    38400,
    57600,
    115200,
    230400,
    460800,
    921600,
  ];

  int? get _parsed {
    final value = int.tryParse(_controller.text);
    // Win32 DCB 的波特率字段为无符号 32 位整数。
    return value != null && value > 0 && value <= 0xFFFFFFFF ? value : null;
  }

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_restoreInvalidInput);
  }

  void _restoreInvalidInput() {
    if (!_focusNode.hasFocus && _parsed == null) {
      setState(() => _controller.text = '${widget.value}');
    }
  }

  @override
  void didUpdateWidget(covariant BaudRateInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && _parsed != widget.value) {
      _controller.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChanged != null;
    final tokens = context.fluentTokens;
    return LayoutBuilder(
      builder: (context, constraints) {
        final menuWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : 180.0;
        return FluentTextBox(
          key: _anchorKey,
          controller: _controller,
          focusNode: _focusNode,
          enabled: enabled,
          expand: true,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(10),
          ],
          errorText: _parsed == null ? context.l10n.commBaudRateInvalid : null,
          padding: const EdgeInsets.only(left: 10, right: 2),
          suffix: FluentMenuButton<int>(
            anchorKey: _anchorKey,
            enabled: enabled,
            tooltip: context.l10n.commBaudRatePresetsTooltip,
            minWidth: menuWidth,
            maxWidth: menuWidth,
            maxHeight: 280,
            entries: [
              for (final rate in _presets)
                FluentMenuItem<int>(
                  value: rate,
                  label: '$rate',
                  selected: rate == widget.value,
                ),
            ],
            onSelected: (rate) {
              setState(() => _controller.text = '$rate');
              widget.onChanged?.call(rate);
            },
            child: SizedBox(
              width: 24,
              height: 24,
              child: Center(
                child: Icon(
                  FluentAppIcons.chevronDown,
                  size: 13,
                  color: enabled ? tokens.textSecondary : tokens.textDisabled,
                ),
              ),
            ),
          ),
          onChanged: (_) {
            setState(() {});
            final value = _parsed;
            if (value != null) widget.onChanged?.call(value);
          },
          onSubmitted: (_) => _focusNode.unfocus(),
        );
      },
    );
  }
}
