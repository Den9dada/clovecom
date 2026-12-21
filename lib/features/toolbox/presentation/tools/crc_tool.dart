import 'package:clovecom_core/shared/checksum/crc_params.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/workbench/status_bar_service.dart';
import '../../application/crc_viewmodel.dart';
import '../toolbox_tool_registry.dart';
import '../widgets/file_drop_zone.dart';
import '../widgets/hex_ascii_viewer.dart';
import '../widgets/toolbox_tool_shell.dart';

class CrcTool extends StatelessWidget {
  const CrcTool({super.key});

  @override
  Widget build(BuildContext context) {
    return ToolboxToolShell<CrcViewModel>(
      toolId: ToolboxToolRegistry.crcId,
      toolTitle: 'CRC计算',
      createViewModel: CrcViewModel.new,
      errorOf: (vm) => vm.calculationError,
      buildStatus: (_, vm) {
        final selected = vm.selectedFiles;
        final text = selected.isEmpty
            ? (vm.files.isEmpty ? '就绪 — 拖入或打开文件' : '未选中文件')
            : selected.map((f) => f.path).join(' | ');
        return StatusBarInfo(
          text: text,
          icon: selected.isNotEmpty ? FluentAppIcons.file : null,
        );
      },
      onImportPaths: (vm, paths) => vm.importFiles(paths),
      builder: (_, _, importPaths, _) =>
          _CrcToolContent(onImportFiles: importPaths),
    );
  }
}

class _CrcToolContent extends StatelessWidget {
  const _CrcToolContent({required this.onImportFiles});

  final Future<void> Function(List<String> paths) onImportFiles;

  @override
  Widget build(BuildContext context) {
    final viewModel = context.watch<CrcViewModel>();
    final tokens = context.fluentTokens;

    Widget rightPane;
    if (viewModel.showAboutPopup) {
      rightPane = _buildAboutPanel(context, viewModel);
    } else if (viewModel.inputMode == DataInputMode.file &&
        viewModel.selectedFiles.isNotEmpty) {
      rightPane = Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              '文件预览: ${viewModel.selectedFiles.length} / ${viewModel.files.length} 个文件 · ${CrcViewModel.formatFileSize(viewModel.selectedFileSize)}',
              style: fluentText(
                size: FluentFontSizes.bodySm,
                color: tokens.textSecondary,
              ),
            ),
          ),
          Expanded(
            flex: 6,
            child: FluentCard(
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: FluentRadius.overlayBorder,
                child: HexAsciiViewer(bytes: viewModel.currentBytes ?? const []),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(flex: 4, child: _buildResultCard(context, viewModel)),
        ],
      );
    } else {
      rightPane = _buildResultCard(context, viewModel);
    }

    return ToolSplitView(
      controls: _buildControls(context, viewModel),
      result: rightPane,
    );
  }

  Widget _buildControls(BuildContext context, CrcViewModel viewModel) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildInputCard(context, viewModel),
          const SizedBox(height: 10),
          _buildParamsCard(context, viewModel),
        ],
      ),
    );
  }

  Widget _buildInputCard(BuildContext context, CrcViewModel viewModel) {
    final tokens = context.fluentTokens;
    return FluentCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '数据输入',
            style: fluentText(
              size: FluentFontSizes.headingXs,
              weight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          FluentSegmentedControl<DataInputMode>(
            selected: viewModel.inputMode,
            onChanged: viewModel.setInputMode,
            items: const [
              (
                value: DataInputMode.hex,
                label: 'Hex',
                icon: FluentAppIcons.hexagon,
              ),
              (
                value: DataInputMode.ascii,
                label: 'ASCII',
                icon: FluentAppIcons.textFields,
              ),
              (
                value: DataInputMode.file,
                label: '文件',
                icon: FluentAppIcons.file,
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildInputContent(context, viewModel),
        ],
      ),
    );
  }

  Widget _buildInputContent(BuildContext context, CrcViewModel viewModel) {
    final tokens = context.fluentTokens;
    switch (viewModel.inputMode) {
      case DataInputMode.hex:
        return FluentTextBox(
          maxLines: 4,
          minLines: 4,
          mono: true,
          fontSize: FluentFontSizes.bodyCompact,
          placeholder: '例如: 31 32 33 34',
          padding: const EdgeInsets.all(10),
          onChanged: viewModel.setHexText,
        );
      case DataInputMode.ascii:
        return FluentTextBox(
          maxLines: 4,
          minLines: 4,
          placeholder: '例如: hello world',
          padding: const EdgeInsets.all(10),
          onChanged: viewModel.setAsciiText,
        );
      case DataInputMode.file:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FileDropZone(
              title: '导入文件',
              subtitle: '拖入或点击选择文件，计算 CRC（支持多选）',
              allowedExtensions: const [],
              allowMultiple: true,
              onFilesSelected: onImportFiles,
            ),
            if (viewModel.hasFiles) ...[
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: tokens.bgSidebar,
                  borderRadius: FluentRadius.overlayBorder,
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < viewModel.files.length; i++)
                      _buildFileRow(context, viewModel, i),
                  ],
                ),
              ),
            ],
          ],
        );
    }
  }

  Widget _buildParamsCard(BuildContext context, CrcViewModel viewModel) {
    final tokens = context.fluentTokens;
    final presetItems = CrcPresets.presetNames
        .map((name) => FluentComboItem<String>(value: name, label: name))
        .toList();

    return FluentCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CRC 参数',
            style: fluentText(
              size: FluentFontSizes.headingXs,
              weight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: FluentComboBox<String>(
                  key: ValueKey(viewModel.selectedPreset),
                  label: '预设模型',
                  value: viewModel.selectedPreset ?? '自定义',
                  expand: true,
                  items: presetItems,
                  onChanged: (value) {
                    viewModel.selectPreset(value == '自定义' ? null : value);
                  },
                ),
              ),
              const SizedBox(width: 6),
              _buildAboutButton(viewModel, tokens),
            ],
          ),
          if (!viewModel.isCustomMode) ...[
            const SizedBox(height: 10),
            _buildPresetParams(viewModel, tokens),
          ],
          if (viewModel.isCustomMode) ...[
            const SizedBox(height: 10),
            _buildCustomParams(viewModel),
          ],
        ],
      ),
    );
  }

  Widget _buildPresetParams(
    CrcViewModel viewModel,
    FluentDesignTokens tokens,
  ) {
    final p = viewModel.effectiveParams;
    final hexLen = (p.width + 3) ~/ 4;
    String hexVal(int v) =>
        v.toRadixString(16).toUpperCase().padLeft(hexLen, '0');
    final labelStyle = fluentText(
      size: FluentFontSizes.bodySm,
      color: tokens.textSecondary,
    );
    final valueStyle = fluentMono(
      size: FluentFontSizes.bodyCompact,
      color: tokens.textPrimary,
    );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        borderRadius: FluentRadius.overlayBorder,
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _paramRow('宽度 WIDTH', '${p.width}', labelStyle, valueStyle),
          const SizedBox(height: 4),
          _paramRow(
            '多项式 POLY（Hex）',
            '0x${hexVal(p.poly)}',
            labelStyle,
            valueStyle,
          ),
          const SizedBox(height: 4),
          _paramRow(
            '初始值 INIT（Hex）',
            '0x${hexVal(p.init)}',
            labelStyle,
            valueStyle,
          ),
          const SizedBox(height: 4),
          _paramRow(
            '结果异或值 XOROUT（Hex）',
            '0x${hexVal(p.xorout)}',
            labelStyle,
            valueStyle,
          ),
          const SizedBox(height: 4),
          _paramRow(
            '输入数据反转 REFIN',
            p.refin ? 'true' : 'false',
            labelStyle,
            valueStyle,
          ),
          const SizedBox(height: 4),
          _paramRow(
            '输出数据反转 REFOUT',
            p.refout ? 'true' : 'false',
            labelStyle,
            valueStyle,
          ),
        ],
      ),
    );
  }

  Widget _paramRow(
    String label,
    String value,
    TextStyle labelStyle,
    TextStyle valueStyle,
  ) {
    return Row(
      children: [
        Expanded(flex: 3, child: Text(label, style: labelStyle)),
        Expanded(flex: 2, child: Text(value, style: valueStyle)),
      ],
    );
  }

  Widget _buildAboutButton(
    CrcViewModel viewModel,
    FluentDesignTokens tokens,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: GestureDetector(
        onTap: () => viewModel.toggleAboutPinned(),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => viewModel.enterAboutHover(),
          onExit: (_) => viewModel.exitAboutHover(),
          child: FluentTooltip(
            message: '查看 CRC 参数模型列表',
            child: Icon(
              FluentAppIcons.info,
              size: 20,
              color: tokens.accentPrimary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAboutPanel(BuildContext context, CrcViewModel viewModel) {
    final tokens = context.fluentTokens;
    final bodyStyle = fluentText(
      size: FluentFontSizes.helpBody,
      height: 1.5,
      color: tokens.textPrimary,
    );
    final headingStyle = fluentText(
      size: FluentFontSizes.bodyCompact,
      weight: FontWeight.w600,
      height: 1.5,
      color: tokens.textPrimary,
    );
    final headerCellStyle = fluentText(
      size: FluentFontSizes.bodyMd,
      weight: FontWeight.w600,
      color: tokens.textPrimary,
    );
    final cellStyle = fluentText(
      size: FluentFontSizes.bodyMd,
      color: tokens.textPrimary,
    );

    Widget cell(String text, TextStyle style, {bool right = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Text(
        text,
        style: style,
        textAlign: right ? TextAlign.right : TextAlign.left,
      ),
    );

    return MouseRegion(
      onEnter: (_) => viewModel.enterAboutHover(),
      onExit: (_) => viewModel.exitAboutHover(),
      child: FluentCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'CRC 参数模型列表',
                    style: fluentText(
                      size: FluentFontSizes.headingXs,
                      weight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                FluentButton.icon(
                  onPressed: () => viewModel.dismissAbout(),
                  icon: FluentAppIcons.close,
                  size: FluentButtonSize.sm,
                  tooltip: '关闭',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CRC校验（循环冗余校验）小知识', style: headingStyle),
                    const SizedBox(height: 4),
                    Text(
                      'CRC即循环冗余校验码（Cyclic Redundancy Check）：是数据通信领域中最常用的一种查错校验码，其特征是信息字段和校验字段的长度可以任意选定。循环冗余检查（CRC）是一种数据传输检错功能，对数据进行多项式计算，并将得到的结果附在帧的后面，接收设备也执行类似的算法，以保证数据传输的正确性和完整性。',
                      style: bodyStyle,
                    ),
                    const SizedBox(height: 10),
                    Text('CRC算法参数模型解释：', style: headingStyle),
                    const SizedBox(height: 4),
                    Text('NAME：参数模型名称。', style: bodyStyle),
                    Text('WIDTH：宽度，即CRC比特数。', style: bodyStyle),
                    Text(
                      'POLY：生成项的简写，以16进制表示。例如：CRC-32即是0x04C11DB7，忽略了最高位的"1"，即完整的生成项是0x104C11DB7。',
                      style: bodyStyle,
                    ),
                    Text(
                      'INIT：这是算法开始时寄存器（crc）的初始化预置值，十六进制表示。',
                      style: bodyStyle,
                    ),
                    Text(
                      'REFIN：待测数据的每个字节是否按位反转，True或False。',
                      style: bodyStyle,
                    ),
                    Text(
                      'REFOUT：在计算后之后，异或输出之前，整个数据是否按位反转，True或False。',
                      style: bodyStyle,
                    ),
                    Text('XOROUT：计算结果与此参数异或后得到最终的CRC值。', style: bodyStyle),
                    const SizedBox(height: 14),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Table(
                        defaultColumnWidth: const IntrinsicColumnWidth(),
                        border: TableBorder(
                          horizontalInside: BorderSide(
                            color: tokens.borderSubtle,
                          ),
                          top: BorderSide(color: tokens.borderSubtle),
                          bottom: BorderSide(color: tokens.borderSubtle),
                        ),
                        children: [
                          TableRow(
                            decoration: BoxDecoration(color: tokens.bgSidebar),
                            children: [
                              cell('名称', headerCellStyle),
                              cell('宽度', headerCellStyle, right: true),
                              cell('多项式(Poly)', headerCellStyle),
                              cell('初始值(Init)', headerCellStyle),
                              cell('异或值(XorOut)', headerCellStyle),
                              cell('输入反转', headerCellStyle),
                              cell('输出反转', headerCellStyle),
                            ],
                          ),
                          for (final preset in CrcPresets.all)
                            () {
                              final p = preset.params;
                              final isSelected =
                                  viewModel.selectedPreset == preset.name;
                              final hexLen = (p.width + 3) ~/ 4;
                              String hexVal(int v) => v
                                  .toRadixString(16)
                                  .toUpperCase()
                                  .padLeft(hexLen, '0');
                              return TableRow(
                                decoration: isSelected
                                    ? BoxDecoration(color: tokens.accentSubtle)
                                    : null,
                                children: [
                                  cell(preset.name, cellStyle),
                                  cell('${p.width}', cellStyle, right: true),
                                  cell('0x${hexVal(p.poly)}', cellStyle),
                                  cell('0x${hexVal(p.init)}', cellStyle),
                                  cell('0x${hexVal(p.xorout)}', cellStyle),
                                  cell(p.refin ? '✓' : '✗', cellStyle),
                                  cell(p.refout ? '✓' : '✗', cellStyle),
                                ],
                              );
                            }(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomParams(CrcViewModel viewModel) {
    final widthItems = List.generate(32, (i) => i + 1)
        .map((w) => FluentComboItem<int>(value: w, label: '$w'))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SizedBox(
              width: 90,
              child: FluentComboBox<int>(
                key: ValueKey(viewModel.customParams.width),
                label: 'WIDTH',
                value: viewModel.customParams.width,
                expand: true,
                items: widthItems,
                onChanged: viewModel.setCustomWidth,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FluentTextBox(
                label: 'POLY',
                placeholder: '例如: 8005',
                mono: true,
                fontSize: FluentFontSizes.bodyCompact,
                onChanged: viewModel.setCustomPoly,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FluentTextBox(
                label: 'INIT',
                placeholder: '例如: FFFF',
                mono: true,
                fontSize: FluentFontSizes.bodyCompact,
                onChanged: viewModel.setCustomInit,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FluentTextBox(
                label: 'XOROUT',
                placeholder: '例如: 0000',
                mono: true,
                fontSize: FluentFontSizes.bodyCompact,
                onChanged: viewModel.setCustomXorout,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FluentToggleSwitch(
                label: 'REFIN',
                value: viewModel.customParams.refin,
                onChanged: viewModel.setCustomRefin,
              ),
            ),
            Expanded(
              child: FluentToggleSwitch(
                label: 'REFOUT',
                value: viewModel.customParams.refout,
                onChanged: viewModel.setCustomRefout,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildResultCard(BuildContext context, CrcViewModel viewModel) {
    final tokens = context.fluentTokens;
    final monoStyle = fluentMono(
      size: FluentFontSizes.bodyBase,
      color: tokens.textPrimary,
    );

    return FluentCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '计算结果',
            style: fluentText(
              size: FluentFontSizes.headingXs,
              weight: FontWeight.w600,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          if (viewModel.result == null)
            Expanded(
              child: Center(
                child: Text(
                  viewModel.calculating
                      ? '正在计算 CRC…'
                      : viewModel.calculationError ??
                            (viewModel.currentBytes == null
                                ? '请输入数据'
                                : '无法计算（请检查输入）'),
                  style: fluentText(
                    size: FluentFontSizes.bodyMd,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FluentSelectableText(
                      'HEX:  ${viewModel.formatHex(viewModel.result!)}',
                      style: monoStyle,
                    ),
                    const SizedBox(height: 6),
                    FluentSelectableText(
                      'Bin:  ${viewModel.formatBin(viewModel.result!)}',
                      style: monoStyle,
                    ),
                    const SizedBox(height: 6),
                    FluentSelectableText(
                      'Dec:  ${viewModel.formatDec(viewModel.result!)}',
                      style: monoStyle,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '字节长度: ${viewModel.currentBytes?.length ?? 0} bytes',
                      style: fluentText(
                        size: FluentFontSizes.bodySm,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFileRow(BuildContext context, CrcViewModel vm, int index) {
    final file = vm.files[index];
    final tokens = context.fluentTokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        border: index < vm.files.length - 1
            ? Border(bottom: BorderSide(color: tokens.borderSubtle))
            : null,
      ),
      child: Row(
        children: [
          FluentCheckbox(
            value: file.selected,
            onChanged: (_) => vm.toggleFileSelection(index),
          ),
          const SizedBox(width: 6),
          Icon(
            FluentAppIcons.file,
            size: 16,
            color: file.selected ? tokens.textSecondary : tokens.textDisabled,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${file.name} · ${CrcViewModel.formatFileSize(file.size)}',
              overflow: TextOverflow.ellipsis,
              style: fluentText(
                size: FluentFontSizes.bodyMd,
                color: file.selected ? tokens.textPrimary : tokens.textDisabled,
              ),
            ),
          ),
          FluentButton.icon(
            onPressed: () => vm.removeFile(index),
            icon: FluentAppIcons.close,
            size: FluentButtonSize.sm,
            tooltip: '移除',
          ),
        ],
      ),
    );
  }
}
