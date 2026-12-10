// Register 子页 — 加载 Excel 寄存器映射，读写芯片寄存器

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:clovecom/shared/platform/file_dialogs.dart';

import '../../../../shared/design_system/desktop_theme.dart';
import '../../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../../shared/design_system/widgets/ds_widgets.dart';
import '../../application/i2c_tool_viewmodel.dart';
import '../../domain/i2c_register_map.dart';
import '../../../../shared/design_system/widgets/tool_split_view.dart';
import 'i2c_chip_config_card.dart';
import 'i2c_register_list.dart';
import 'i2c_register_card.dart';
import 'i2c_bit_field_row.dart';
import 'i2c_operation_bar.dart';
import 'i2c_log_panel.dart';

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
      filter: const FileDialogFilter('Excel 工作簿', ['xlsx']),
    );
    if (file != null && mounted) {
      await context.read<I2cToolViewModel>().loadExcelFile(file.path);
    }
  }

  Future<void> _exportExcel() async {
    final map = context.read<I2cToolViewModel>().registerMap;
    if (map == null) return;
    final defaultName =
        '${map.chipConfig.moduleName}_${DateTime.now().year}${DateTime.now().month.toString().padLeft(2, '0')}${DateTime.now().day.toString().padLeft(2, '0')}.xlsx';
    final result = await FileDialogs.savePath(
      filter: const FileDialogFilter('Excel 工作簿', ['xlsx']),
      suggestedName: defaultName,
    );
    if (result != null && mounted) {
      await context.read<I2cToolViewModel>().exportExcel(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<I2cToolViewModel>();
    final cs = Theme.of(context).colorScheme;

    if (!vm.hasMapLoaded) {
      final tokens = context.tokens;
      return DsEmptyState(
        icon: Icons.table_chart_outlined,
        title: '加载芯片寄存器映射',
        subtitle: vm.statusMessage ?? '拖入 .xlsx 文件或点击下方按钮加载',
        action: FilledButton.icon(
          onPressed: _loadExcel,
          style: desktopActionStyle(DesktopActionKind.primary, tokens: tokens),
          icon: const Icon(Icons.file_open_outlined, size: 15),
          label: const Text('加载Excel'),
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
              child: OutlinedButton.icon(
                onPressed: _loadExcel,
                icon: const Icon(Icons.file_open, size: 16),
                label: const Text(
                  '加载Excel配置表',
                  style: TextStyle(fontSize: TraeWorkFontSizes.bodyMd),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 28),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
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
                        child: _buildDetail(vm, registers[selIdx]),
                      )
                    : Center(
                        child: Text(
                          '选中寄存器后查看详情',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant),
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
    final cs = Theme.of(context).colorScheme;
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
          color: cs.surfaceContainerHighest,
          child: Center(
            child: Container(
              width: 40,
              height: 3,
              decoration: BoxDecoration(
                color: cs.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
