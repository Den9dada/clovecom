/// CloveCOM 统一高频组件集（全应用只保留一套规范实现）。
///
/// 包含：
/// - [DsSubTabBar]：统一顶部二级导航（底部分割线 + 2px 强调色下划线 Tab）
/// - [DsListItem]：统一列表选中态（圆角 6px + accent-subtle 背景 + accent-primary 文字，无外描边）
/// - [DsTogglePill]：统一选项开关胶囊（激活态清晰浅底 + 强调色描边反馈）
/// - [DsEmptyState]：统一空状态占位（低饱和线性图标 + 简短说明 + 可选引导操作）
library;

import 'package:material_ui/material_ui.dart';

import '../theme/app_design_tokens.dart';
import '../theme/traework_theme.dart';

/// 顶部二级导航项定义。
class DsSubTabItem {
  const DsSubTabItem({
    required this.label,
    this.icon,
    this.badge,
    this.key,
  });

  final String label;
  final IconData? icon;
  final String? badge;
  final Key? key;
}

/// 统一顶部二级导航条（工具箱、CH34x 调试、协议编辑共用）。
///
/// 采用现代 IDE 风格：与主工作区通栏衔接，底部 1px `border-subtle` 分割线，
/// 激活项使用 `accent-primary` 文字与 2px 底部下划线指示条。
class DsSubTabBar extends StatelessWidget {
  const DsSubTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
    this.trailing,
    this.leading,
    this.height = AppControlHeight.bar,
    this.backgroundColor,
  });

  final List<DsSubTabItem> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget? leading;
  final Widget? trailing;
  final double height;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: backgroundColor ?? tokens.bgPanel,
        border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: AppSpacing.s8),
          ],
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < tabs.length; i++)
                    _DsSubTabButton(
                      key: tabs[i].key,
                      item: tabs[i],
                      selected: i == selectedIndex,
                      onTap: () => onSelected(i),
                    ),
                ],
              ),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.s8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class _DsSubTabButton extends StatefulWidget {
  const _DsSubTabButton({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final DsSubTabItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_DsSubTabButton> createState() => _DsSubTabButtonState();
}

class _DsSubTabButtonState extends State<_DsSubTabButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final selected = widget.selected;
    final fg = selected
        ? tokens.accentPrimary
        : _hovered
        ? tokens.textPrimary
        : tokens.textSecondary;

    return Semantics(
      container: true,
      excludeSemantics: true,
      selected: selected,
      button: true,
      label: widget.item.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
            decoration: BoxDecoration(
              color: _hovered && !selected ? tokens.bgHover : Colors.transparent,
              border: Border(
                bottom: BorderSide(
                  color: selected ? tokens.accentPrimary : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.item.icon != null) ...[
                  Icon(widget.item.icon, size: 15, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(
                  widget.item.label,
                  style: TextStyle(
                    fontSize: TraeWorkFontSizes.bodyMd,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                ),
                if (widget.item.badge != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? tokens.accentSubtle : tokens.bgHover,
                      borderRadius: AppRadius.smBorder,
                    ),
                    child: Text(
                      widget.item.badge!,
                      style: TextStyle(
                        fontSize: TraeWorkFontSizes.bodyXs,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? tokens.accentPrimary
                            : tokens.textMuted,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 统一列表选中项（左侧主导航、CH34x 寄存器列表、协议脚本列表共用）。
///
/// 选中态统一采用 `radius-md: 6px`、`accent-subtle` 背景 + `accent-primary` 文字，
/// 不添加杂乱的实线外描边。
class DsListItem extends StatefulWidget {
  const DsListItem({
    super.key,
    required this.child,
    this.selected = false,
    this.onTap,
    this.onDoubleTap,
    this.onSecondaryTapDown,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    this.margin = const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    this.height,
  });

  final Widget child;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final GestureTapDownCallback? onSecondaryTapDown;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double? height;

  @override
  State<DsListItem> createState() => _DsListItemState();
}

class _DsListItemState extends State<DsListItem> {
  bool _hovered = false;

  @override
  void didUpdateWidget(covariant DsListItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onTap == null && _hovered) {
      _hovered = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final selected = widget.selected;
    final interactive = widget.onTap != null;
    final bg = selected
        ? tokens.accentSubtle
        : (_hovered && interactive)
        ? tokens.bgHover
        : Colors.transparent;
    final fg = selected ? tokens.accentPrimary : tokens.textPrimary;

    return Padding(
      padding: widget.margin,
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        selected: selected,
        button: interactive,
        child: MouseRegion(
          cursor: interactive
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onEnter: interactive
              ? (_) {
                  if (!_hovered) setState(() => _hovered = true);
                }
              : null,
          onExit: (_) {
            if (_hovered) setState(() => _hovered = false);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onDoubleTap: widget.onDoubleTap,
            onSecondaryTapDown: widget.onSecondaryTapDown,
            child: Container(
              height: widget.height,
              padding: widget.padding,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: AppRadius.mdBorder,
              ),
              child: IconTheme.merge(
                data: IconThemeData(
                  size: 16,
                  color: selected ? tokens.accentPrimary : tokens.textSecondary,
                ),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    fontSize: TraeWorkFontSizes.bodyMd,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: fg,
                  ),
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 统一选项开关胶囊（用于发送区底部“文本/协议构帧/无行尾/循环”等配置开关）。
///
/// 激活态提供明确的 `accent-subtle` 浅底 + `accent-border` 描边 + `accent-primary` 文字，
/// 未激活态透明底 + 悬停 `bg-hover` 反馈。
class DsTogglePill extends StatefulWidget {
  const DsTogglePill({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
    this.icon,
    this.tooltip,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final String? tooltip;

  @override
  State<DsTogglePill> createState() => _DsTogglePillState();
}

class _DsTogglePillState extends State<DsTogglePill> {
  bool _hovered = false;

  @override
  void didUpdateWidget(covariant DsTogglePill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onTap == null && _hovered) {
      _hovered = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final enabled = widget.onTap != null;
    final selected = widget.selected;
    final bg = !enabled
        ? Colors.transparent
        : selected
        ? tokens.accentSubtle
        : _hovered
        ? tokens.bgHover
        : Colors.transparent;
    final borderColor = !enabled
        ? Colors.transparent
        : selected
        ? tokens.accentBorder
        : _hovered
        ? tokens.borderSubtle
        : Colors.transparent;
    final fg = !enabled
        ? tokens.textDisabled
        : selected
        ? tokens.accentPrimary
        : _hovered
        ? tokens.textPrimary
        : tokens.textSecondary;

    Widget pill = Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      toggled: selected,
      enabled: enabled,
      label: widget.label,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: enabled
            ? (_) {
                if (!_hovered) setState(() => _hovered = true);
              }
            : null,
        onExit: (_) {
          if (_hovered) setState(() => _hovered = false);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: AppControlHeight.sm,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: AppRadius.mdBorder,
              border: Border.all(color: borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 13, color: fg),
                  const SizedBox(width: 4),
                ],
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: TraeWorkFontSizes.bodySm,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (widget.tooltip != null) {
      pill = Tooltip(
        message: widget.tooltip!,
        excludeFromSemantics: true,
        child: pill,
      );
    }
    return pill;
  }
}

/// 统一空状态占位组件（低饱和线性图标 + 简短说明 + 可选引导操作）。
class DsEmptyState extends StatelessWidget {
  const DsEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? AppSpacing.s16 : AppSpacing.s24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: compact ? 40 : 48,
                height: compact ? 40 : 48,
                decoration: BoxDecoration(
                  color: tokens.bgSidebar,
                  borderRadius: AppRadius.lgBorder,
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: Icon(
                  icon,
                  size: compact ? 20 : 24,
                  color: tokens.textMuted,
                ),
              ),
              SizedBox(height: compact ? AppSpacing.s8 : AppSpacing.s12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: compact
                      ? TraeWorkFontSizes.bodyMd
                      : TraeWorkFontSizes.headingXs,
                  fontWeight: FontWeight.w600,
                  color: tokens.textSecondary,
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.s4),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: TraeWorkFontSizes.bodySm,
                    color: tokens.textMuted,
                  ),
                ),
              ],
              if (action != null) ...[
                SizedBox(height: compact ? AppSpacing.s12 : AppSpacing.s16),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
