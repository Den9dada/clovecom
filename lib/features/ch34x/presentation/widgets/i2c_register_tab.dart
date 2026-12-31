// Register 子页 — 加载 Excel 寄存器映射，读写芯片寄存器

import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../application/i2c_tool_viewmodel.dart';
import '../../domain/i2c_register_map.dart';
import 'i2c_bit_field_row.dart';
import 'i2c_chip_config_card.dart';
import 'i2c_log_panel.dart';
import 'i2c_operation_bar.dart';
import 'i2c_register_card.dart';
import 'i2c_register_list.dart';

class I2cRegisterTab extends StatefulWidget {
  const I2cRegisterTab({super.key});

  @override
  State<I2cRegisterTab> createState() => _I2cRegisterTabState();
}

class _I2cRegisterTabState extends State<I2cRegisterTab> {
  double _logHeight = 200;
  static const double _logMinHeight = 80;
  static const double _logMaxHeight = 600;
  static const double _dividerThickness = 6;

  Future<void> _loadExcel() async {
    final file = await FileDialogs.openFile(
      filter: FileDialogFilter(context.l10n.ch34xExcelFilter, const ['xlsx']),
    );
    if (file != null && mounted) {
      await context.read<I2cToolViewModel>().loadExcelFile(file.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final vm = context.watch<I2cToolViewModel>();
    final tokens = context.fluentTokens;

    if (!vm.hasMapLoaded) {
      return FluentEmptyState(
        icon: FluentAppIcons.table,
        title: l10n.ch34xLoadRegMapTitle,
        description: vm.statusMessage ?? l10n.ch34xLoadRegMapDesc,
        action: FluentButton(
          label: l10n.ch34xLoadExcel,
          icon: FluentAppIcons.folderOpen,
          variant: FluentButtonVariant.accent,
          onPressed: _loadExcel,
        ),
      );
    }

    final registers = vm.registerMap!.registers;
    final chipConfig = vm.registerMap!.chipConfig;
    final selIdx = vm.selectedRegisterIndex;

    return ToolSplitView(
      controlsWidth: 280,
      controls: I2cRegisterList(
        registers: registers,
        selectedIndex: selIdx,
        onSelect: vm.selectRegister,
        onDoubleTap: vm.selectAndRead,
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            I2cChipConfigCard(
              config: chipConfig,
              registerCount: registers.length,
              speedLabel:
                  I2cToolViewModel.i2cSpeedOptions[vm.i2cSpeed]['label']
                      as String,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: FluentButton(
                label: l10n.ch34xLoadExcelTable,
                icon: FluentAppIcons.folderOpen,
                size: FluentButtonSize.sm,
                expand: true,
                onPressed: _loadExcel,
              ),
            ),
          ],
        ),
      ),
      result: LayoutBuilder(
        builder: (context, constraints) {
          final maxLogHeight = (constraints.maxHeight / 2).clamp(
            0.0,
            _logMaxHeight,
          );
          final minLogHeight = _logMinHeight.clamp(0.0, maxLogHeight);
          final logHeight = _logHeight.clamp(minLogHeight, maxLogHeight);
          return Column(
            children: [
              I2cOperationBar(
                isBusy: vm.isBusy,
                hasMap: true,
                onReadAll: vm.readAllRegisters,
                onWriteAll: vm.writeAllRegisters,
                onExport: null,
              ),
              Expanded(
                child:
                    selIdx != null && selIdx >= 0 && selIdx < registers.length
                    ? SingleChildScrollView(
                        primary: false,
                        child: _buildDetail(vm, registers[selIdx]),
                      )
                    : Center(
                        child: Text(
                          l10n.ch34xSelectRegDetailHint,
                          style: fluentText(
                            size: FluentFontSizes.bodySm,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
              ),
              _divider(context, logHeight, minLogHeight, maxLogHeight),
              SizedBox(
                height: logHeight,
                child: I2cLogPanel(logs: vm.operationLog, onClear: vm.clearLog),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDetail(I2cToolViewModel vm, I2cRegister reg) {
    final regIdx = vm.registerMap!.registers.indexOf(reg);
    return Column(
      children: [
        I2cRegisterCard(
          register: reg,
          regIndex: regIdx,
          onHexChanged: (v) => vm.setRegisterHexValue(regIdx, v),
          onRead: () => vm.readRegister(regIdx),
          onWrite: () => vm.writeRegister(regIdx),
          onResetDefault: () => vm.resetRegisterToDefault(regIdx),
        ),
        for (int i = 0; i < reg.bitFields.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: I2cBitFieldRow(
              bitField: reg.bitFields[i],
              currentFullValue: reg.editingValue ?? reg.currentValue ?? 0,
              readValue: reg.currentValue,
              onChanged: reg.bitFields[i].isReadOnly
                  ? null
                  : (v) => vm.updateBitFieldValue(regIdx, i, v),
            ),
          ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _divider(
    BuildContext context,
    double logHeight,
    double minLogHeight,
    double maxLogHeight,
  ) {
    final tokens = context.fluentTokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (d) {
        setState(() {
          _logHeight = (logHeight - d.delta.dy).clamp(
            minLogHeight,
            maxLogHeight,
          );
        });
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeRow,
        child: Container(
          height: _dividerThickness,
          color: tokens.bgHover,
          child: Center(
            child: Container(
              width: 40,
              height: 3,
              decoration: BoxDecoration(
                color: tokens.borderDefault,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
