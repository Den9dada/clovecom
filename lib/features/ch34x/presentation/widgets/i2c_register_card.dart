// 寄存器详情卡片
//
// 显示单个寄存器的位域详情 + HEX 编辑联动。

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../domain/i2c_register_map.dart';

class I2cRegisterCard extends StatefulWidget {
  final I2cRegister register;
  final int regIndex;
  final void Function(int value)? onHexChanged;
  final VoidCallback? onRead;
  final VoidCallback? onWrite;
  final VoidCallback? onResetDefault;

  const I2cRegisterCard({
    super.key,
    required this.register,
    required this.regIndex,
    this.onHexChanged,
    this.onRead,
    this.onWrite,
    this.onResetDefault,
  });

  @override
  State<I2cRegisterCard> createState() => _I2cRegisterCardState();
}

class _I2cRegisterCardState extends State<I2cRegisterCard> {
  TextEditingController? _hexController;
  int? _lastDisplayedValue;
  bool _isValidHex = true;

  @override
  void initState() {
    super.initState();
    _updateController();
  }

  @override
  void didUpdateWidget(I2cRegisterCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reg = widget.register;
    final current = reg.editingValue ?? reg.currentValue;
    if (current != _lastDisplayedValue) {
      _updateController();
    }
  }

  void _updateController() {
    final reg = widget.register;
    final current = reg.editingValue ?? reg.currentValue;
    _lastDisplayedValue = current;
    _hexController?.dispose();
    _hexController = TextEditingController(
      text: current != null
          ? current.toRadixString(16).toUpperCase().padLeft(2, '0')
          : '',
    );
    _isValidHex = true;
  }

  void _onHexSubmitted(String text) {
    String hex = text.trim().toUpperCase();
    if (hex.isEmpty) return;
    if (hex.startsWith('0X')) hex = hex.substring(2);

    final v = int.tryParse(hex, radix: 16);
    if (v != null && v >= 0 && v <= 255) {
      _lastDisplayedValue = v;
      _isValidHex = true;
      _hexController!.text = v.toRadixString(16).toUpperCase().padLeft(2, '0');
      widget.onHexChanged?.call(v);
    } else {
      _isValidHex = false;
      setState(() {});
    }
  }

  void _onHexChanged(String text) {
    final hex = text.trim().toUpperCase();
    if (hex.isEmpty) {
      _isValidHex = true;
      return;
    }
    // 实时校验：只允许 0-9 A-F
    _isValidHex = RegExp(r'^[0-9A-F]{0,2}$').hasMatch(hex);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final reg = widget.register;
    final readVal = reg.currentValue; // 芯片读取值
    final editingVal = reg.editingValue;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: FluentCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 寄存器头部：名称 + 偏移
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: reg.name,
                    style: fluentText(
                      size: FluentFontSizes.headingXs,
                      weight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                  TextSpan(
                    text: '  [${reg.offsetHex}]',
                    style: fluentMono(
                      size: FluentFontSizes.bodyMd,
                      color: tokens.accentPrimary,
                      weight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            // 编辑状态提示
            if (editingVal != null && editingVal != readVal)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  context.l10n.ch34xRegModifiedUnsaved,
                  style: fluentText(
                    size: FluentFontSizes.bodyXs,
                    color: tokens.statusWarning,
                  ),
                ),
              ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: FluentDivider(),
            ),
            // 操作按钮行
            Row(
              children: [
                Text(
                  '0x${(readVal ?? 0).toRadixString(16).toUpperCase().padLeft(2, '0')}',
                  style: fluentMono(
                    size: FluentFontSizes.bodyLg,
                    weight: FontWeight.w700,
                    color: readVal != null
                        ? tokens.statusSuccess
                        : tokens.textSecondary,
                  ),
                ),
                const SizedBox(width: 8),
                if (readVal != null)
                  Text(
                    '($readVal)',
                    style: fluentText(
                      size: FluentFontSizes.bodySm,
                      color: tokens.textSecondary,
                    ),
                  ),
                const Spacer(),
                FluentButton(
                  label: context.l10n.ch34xDefaultValue,
                  icon: FluentAppIcons.restore,
                  variant: FluentButtonVariant.subtle,
                  onPressed: widget.onResetDefault,
                ),
                const SizedBox(width: 4),
                FluentButton(
                  label: context.l10n.ch34xRead,
                  icon: FluentAppIcons.download,
                  onPressed: widget.onRead,
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 64,
                  child: FluentTextBox(
                    controller: _hexController!,
                    height: 30,
                    mono: true,
                    textAlign: TextAlign.center,
                    placeholder: 'HEX',
                    fontSize: FluentFontSizes.bodyCompact,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    errorText: _isValidHex ? null : '',
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(2),
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F]')),
                    ],
                    onChanged: _onHexChanged,
                    onSubmitted: _onHexSubmitted,
                  ),
                ),
                const SizedBox(width: 6),
                FluentButton(
                  label: context.l10n.ch34xWrite,
                  icon: FluentAppIcons.upload,
                  variant: FluentButtonVariant.accent,
                  onPressed: widget.onWrite,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _hexController?.dispose();
    super.dispose();
  }
}
