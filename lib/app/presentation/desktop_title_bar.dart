import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';

import '../../shared/fluent/fluent.dart';
import '../application/app_update.dart';
import 'app_update_menu_button.dart';

const Color _kTransparent = Color(0x00000000);

/// 无 logo 标题栏（纯 Fluent 2，支持 Win11 22H2+ 真系统 Mica 透出）。
class DesktopTitleBar extends StatefulWidget {
  const DesktopTitleBar({
    super.key,
    required this.navigationExpanded,
    required this.onMenu,
    this.updateController,
    this.onExitForUpdate,
  });

  final bool navigationExpanded;
  final VoidCallback onMenu;
  final AppUpdateController? updateController;
  final Future<void> Function()? onExitForUpdate;

  @override
  State<DesktopTitleBar> createState() => _DesktopTitleBarState();
}

class _DesktopTitleBarState extends State<DesktopTitleBar> with WindowListener {
  bool _maximized = false;
  bool get _desktop =>
      !kIsWeb &&
      {
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      }.contains(defaultTargetPlatform);

  @override
  void initState() {
    super.initState();
    if (_desktop) windowManager.addListener(this);
  }

  @override
  void dispose() {
    if (_desktop) windowManager.removeListener(this);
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
    final fluent = context.fluent;
    final tokens = fluent.tokens;
    final appTheme = FluentThemeScope.maybeOf(context);
    return SizedBox(
      height: 40,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fluent.micaActive ? _kTransparent : tokens.bgSidebar,
          border: fluent.micaActive
              ? null
              : Border(bottom: BorderSide(color: tokens.borderSubtle)),
        ),
        child: Padding(
          padding: fluent.micaActive
              ? EdgeInsets.zero
              : const EdgeInsets.only(bottom: 1),
          child: Row(
        children: [
          const SizedBox(width: 8),
          FluentButton.icon(
            icon: FluentAppIcons.menu,
            tooltip: widget.navigationExpanded ? '收起导航' : '展开导航',
            onPressed: widget.onMenu,
          ),
          if (widget.updateController case final updateController?) ...[
            const SizedBox(width: 4),
            AppUpdateMenuButton(
              controller: updateController,
              onExit: widget.onExitForUpdate ?? () async {},
            ),
          ],
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: _desktop
                  ? (_) => windowManager.startDragging()
                  : null,
              onDoubleTap: _desktop ? _toggleMaximize : null,
              child: const SizedBox.expand(),
            ),
          ),
          if (appTheme != null)
            FluentMenuButton<String>(
              key: const ValueKey('app-theme-button'),
              alignEnd: true,
              minWidth: 188,
              tooltip:
                  '外观：${appTheme.activeTheme.name}（${appTheme.modeLabel}）',
              icon: FluentAppIcons.theme,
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
            ),
          if (_desktop && appTheme != null)
            Container(
              key: const ValueKey('title-bar-window-divider'),
              width: 1,
              height: 18,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              color: tokens.borderSubtle,
            ),
          if (_desktop) ...[
            _WindowCaptionButton(
              tooltip: '最小化',
              icon: FluentAppIcons.windowMinimize,
              onPressed: () => windowManager.minimize(),
            ),
            _WindowCaptionButton(
              tooltip: _maximized ? '还原' : '最大化',
              icon: _maximized
                  ? FluentAppIcons.windowRestore
                  : FluentAppIcons.windowMaximize,
              onPressed: _toggleMaximize,
            ),
            _WindowCaptionButton(
              tooltip: '关闭',
              icon: FluentAppIcons.close,
              isClose: true,
              onPressed: () => windowManager.close(),
            ),
          ],
          ],
        ),
        ),
      ),
    );
  }
}

class _WindowCaptionButton extends StatefulWidget {
  const _WindowCaptionButton({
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
  State<_WindowCaptionButton> createState() => _WindowCaptionButtonState();
}

class _WindowCaptionButtonState extends State<_WindowCaptionButton> {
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
            child: ColoredBox(
              color: bg,
              child: SizedBox(
                width: 44,
                height: 40,
                child: Icon(widget.icon, size: 14, color: fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
