import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';

class BinLinkToolBar extends StatelessWidget {
  const BinLinkToolBar({
    super.key,
    required this.fillByte,
    required this.canExport,
    required this.onImportBin,
    required this.onAddDataSegment,
    required this.onAutoArrange,
    required this.onCheckConflicts,
    required this.onExport,
    required this.onFillByteChanged,
  });

  final int fillByte;
  final bool canExport;
  final VoidCallback onImportBin;
  final VoidCallback onAddDataSegment;
  final VoidCallback onAutoArrange;
  final VoidCallback onCheckConflicts;
  final VoidCallback onExport;
  final ValueChanged<int> onFillByteChanged;

  static const _fillPresets = [0xFF, 0x00, 0xAA, 0x55];
  static const _fillLabels = ['FF', '00', 'AA', '55'];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildContent(context, compact: constraints.maxWidth < 700),
  );

  Widget _buildContent(BuildContext context, {required bool compact}) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.bgControl,
        border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Row(
        children: [
          if (compact)
            _compactMenu(context)
          else ...[
            FluentButton(
              label: l10n.binLinkImportBin,
              icon: FluentAppIcons.documentUpload,
              variant: FluentButtonVariant.accent,
              onPressed: onImportBin,
            ),
            const SizedBox(width: 6),
            FluentButton(
              label: l10n.binLinkAddSegment,
              icon: FluentAppIcons.add,
              variant: FluentButtonVariant.accent,
              onPressed: onAddDataSegment,
            ),
            const SizedBox(width: 6),
            FluentButton(
              label: l10n.binLinkAutoArrange,
              icon: FluentAppIcons.sort,
              onPressed: onAutoArrange,
            ),
            const SizedBox(width: 6),
            FluentButton(
              label: l10n.binLinkCheckConflict,
              icon: FluentAppIcons.warning,
              onPressed: onCheckConflicts,
            ),
            const SizedBox(width: 6),
            FluentButton(
              label: l10n.binLinkExportBin,
              icon: FluentAppIcons.documentDownload,
              variant: FluentButtonVariant.accent,
              onPressed: canExport ? onExport : null,
            ),
          ],
          const Spacer(),
          Text(
            l10n.binLinkFillPrefix,
            style: fluentText(
              size: FluentFontSizes.bodyMd,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(width: 6),
          _fillDropdown(context, tokens),
        ],
      ),
    );
  }

  Widget _compactMenu(BuildContext context) {
    final l10n = context.l10n;
    return FluentMenuButton<String>(
      tooltip: l10n.binLinkActionsTooltip,
      icon: FluentAppIcons.menu,
      onSelected: (v) {
        switch (v) {
          case 'import':
            onImportBin();
          case 'add':
            onAddDataSegment();
          case 'arrange':
            onAutoArrange();
          case 'check':
            onCheckConflicts();
          case 'export':
            if (canExport) onExport();
        }
      },
      entries: [
        FluentMenuItem(
          value: 'import',
          label: l10n.binLinkImportBin,
          icon: FluentAppIcons.documentUpload,
        ),
        FluentMenuItem(
          value: 'add',
          label: l10n.binLinkAddSegment,
          icon: FluentAppIcons.add,
        ),
        FluentMenuItem(
          value: 'arrange',
          label: l10n.binLinkAutoArrange,
          icon: FluentAppIcons.sort,
        ),
        FluentMenuItem(
          value: 'check',
          label: l10n.binLinkCheckConflict,
          icon: FluentAppIcons.warning,
        ),
        if (canExport)
          FluentMenuItem(
            value: 'export',
            label: l10n.binLinkExportBin,
            icon: FluentAppIcons.documentDownload,
          ),
      ],
    );
  }

  Widget _fillDropdown(BuildContext context, FluentDesignTokens tokens) {
    final entries = <FluentMenuEntry<int>>[
      for (var i = 0; i < _fillPresets.length; i++)
        FluentMenuItem<int>(
          value: _fillPresets[i],
          label: _fillLabels[i],
          selected: fillByte == _fillPresets[i],
        ),
      const FluentMenuDivider(),
      FluentMenuItem<int>(
        value: -1,
        label: context.l10n.binLinkCustomFillOption,
      ),
    ];
    return FluentMenuButton<int>(
      minWidth: 112,
      alignEnd: true,
      onSelected: onFillByteChanged,
      entries: entries,
      child: Container(
        height: FluentControlHeight.md,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: tokens.bgInput,
          border: Border.all(color: tokens.borderDefault),
          borderRadius: FluentRadius.controlBorder,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              fillByte.toRadixString(16).padLeft(2, '0').toUpperCase(),
              style: fluentMono(
                size: FluentFontSizes.bodyMd,
                weight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              FluentAppIcons.chevronDown,
              size: 14,
              color: tokens.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
