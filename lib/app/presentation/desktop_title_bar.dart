import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import '../../shared/fluent/fluent.dart';
import '../../shared/workbench/window_chrome_insets.dart';
import '../application/app_update.dart';
import 'app_update_menu_button.dart';

const Color _kTransparent = Color(0x00000000);

/// 方案 A 顶栏高度（供左侧边栏头部、右侧主卡片顶栏与窗口控制区对齐）。
const double kDesktopChromeTopBarHeight = 40;

/// 左侧边栏折叠后，右侧主卡片左上角单个折叠按键预留宽度。
const double kCollapsedSidebarToggleInset = 40;

/// 方案 A 右上角内嵌胶囊窗口三键总宽（3×34 + 2×2 + 右边距 6 + 左侧呼吸间距 4）。
const double kDesktopCaptionButtonsInset = 116;

/// 左侧边栏顶部融合区：承载原窗口标题栏左侧的「收起导航」与「更新」按键及窗口拖拽区。
class DesktopSidebarHeader extends StatelessWidget {
  const DesktopSidebarHeader({
    super.key,
    required this.onCollapse,
    this.updateController,
    this.onExitForUpdate,
  });

  final VoidCallback onCollapse;
  final AppUpdateController? updateController;
  final Future<void> Function()? onExitForUpdate;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      height: kDesktopChromeTopBarHeight,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 1),
          child: Row(
            children: [
              const SizedBox(width: 6),
              FluentButton.icon(
                key: const ValueKey('sidebar-collapse-button'),
                icon: FluentAppIcons.menu,
                tooltip: '收起导航',
                onPressed: onCollapse,
              ),
              if (updateController case final controller?) ...[
                const SizedBox(width: 4),
                AppUpdateMenuButton(
                  controller: controller,
                  onExit: onExitForUpdate ?? () async {},
                ),
              ],
              const Expanded(child: WindowDragArea()),
            ],
          ),
        ),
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
        padding: const EdgeInsets.only(left: 4, right: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _WindowCaptionPillButton(
              tooltip: '最小化',
              icon: FluentAppIcons.windowMinimize,
              onPressed: () => windowManager.minimize(),
            ),
            const SizedBox(width: 2),
            _WindowCaptionPillButton(
              tooltip: _maximized ? '还原' : '最大化',
              icon: _maximized
                  ? FluentAppIcons.windowRestore
                  : FluentAppIcons.windowMaximize,
              onPressed: _toggleMaximize,
            ),
            const SizedBox(width: 2),
            _WindowCaptionPillButton(
              tooltip: '关闭',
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

/// 右下角状态栏外观主题菜单按钮（完整保留 Winc 主题与自定义 JSON 主题功能）。
class AppThemeMenuButton extends StatefulWidget {
  const AppThemeMenuButton({super.key});

  @override
  State<AppThemeMenuButton> createState() => _AppThemeMenuButtonState();
}

class _AppThemeMenuButtonState extends State<AppThemeMenuButton> {
  static const _themeJsonTypeGroup = XTypeGroup(
    label: 'Winc 主题配置 (JSON)',
    extensions: ['json'],
  );

  Future<void> _importCustomTheme(FluentThemeController appTheme) async {
    try {
      final picked = await openFile(
        acceptedTypeGroups: const [_themeJsonTypeGroup],
      );
      if (picked == null) return;
      final result = await appTheme.importCustomThemeFile(File(picked.path));
      if (!mounted) return;
      if (result.warnings.isNotEmpty) {
        showFluentToast(
          '已导入主题「${result.theme.name}」（${result.warnings.length} 项字段告警）',
          kind: FluentToastKind.warning,
        );
      } else {
        showFluentToast(
          '已导入并应用主题「${result.theme.name}」',
          kind: FluentToastKind.success,
        );
      }
    } catch (error) {
      if (!mounted) return;
      showFluentToast('导入主题失败：$error', kind: FluentToastKind.error);
    }
  }

  Future<void> _exportThemeTemplate(FluentThemeController appTheme) async {
    try {
      final active = appTheme.activeTheme;
      final location = await getSaveLocation(
        suggestedName: '${active.id}-custom.json',
        acceptedTypeGroups: const [_themeJsonTypeGroup],
      );
      if (location == null) return;
      await appTheme.exportThemeTemplate(File(location.path), theme: active);
      if (!mounted) return;
      showFluentToast(
        '已导出主题模板「${active.name}」',
        kind: FluentToastKind.success,
      );
    } catch (error) {
      if (!mounted) return;
      showFluentToast('导出主题模板失败：$error', kind: FluentToastKind.error);
    }
  }

  Future<void> _openThemesDirectory(FluentThemeController appTheme) async {
    try {
      final dir = await appTheme.ensureThemesDirectory();
      if (Platform.isWindows) {
        await Process.start('explorer', [dir.path]);
      } else if (Platform.isMacOS) {
        await Process.start('open', [dir.path]);
      } else if (Platform.isLinux) {
        await Process.start('xdg-open', [dir.path]);
      }
    } catch (error) {
      if (!mounted) return;
      showFluentToast('打开主题目录失败：$error', kind: FluentToastKind.error);
    }
  }

  Future<void> _reloadCustomThemes(FluentThemeController appTheme) async {
    final warnings = await appTheme.reloadCustomThemes();
    if (!mounted) return;
    if (warnings.isNotEmpty) {
      showFluentToast(
        '主题已刷新，但有 ${warnings.length} 项告警：${warnings.first}',
        kind: FluentToastKind.warning,
      );
    } else {
      showFluentToast('自定义主题列表已刷新', kind: FluentToastKind.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appTheme = FluentThemeScope.maybeOf(context);
    if (appTheme == null) return const SizedBox.shrink();
    final tokens = context.tokens;
    return FluentMenuButton<String>(
      key: const ValueKey('app-theme-button'),
      alignEnd: true,
      minWidth: 188,
      tooltip: '外观：${appTheme.activeTheme.name}（${appTheme.modeLabel}）',
      entriesBuilder: () => buildFluentThemeMenuEntries(
        mode: appTheme.mode,
        lightThemeId: appTheme.lightTheme.id,
        darkThemeId: appTheme.darkTheme.id,
        lightThemes: appTheme.themesForBrightness(dark: false),
        darkThemes: appTheme.themesForBrightness(dark: true),
        onModeChanged: appTheme.setMode,
        onLightThemeChanged: appTheme.setLightTheme,
        onDarkThemeChanged: appTheme.setDarkTheme,
        onImportTheme: () => _importCustomTheme(appTheme),
        onExportTemplate: () => _exportThemeTemplate(appTheme),
        onOpenThemesDir: () => _openThemesDirectory(appTheme),
        onReloadThemes: () => _reloadCustomThemes(appTheme),
      ),
      child: SizedBox(
        height: 22,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                FluentAppIcons.theme,
                size: 13,
                color: tokens.textSecondary,
              ),
              const SizedBox(width: 5),
              Text(
                appTheme.activeTheme.name,
                style: fluentText(
                  size: FluentFontSizes.bodySm,
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ),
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
        ? tokens.accentFg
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
