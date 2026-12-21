// 寄存器列表 — StatefulWidget 确保 itemBuilder 引用稳定（避免闭包重建）

import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../domain/i2c_register_map.dart';

class I2cRegisterList extends StatefulWidget {
  final List<I2cRegister> registers;
  final int? selectedIndex;
  final void Function(int index) onSelect;
  final void Function(int index) onDoubleTap;
  final bool showCheckbox;
  final Set<int>? checkedIndices;
  final void Function(int index)? onToggleCheck;
  final Widget? header;

  const I2cRegisterList({
    super.key,
    required this.registers,
    this.selectedIndex,
    required this.onSelect,
    required this.onDoubleTap,
    this.showCheckbox = false,
    this.checkedIndices,
    this.onToggleCheck,
    this.header,
  });

  @override
  State<I2cRegisterList> createState() => _I2cRegisterListState();
}

class _I2cRegisterListState extends State<I2cRegisterList> {
  // 稳定的实例方法引用，避免每帧重建闭包导致 ListView 全部重建
  Widget _itemBuilder(BuildContext context, int index) {
    final reg = widget.registers[index];
    final tokens = context.fluentTokens;

    Color? statusColor;
    if (reg.isModified) {
      statusColor = tokens.statusInfo;
    } else if (reg.hasBeenRead) {
      statusColor = tokens.statusSuccess;
    }

    final isSelected = index == widget.selectedIndex;
    final isChecked = widget.checkedIndices?.contains(index) ?? false;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onDoubleTap: () => widget.onDoubleTap(index),
      child: FluentListItem(
        selected: isSelected || isChecked,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        onTap: () => widget.onSelect(index),
        child: Row(
          children: [
            if (widget.showCheckbox)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: FluentCheckbox(
                  value: isChecked,
                  onChanged: (_) => widget.onToggleCheck?.call(index),
                ),
              )
            else
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(right: 10),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: statusColor ?? tokens.borderDefault,
                ),
              ),
            SizedBox(
              width: 48,
              child: Text(
                reg.offsetHex,
                style: fluentMono(
                  size: FluentFontSizes.bodyMd,
                  weight: FontWeight.w600,
                  color: isSelected
                      ? tokens.accentPrimary
                      : tokens.textSecondary,
                ),
              ),
            ),
            Expanded(
              child: Text(
                reg.name,
                style: fluentText(
                  size: FluentFontSizes.bodyMd,
                  weight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: isSelected ? tokens.accentPrimary : tokens.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            FluentTag(label: _permLabel(reg), variant: _permVariant(reg)),
          ],
        ),
      ),
    );
  }

  FluentTagVariant _permVariant(I2cRegister reg) {
    if (reg.bitFields.isEmpty) return FluentTagVariant.neutral;
    if (reg.bitFields.every((bf) => bf.isReadOnly)) {
      return FluentTagVariant.warning;
    }
    if (reg.bitFields.every((bf) => bf.isReadWrite)) {
      return FluentTagVariant.info;
    }
    return FluentTagVariant.brand;
  }

  String _permLabel(I2cRegister reg) {
    if (reg.bitFields.isEmpty) return '--';
    final ro = reg.bitFields.any((bf) => bf.isReadOnly);
    final rw = reg.bitFields.any((bf) => bf.isReadWrite);
    if (ro && !rw) return 'R';
    if (rw && !ro) return 'RW';
    return 'R/RW';
  }

  @override
  Widget build(BuildContext context) {
    final header = widget.header;
    final headerCount = header == null ? 0 : 1;
    return ListView.builder(
      primary: false,
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: widget.registers.length + headerCount,
      itemBuilder: (context, index) => header != null && index == 0
          ? header
          : _itemBuilder(context, index - headerCount),
    );
  }
}
