import 'package:material_ui/material_ui.dart';

import '../../../../shared/design_system/desktop_theme.dart';
import '../../../../shared/design_system/theme/app_design_tokens.dart';

/// 数据区多标签页单条标签描述。
class ToolboxFileTabItem {
  const ToolboxFileTabItem({
    required this.title,
    this.badge,
    this.dirty = false,
    this.hasError = false,
    this.tooltip,
  });

  final String title;
  final String? badge;
  final bool dirty;
  final bool hasError;
  final String? tooltip;
}

/// 工具箱数据区顶部多文件标签栏（用于 HEX/BIN 互转与 BIN 编辑的多文件切换与关闭）。
class ToolboxFileTabBar extends StatelessWidget {
  const ToolboxFileTabBar({
    super.key,
    required this.tabs,
    required this.activeIndex,
    required this.onSelect,
    required this.onClose,
  });

  final List<ToolboxFileTabItem> tabs;
  final int activeIndex;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onClose;

  @override
  Widget build(BuildContext context) {
    if (tabs.isEmpty) return const SizedBox.shrink();
    final tokens = context.tokens;
    final colors = Theme.of(context).colorScheme;

    return Container(
      height: 32,
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        itemCount: tabs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          final item = tabs[index];
          final active = index == activeIndex;
          final borderColor = item.hasError
              ? colors.error
              : active
              ? colors.primary.withValues(alpha: 0.55)
              : tokens.borderSubtle;
          final bgColor = active
              ? tokens.bgPanel
              : tokens.bgSidebar.withValues(alpha: 0.5);

          Widget tab = Material(
            color: bgColor,
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.mdBorder,
              side: BorderSide(color: borderColor),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('toolbox-data-tab-$index'),
              onTap: () => onSelect(index),
              child: Padding(
                padding: const EdgeInsets.only(left: 8, right: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (item.badge != null && item.badge!.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: item.hasError
                              ? colors.errorContainer
                              : colors.primaryContainer.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: Text(
                          item.badge!,
                          style: TextStyle(
                            fontFamily: DesktopTokens.monoFamily,
                            fontSize: TraeWorkFontSizes.dataAnnotation,
                            fontWeight: FontWeight.w600,
                            color: item.hasError
                                ? colors.onErrorContainer
                                : colors.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(
                        item.dirty ? '${item.title} *' : item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: TraeWorkFontSizes.bodySm,
                          fontWeight: active
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: item.hasError
                              ? colors.error
                              : active
                              ? tokens.textPrimary
                              : tokens.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: IconButton(
                        key: ValueKey('toolbox-data-tab-close-$index'),
                        tooltip: '关闭标签',
                        padding: EdgeInsets.zero,
                        iconSize: 13,
                        onPressed: () => onClose(index),
                        icon: Icon(Icons.close, color: tokens.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );

          if (item.tooltip != null && item.tooltip!.isNotEmpty) {
            tab = Tooltip(
              message: item.tooltip!,
              waitDuration: const Duration(milliseconds: 500),
              child: tab,
            );
          }
          return tab;
        },
      ),
    );
  }
}
