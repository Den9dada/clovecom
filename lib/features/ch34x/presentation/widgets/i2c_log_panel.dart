// 操作日志面板
//
// 显示 I2C 操作历史记录，每条记录含时间戳、操作描述、数据、成功/失败状态。

import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../domain/ch341_operation_result.dart';

class I2cLogPanel extends StatelessWidget {
  final List<Ch341OperationResult> logs;
  final VoidCallback? onClear;

  const I2cLogPanel({super.key, required this.logs, this.onClear});

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;

    final okCount = logs.where((l) => l.success).length;
    final failCount = logs.length - okCount;

    return Container(
      decoration: BoxDecoration(
        color: tokens.bgPanel,
        border: Border(top: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Column(
        children: [
          // 头部：标题 + 统计 + 清除
          Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: FluentSpacing.s12),
            decoration: BoxDecoration(
              color: tokens.bgSidebar,
              border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
            ),
            child: Row(
              children: [
                Icon(
                  FluentAppIcons.history,
                  size: 15,
                  color: tokens.textSecondary,
                ),
                const SizedBox(width: 6),
                Text(
                  context.l10n.ch34xOpLogTitle,
                  style: fluentText(
                    size: FluentFontSizes.bodyMd,
                    weight: FontWeight.w600,
                    color: tokens.textSecondary,
                  ),
                ),
                const Spacer(),
                Text(
                  '✓$okCount',
                  style: fluentText(
                    size: FluentFontSizes.bodySm,
                    color: tokens.statusSuccess,
                    weight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '✗$failCount',
                  style: fluentText(
                    size: FluentFontSizes.bodySm,
                    color: failCount > 0
                        ? tokens.statusError
                        : tokens.textMuted,
                    weight: FontWeight.w500,
                  ),
                ),
                if (logs.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  FluentButton.icon(
                    icon: FluentAppIcons.deleteSweep,
                    size: FluentButtonSize.sm,
                    tooltip: context.l10n.ch34xClearLogTooltip,
                    onPressed: onClear,
                  ),
                ],
              ],
            ),
          ),
          // 日志列表
          Expanded(
            child: logs.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      primary: false,
                      child: FluentEmptyState(
                        icon: FluentAppIcons.receipt,
                        title: context.l10n.ch34xOpLogEmptyTitle,
                        description: context.l10n.ch34xOpLogEmptyDesc,
                      ),
                    ),
                  )
                : ListView.separated(
                    primary: false,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: logs.length,
                    separatorBuilder: (_, _) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: FluentDivider(color: tokens.borderSubtle),
                    ),
                    itemBuilder: (context, index) {
                      final log = logs[index];
                      final time =
                          '${log.timestamp.hour.toString().padLeft(2, '0')}:${log.timestamp.minute.toString().padLeft(2, '0')}:${log.timestamp.second.toString().padLeft(2, '0')}';
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              time,
                              style: fluentMono(
                                size: FluentFontSizes.bodyXs,
                                color: tokens.textMuted,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              log.success
                                  ? FluentAppIcons.checkCircleFilled
                                  : FluentAppIcons.errorFilled,
                              size: 14,
                              color: log.success
                                  ? tokens.statusSuccess
                                  : tokens.statusError,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    log.description,
                                    style: fluentText(
                                      size: FluentFontSizes.bodySm,
                                      color: tokens.textPrimary,
                                    ),
                                  ),
                                  if (log.errorMessage != null)
                                    Text(
                                      log.errorMessage!,
                                      style: fluentText(
                                        size: FluentFontSizes.bodyXs,
                                        color: tokens.statusError,
                                      ),
                                    ),
                                  if (log.data != null && log.data!.isNotEmpty)
                                    Text(
                                      log.hexData,
                                      style: fluentMono(
                                        size: FluentFontSizes.bodyXs,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
