import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';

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
    final tokens = context.fluentTokens;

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

          Widget tab = _ToolboxFileTabChip(
            index: index,
            item: item,
            active: active,
            onSelect: onSelect,
            onClose: onClose,
          );

          if (item.tooltip != null && item.tooltip!.isNotEmpty) {
            tab = FluentTooltip(
              message: item.tooltip!,
              child: tab,
            );
          }
          return tab;
        },
      ),
    );
  }
}

class _ToolboxFileTabChip extends StatefulWidget {
  const _ToolboxFileTabChip({
    required this.index,
    required this.item,
    required this.active,
    required this.onSelect,
    required this.onClose,
  });

  final int index;
  final ToolboxFileTabItem item;
  final bool active;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onClose;

  @override
  State<_ToolboxFileTabChip> createState() => _ToolboxFileTabChipState();
}

class _ToolboxFileTabChipState extends State<_ToolboxFileTabChip> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final item = widget.item;
    final active = widget.active;
    final borderColor = item.hasError
        ? tokens.statusError
        : active
        ? tokens.accentPrimary.withValues(alpha: 0.55)
        : _hovered
        ? tokens.borderDefault
        : tokens.borderSubtle;
    final bgColor = active
        ? tokens.bgPanel
        : _pressed
        ? tokens.bgActive
        : _hovered
        ? tokens.bgHover
        : tokens.bgSidebar.withValues(alpha: 0.5);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: FluentRadius.mdBorder,
        border: Border.all(color: borderColor),
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          key: ValueKey('toolbox-data-tab-${widget.index}'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: () => widget.onSelect(widget.index),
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
                          ? tokens.statusErrorBg
                          : tokens.accentSubtle,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      item.badge!,
                      style: fluentMono(
                        size: FluentFontSizes.dataAnnotation,
                        weight: FontWeight.w600,
                        color: item.hasError
                            ? tokens.statusError
                            : tokens.accentPrimary,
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
                    style: fluentText(
                      size: FluentFontSizes.bodySm,
                      weight: active ? FontWeight.w600 : FontWeight.w400,
                      color: item.hasError
                          ? tokens.statusError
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
                  child: FluentButton.icon(
                    key: ValueKey('toolbox-data-tab-close-${widget.index}'),
                    tooltip: context.l10n.toolboxTabCloseTooltip,
                    size: FluentButtonSize.sm,
                    onPressed: () => widget.onClose(widget.index),
                    icon: FluentAppIcons.close,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
