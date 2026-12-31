import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';

class FileDropZone extends StatefulWidget {
  const FileDropZone({
    super.key,
    required this.title,
    required this.subtitle,
    required this.allowedExtensions,
    required this.allowMultiple,
    required this.onFilesSelected,
  });

  final String title;
  final String subtitle;
  final List<String> allowedExtensions;
  final bool allowMultiple;
  final Future<void> Function(List<String> paths) onFilesSelected;

  @override
  State<FileDropZone> createState() => _FileDropZoneState();
}

class _FileDropZoneState extends State<FileDropZone> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final borderColor = _dragging ? tokens.accentPrimary : tokens.borderDefault;

    return DropTarget(
      onDragDone: (details) async {
        final paths = details.files
            .map((file) => file.path)
            .where((path) => path.isNotEmpty)
            .toList();
        await _handlePaths(paths);
      },
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _dragging
              ? Color.alphaBlend(tokens.accentSubtle, tokens.bgSidebar)
              : tokens.bgSidebar,
          borderRadius: FluentRadius.overlayBorder,
          border: Border.all(color: borderColor, width: _dragging ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(FluentAppIcons.documentUpload, color: tokens.accentPrimary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.title,
                    style: fluentText(
                      size: FluentFontSizes.headingXs,
                      weight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              widget.subtitle,
              style: fluentText(
                size: FluentFontSizes.bodySm,
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            FluentButton(
              label: context.l10n.toolboxDropChooseFile,
              icon: FluentAppIcons.folderOpen,
              onPressed: _pickFiles,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickFiles() async {
    final l10n = context.l10n;
    final paths = await FileDialogs.openPaths(
      allowMultiple: widget.allowMultiple,
      filter: FileDialogFilter(
        l10n.toolboxDropSupportedFiles,
        widget.allowedExtensions,
      ),
    );
    if (paths.isEmpty) return;
    await _handlePaths(paths);
  }

  Future<void> _handlePaths(List<String> paths) async {
    if (mounted) {
      setState(() => _dragging = false);
    }
    final accepted = paths.where(_isAllowed).toList();
    if (accepted.length != paths.length && mounted) {
      showFluentToast(
        context.l10n.toolboxDropIgnoredUnsupported,
        kind: FluentToastKind.warning,
      );
    }
    if (accepted.isEmpty) {
      return;
    }
    await widget.onFilesSelected(
      widget.allowMultiple ? accepted : <String>[accepted.first],
    );
  }

  bool _isAllowed(String path) {
    if (widget.allowedExtensions.isEmpty) {
      return true;
    }
    final lower = path.toLowerCase();
    return widget.allowedExtensions.any((extension) {
      final normalized = extension.toLowerCase().replaceFirst('.', '');
      return lower.endsWith('.$normalized');
    });
  }
}
