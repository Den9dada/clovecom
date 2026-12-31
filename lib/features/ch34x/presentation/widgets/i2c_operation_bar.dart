// 批量操作栏
//
// 全部读取、全部写入、导出 Excel 按钮

import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';

class I2cOperationBar extends StatelessWidget {
  final bool isBusy;
  final bool hasMap;
  final VoidCallback? onReadAll;
  final VoidCallback? onWriteAll;
  final VoidCallback? onExport;

  const I2cOperationBar({
    super.key,
    required this.isBusy,
    required this.hasMap,
    this.onReadAll,
    this.onWriteAll,
    this.onExport,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: FluentCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FluentAction(
              label: context.l10n.ch34xReadAll,
              icon: FluentAppIcons.download,
              busy: isBusy,
              onPressed: hasMap ? onReadAll : null,
            ),
            FluentAction(
              label: context.l10n.ch34xWriteAll,
              icon: FluentAppIcons.upload,
              variant: FluentButtonVariant.accent,
              busy: isBusy,
              onPressed: hasMap ? onWriteAll : null,
            ),
            if (onExport != null)
              FluentButton(
                label: context.l10n.ch34xExportExcel,
                icon: FluentAppIcons.documentDownload,
                onPressed: isBusy || !hasMap ? null : onExport,
              ),
          ],
        ),
      ),
    );
  }
}
