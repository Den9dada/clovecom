import 'package:clovecom_core/shared/checksum/crc_params.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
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
      toolTitle: context.l10n.toolboxToolCrc,
      createViewModel: CrcViewModel.new,
      errorOf: (vm) => vm.calculationError,
      buildStatus: (ctx, vm) {
        final l10n = ctx.l10n;
        final selected = vm.selectedFiles;
        final text = selected.isEmpty
            ? (vm.files.isEmpty
                  ? l10n.crcStatusReady
                  : l10n.crcStatusNoSelection)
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
              context.l10n.crcFilePreview(
                viewModel.selectedFiles.length,
                viewModel.files.length,
                CrcViewModel.formatFileSize(viewModel.selectedFileSize),
              ),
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
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    return FluentCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.crcDataInputTitle,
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
            items: [
              const (
                value: DataInputMode.hex,
                label: 'HEX',
                icon: FluentAppIcons.hexagon,
              ),
              const (
                value: DataInputMode.ascii,
                label: 'ASCII',
                icon: FluentAppIcons.textFields,
              ),
              (
                value: DataInputMode.file,
                label: l10n.crcInputModeFile,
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
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    switch (viewModel.inputMode) {
      case DataInputMode.hex:
        return FluentTextBox(
          maxLines: 4,
          minLines: 4,
          mono: true,
          fontSize: FluentFontSizes.bodyCompact,
          placeholder: l10n.crcHexPlaceholder,
          padding: const EdgeInsets.all(10),
          onChanged: viewModel.setHexText,
        );
      case DataInputMode.ascii:
        return FluentTextBox(
          maxLines: 4,
          minLines: 4,
          placeholder: l10n.crcAsciiPlaceholder,
          padding: const EdgeInsets.all(10),
          onChanged: viewModel.setAsciiText,
        );
      case DataInputMode.file:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FileDropZone(
              title: l10n.crcImportFilesTitle,
              subtitle: l10n.crcImportFilesSubtitle,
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
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final presetItems = CrcPresets.presetNames
        .map(
          (name) => FluentComboItem<String>(
            value: name,
            label: name == '自定义' ? l10n.crcCustomModel : name,
          ),
        )
        .toList();

    return FluentCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.crcParamsTitle,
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
                  label: l10n.crcPresetModel,
                  value: viewModel.selectedPreset ?? '自定义',
                  expand: true,
                  items: presetItems,
                  onChanged: (value) {
                    viewModel.selectPreset(value == '自定义' ? null : value);
                  },
                ),
              ),
              const SizedBox(width: 6),
              _buildAboutButton(context, viewModel, tokens),
            ],
          ),
          if (!viewModel.isCustomMode) ...[
            const SizedBox(height: 10),
            _buildPresetParams(context, viewModel, tokens),
          ],
          if (viewModel.isCustomMode) ...[
            const SizedBox(height: 10),
            _buildCustomParams(context, viewModel),
          ],
        ],
      ),
    );
  }

  Widget _buildPresetParams(
    BuildContext context,
    CrcViewModel viewModel,
    FluentDesignTokens tokens,
  ) {
    final l10n = context.l10n;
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
          _paramRow(l10n.crcParamWidth, '${p.width}', labelStyle, valueStyle),
          const SizedBox(height: 4),
          _paramRow(
            l10n.crcParamPoly,
            '0x${hexVal(p.poly)}',
            labelStyle,
            valueStyle,
          ),
          const SizedBox(height: 4),
          _paramRow(
            l10n.crcParamInit,
            '0x${hexVal(p.init)}',
            labelStyle,
            valueStyle,
          ),
          const SizedBox(height: 4),
          _paramRow(
            l10n.crcParamXorOut,
            '0x${hexVal(p.xorout)}',
            labelStyle,
            valueStyle,
          ),
          const SizedBox(height: 4),
          _paramRow(
            l10n.crcParamRefIn,
            p.refin ? 'true' : 'false',
            labelStyle,
            valueStyle,
          ),
          const SizedBox(height: 4),
          _paramRow(
            l10n.crcParamRefOut,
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
    BuildContext context,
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
            message: context.l10n.crcPresetListTooltip,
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
                    context.l10n.crcPresetListTitle,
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
                  tooltip: context.l10n.commonClose,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.l10n.crcDocTitle, style: headingStyle),
                    const SizedBox(height: 4),
                    Text(context.l10n.crcDocIntro, style: bodyStyle),
                    const SizedBox(height: 10),
                    Text(context.l10n.crcDocModelHeading, style: headingStyle),
                    const SizedBox(height: 4),
                    Text(context.l10n.crcDocName, style: bodyStyle),
                    Text(context.l10n.crcDocWidth, style: bodyStyle),
                    Text(context.l10n.crcDocPoly, style: bodyStyle),
                    Text(context.l10n.crcDocInit, style: bodyStyle),
                    Text(context.l10n.crcDocRefIn, style: bodyStyle),
                    Text(context.l10n.crcDocRefOut, style: bodyStyle),
                    Text(context.l10n.crcDocXorOut, style: bodyStyle),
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
                              cell(
                                context.l10n.crcTableColName,
                                headerCellStyle,
                              ),
                              cell(
                                context.l10n.crcTableColWidth,
                                headerCellStyle,
                                right: true,
                              ),
                              cell(
                                context.l10n.crcTableColPoly,
                                headerCellStyle,
                              ),
                              cell(
                                context.l10n.crcTableColInit,
                                headerCellStyle,
                              ),
                              cell(
                                context.l10n.crcTableColXorOut,
                                headerCellStyle,
                              ),
                              cell(
                                context.l10n.crcTableColRefIn,
                                headerCellStyle,
                              ),
                              cell(
                                context.l10n.crcTableColRefOut,
                                headerCellStyle,
                              ),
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

  Widget _buildCustomParams(BuildContext context, CrcViewModel viewModel) {
    final l10n = context.l10n;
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
                placeholder: l10n.crcPolyPlaceholder,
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
                placeholder: l10n.crcInitPlaceholder,
                mono: true,
                fontSize: FluentFontSizes.bodyCompact,
                onChanged: viewModel.setCustomInit,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FluentTextBox(
                label: 'XOROUT',
                placeholder: l10n.crcXorOutPlaceholder,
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
    final l10n = context.l10n;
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
            l10n.crcResultTitle,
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
                      ? l10n.crcCalculating
                      : viewModel.calculationError ??
                            (viewModel.currentBytes == null
                                ? l10n.crcInputPrompt
                                : l10n.crcCannotCalculate),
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
                      l10n.crcByteLength(viewModel.currentBytes?.length ?? 0),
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
            tooltip: context.l10n.crcRemoveFileTooltip,
          ),
        ],
      ),
    );
  }
}
