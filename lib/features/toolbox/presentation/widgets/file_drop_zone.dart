import 'package:desktop_drop/desktop_drop.dart';
import 'package:clovecom/shared/platform/file_dialogs.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shared/design_system/desktop_theme.dart';
import '../../../../shared/design_system/widgets/ds_toast.dart';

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
    final tokens = context.tokens;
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
          borderRadius: AppRadius.lgBorder,
          border: Border.all(color: borderColor, width: _dragging ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.upload_file_outlined, color: tokens.accentPrimary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              widget.subtitle,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _pickFiles,
              icon: const Icon(Icons.folder_open_outlined, size: 16),
              label: const Text('选择文件'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickFiles() async {
    final paths = await FileDialogs.openPaths(
      allowMultiple: widget.allowMultiple,
      filter: FileDialogFilter('支持的文件', widget.allowedExtensions),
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
      showDsToast('包含不支持的文件类型，已忽略', kind: DsToastKind.warning);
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
