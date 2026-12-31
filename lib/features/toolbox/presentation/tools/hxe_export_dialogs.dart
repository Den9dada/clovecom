import 'package:clovecom_core/shared/binary/hex_text_parser.dart';
import 'package:clovecom_core/shared/binary/hex_writer.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../application/hxe_viewmodel.dart';
import '../../domain/bin_file_entry.dart';

typedef _HexOptions = ({int? base, bool skipHoles});

Future<void> showHxeExport(
  BuildContext context, HxeViewModel vm, {required bool batch, required bool hex}
) async {
  _HexOptions? options;
  if (hex) {
    options = await showFluentDialog<_HexOptions>(
      context: context,
      builder: (_) => _HexExportDialog(
        files: batch ? vm.files : [vm.activeFile!],
        initial: vm.baseAddress,
        batch: batch,
      ),
    );
    if (options == null || !context.mounted) return;
  }
  Future<ExistingFilesChoice> confirm(List<String> paths) async {
    if (!context.mounted) return ExistingFilesChoice.cancel;
    final l10n = context.l10n;
    return await showFluentDialog<ExistingFilesChoice>(
      context: context,
      builder: (ctx) => FluentDialog(
        title: Text(l10n.hxeExistingFiles),
        content: SingleChildScrollView(child: Text(paths.join('\n'))),
        actions: [
          FluentButton(label: l10n.commonCancel, onPressed: () => Navigator.pop(ctx)),
          FluentButton(label: l10n.hxeSkipExisting,
            onPressed: () => Navigator.pop(ctx, ExistingFilesChoice.skip)),
          FluentButton(label: l10n.hxeOverwriteAll,
            onPressed: () => Navigator.pop(ctx, ExistingFilesChoice.overwrite)),
        ],
      ),
    ) ?? ExistingFilesChoice.cancel;
  }

  final report = await switch ((batch, options)) {
    (true, final o?) => vm.exportBatchHex(baseAddress: o.base,
        skipHoles: o.skipHoles, decideExisting: confirm),
    (true, null) => vm.exportBatchBin(decideExisting: confirm),
    (false, final o?) => vm.exportCurrentHex(baseAddress: o.base, skipHoles: o.skipHoles),
    (false, null) => vm.exportCurrentBin(),
  };
  if (!context.mounted || report.cancelled) return;
  final l10n = context.l10n;
  final failures = report.failures.toList();
  final summary = report.error ??
      l10n.hxeExportCounts(report.saved, failures.length, report.skipped);
  if (batch && failures.isNotEmpty) {
    await showFluentDialog<void>(
      context: context,
      builder: (ctx) => FluentDialog(
        title: Text(l10n.hxeExportReport),
        content: SingleChildScrollView(
          child: Text([summary, for (final f in failures)
            '${f.source} → ${f.target}\n${f.error}'].join('\n\n')),
        ),
        actions: [FluentButton(label: l10n.commonOk, onPressed: () => Navigator.pop(ctx))],
      ),
    );
  } else if (report.error != null || failures.isNotEmpty) {
    showFluentToast(failures.firstOrNull?.error ?? summary, kind: FluentToastKind.error);
  } else if (batch) {
    showFluentToast(summary, kind: FluentToastKind.success);
  }
}

class _HexExportDialog extends StatefulWidget {
  const _HexExportDialog({required this.files, required this.initial, required this.batch});
  final List<BinFileEntry> files;
  final int initial;
  final bool batch;

  @override
  State<_HexExportDialog> createState() => _HexExportDialogState();
}

class _HexExportDialogState extends State<_HexExportDialog> {
  late final _address = TextEditingController(
    text: '0x${widget.initial.toRadixString(16).toUpperCase()}',
  );
  bool _uniform = false;
  bool _skipHoles = false;
  bool _invalid = false;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  void _confirm() {
    int? base;
    if (!widget.batch || _uniform) {
      try {
        base = HexTextParser.parseNumber(_address.text);
      } on FormatException {
        setState(() => _invalid = true);
        return;
      }
      for (final file in widget.files) {
        if (!HexWriter.fitsAddressSpace(file.currentBytes, base, skipHoles: _skipHoles)) {
          setState(() => _invalid = true);
          return;
        }
      }
    }
    Navigator.pop<_HexOptions>(context, (base: base, skipHoles: _skipHoles));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final batch = widget.batch;
    final hasHoles = widget.files.any((file) => file.hasAddressHoles);
    final hint = hasHoles ? l10n.hxeSkipAddressHolesHint
        : batch ? l10n.hxeBatchNoAddressHolesHint
        : widget.files.first.extension == 'bin' ? l10n.hxeBinNoAddressHolesHint
        : l10n.hxeNoAddressHolesHint;
    final secondary = fluentText(size: FluentFontSizes.bodySm, color: context.fluentTokens.textSecondary);
    return FluentDialog(
      title: Text(batch ? l10n.hxeBatchExportHexTitle : l10n.hxeExportHexTitle),
      content: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(batch ? l10n.hxeOriginalBases : l10n.hxeExportHexDesc, style: secondary),
          const SizedBox(height: 12),
          if (batch) FluentToggleSwitch(
            value: _uniform, label: l10n.hxeUnifiedAddress,
            onChanged: (v) => setState(() {
              _uniform = v;
              _invalid = false;
            }),
          ),
          if (!batch || _uniform) FluentTextBox(
            controller: _address, autofocus: true, expand: true, mono: true,
            label: l10n.hxeStartAddressLabel,
            placeholder: l10n.hxeStartAddressPlaceholder,
            errorText: _invalid ? l10n.hxeInvalidAddress : null,
            onChanged: (_) { if (_invalid) setState(() => _invalid = false); },
          ),
          const SizedBox(height: 12),
          FluentCheckbox(
            label: l10n.hxeSkipAddressHoles,
            value: _skipHoles,
            onChanged: hasHoles ? (v) => setState(() {
              _skipHoles = v ?? false;
              _invalid = false;
            }) : null,
          ),
          const SizedBox(height: 4),
          Text(hint, style: secondary),
        ],
      )),
      actions: [
        FluentButton(label: l10n.commonCancel, onPressed: () => Navigator.pop(context)),
        FluentButton(label: l10n.commonExport, variant: FluentButtonVariant.accent, onPressed: _confirm),
      ],
    );
  }
}
