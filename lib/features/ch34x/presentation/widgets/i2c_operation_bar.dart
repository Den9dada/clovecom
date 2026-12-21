// 批量操作栏
//
// 全部读取、全部写入、导出 Excel 按钮

import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';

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
        child: Row(
          children: [
            FluentAction(
              label: '全部读取',
              icon: FluentAppIcons.download,
              busy: isBusy,
              onPressed: hasMap ? onReadAll : null,
            ),
            const SizedBox(width: 8),
            FluentAction(
              label: '全部写入',
              icon: FluentAppIcons.upload,
              variant: FluentButtonVariant.accent,
              busy: isBusy,
              onPressed: hasMap ? onWriteAll : null,
            ),
            if (onExport != null) ...[
              const SizedBox(width: 8),
              FluentButton(
                label: '导出Excel',
                icon: FluentAppIcons.documentDownload,
                onPressed: isBusy || !hasMap ? null : onExport,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
