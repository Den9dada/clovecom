import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import '../../shared/fluent/fluent.dart';
import '../../shared/l10n/l10n.dart';
import '../../shared/workbench/window_chrome_insets.dart';

const Color _kTransparent = Color(0x00000000);

/// 统一顶栏高度（遵循 macOS HIG 44pt 舒展工具栏高度，供侧边栏头部、主工作区顶栏与窗口控制区对齐）。
const double kDesktopChromeTopBarHeight = 44;

/// 左侧边栏折叠后，右侧主卡片左上角单个折叠按键预留宽度。
const double kCollapsedSidebarToggleInset = 42;

/// 右上角内嵌胶囊窗口三键总宽（3×34 + 2×2 + 右边距 8 + 左侧呼吸间距 4）。
const double kDesktopCaptionButtonsInset = 118;

/// 左侧边栏顶部保留导航折叠按钮与窗口拖拽区（无多余底边线）。
class DesktopSidebarHeader extends StatelessWidget {
  const DesktopSidebarHeader({
    super.key,
    required this.onCollapse,
  });

  final VoidCallback onCollapse;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: kDesktopChromeTopBarHeight,
      child: Row(
        children: [
          const SizedBox(width: 8),
          FluentButton.icon(
            key: const ValueKey('sidebar-collapse-button'),
            icon: FluentAppIcons.menu,
            tooltip: context.l10n.windowCollapseNav,
            onPressed: onCollapse,
          ),
          const Expanded(child: WindowDragArea()),
        ],
      ),
    );
  }
}

/// 方案 A 右上角内嵌胶囊窗口控制三键（仅保留最小化 / 最大化 / 关闭）。
class DesktopWindowCaptionButtons extends StatefulWidget {
  const DesktopWindowCaptionButtons({super.key});

  @override
  State<DesktopWindowCaptionButtons> createState() =>
      _DesktopWindowCaptionButtonsState();
}

class _DesktopWindowCaptionButtonsState
    extends State<DesktopWindowCaptionButtons>
    with WindowListener {
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    if (WindowDragArea.isDesktop) {
      windowManager.addListener(this);
      _syncMaximizedState();
    }
  }

  Future<void> _syncMaximizedState() async {
    try {
      final maximized = await windowManager.isMaximized();
      if (mounted && maximized != _maximized) {
        setState(() => _maximized = maximized);
      }
    } catch (_) {
      // Widget 测试环境无原生 window_manager 通道时忽略。
    }
  }

  @override
  void dispose() {
    if (WindowDragArea.isDesktop) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  Future<void> _toggleMaximize() async {
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!WindowDragArea.isDesktop) return const SizedBox.shrink();
    return SizedBox(
      height: kDesktopChromeTopBarHeight,
      child: Padding(
        padding: const EdgeInsets.only(left: 4, right: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _WindowCaptionPillButton(
              tooltip: context.l10n.windowMinimize,
              icon: FluentAppIcons.windowMinimize,
              onPressed: () => windowManager.minimize(),
            ),
            const SizedBox(width: 2),
            _WindowCaptionPillButton(
              tooltip: _maximized
                  ? context.l10n.windowRestore
                  : context.l10n.windowMaximize,
              icon: _maximized
                  ? FluentAppIcons.windowRestore
                  : FluentAppIcons.windowMaximize,
              onPressed: _toggleMaximize,
            ),
            const SizedBox(width: 2),
            _WindowCaptionPillButton(
              tooltip: context.l10n.windowClose,
              icon: FluentAppIcons.close,
              isClose: true,
              onPressed: () => windowManager.close(),
            ),
          ],
        ),
      ),
    );
  }
}

class _WindowCaptionPillButton extends StatefulWidget {
  const _WindowCaptionPillButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.isClose = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool isClose;

  @override
  State<_WindowCaptionPillButton> createState() =>
      _WindowCaptionPillButtonState();
}

class _WindowCaptionPillButtonState extends State<_WindowCaptionPillButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bg = widget.isClose
        ? (_pressed
              ? tokens.statusError.withValues(alpha: 0.85)
              : _hovered
              ? tokens.statusError
              : _kTransparent)
        : (_pressed
              ? tokens.bgActive
              : _hovered
              ? tokens.bgHover
              : _kTransparent);
    final fg = widget.isClose && (_hovered || _pressed)
        ? tokens.statusErrorFg
        : tokens.textPrimary;

    return FluentTooltip(
      message: widget.tooltip,
      child: Semantics(
        container: true,
        button: true,
        label: widget.tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.basic,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            onTap: widget.onPressed,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: bg,
                borderRadius: FluentRadius.mdBorder,
              ),
              child: SizedBox(
                width: 34,
                height: 28,
                child: Icon(widget.icon, size: 13, color: fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
