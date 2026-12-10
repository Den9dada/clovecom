// 操作日志面板
//
// 显示 I2C 操作历史记录，每条记录含时间戳、操作描述、数据、成功/失败状态。

import 'package:material_ui/material_ui.dart';

import '../../domain/ch341_operation_result.dart';
import '../../../../shared/design_system/desktop_theme.dart';
import '../../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../../shared/design_system/widgets/ds_widgets.dart';

class I2cLogPanel extends StatelessWidget {
  final List<Ch341OperationResult> logs;
  final VoidCallback? onClear;

  const I2cLogPanel({super.key, required this.logs, this.onClear});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    final okCount = logs.where((l) => l.success).length;
    final failCount = logs.where((l) => !l.success).length;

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
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
            decoration: BoxDecoration(
              color: tokens.bgSidebar,
              border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
            ),
            child: Row(
              children: [
                Icon(Icons.history, size: 15, color: tokens.textSecondary),
                const SizedBox(width: 6),
                Text(
                  '操作日志',
                  style: TextStyle(
                    fontSize: TraeWorkFontSizes.bodyMd,
                    fontWeight: FontWeight.w600,
                    color: tokens.textSecondary,
                  ),
                ),
                const Spacer(),
                Text(
                  '✓$okCount',
                  style: TextStyle(
                    fontSize: TraeWorkFontSizes.bodySm,
                    color: tokens.statusSuccess,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '✗$failCount',
                  style: TextStyle(
                    fontSize: TraeWorkFontSizes.bodySm,
                    color: failCount > 0
                        ? tokens.statusError
                        : tokens.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (logs.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  DsButton.icon(
                    icon: Icons.clear_all,
                    size: DsButtonSize.sm,
                    tooltip: '清除日志',
                    onPressed: onClear,
                  ),
                ],
              ],
            ),
          ),
          // 日志列表
          Expanded(
            child: logs.isEmpty
                ? const Center(
                    child: SingleChildScrollView(
                      child: DsEmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: '暂无操作日志',
                        subtitle: '执行读取或写入寄存器后将在此记录',
                        compact: true,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: logs.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      indent: 12,
                      endIndent: 12,
                      color: tokens.borderSubtle,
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
                              style: TextStyle(
                                fontSize: TraeWorkFontSizes.bodyXs,
                                fontFamily: DesktopTokens.monoFamily,
                                fontFamilyFallback: const [
                                  'Consolas',
                                  'Menlo',
                                  'Courier New',
                                  'MiSans',
                                ],
                                color: tokens.textMuted,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              log.success ? Icons.check_circle : Icons.error,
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
                                    style: TextStyle(
                                      fontSize: TraeWorkFontSizes.bodySm,
                                      color: tokens.textPrimary,
                                    ),
                                  ),
                                  if (log.errorMessage != null)
                                    Text(
                                      log.errorMessage!,
                                      style: TextStyle(
                                        fontSize: TraeWorkFontSizes.bodyXs,
                                        color: tokens.statusError,
                                      ),
                                    ),
                                  if (log.data != null && log.data!.isNotEmpty)
                                    Text(
                                      log.hexData,
                                      style: TextStyle(
                                        fontSize: TraeWorkFontSizes.bodyXs,
                                        fontFamily: DesktopTokens.monoFamily,
                                        fontFamilyFallback: const [
                                          'Consolas',
                                          'Menlo',
                                          'Courier New',
                                          'MiSans',
                                        ],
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
