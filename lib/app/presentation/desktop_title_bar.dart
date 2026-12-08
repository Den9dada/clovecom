import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../application/app_update.dart';
import '../../shared/design_system/desktop_theme.dart';
import '../../shared/design_system/theme/app_theme_controller.dart';
import '../../shared/design_system/widgets/ds_toast.dart';
import 'app_update_dialog.dart';

/// 无 logo 标题栏：菜单与窗口按钮独立于拖动区域。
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
  final _themeMenu = MenuController();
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

  Widget _windowButton(
    BuildContext context,
    String tooltip,
    IconData icon,
    VoidCallback onPressed, {
    bool close = false,
  }) {
    final tokens = context.tokens;
    return SizedBox(
      width: 44,
      height: 40,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 16),
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => close && states.contains(WidgetState.hovered)
                ? tokens.statusError
                : null,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => close && states.contains(WidgetState.hovered)
                ? tokens.accentFg
                : null,
          ),
        ),
      ),
    );
  }

  static const _themeJsonTypeGroup = XTypeGroup(
    label: 'Winc 主题配置 (JSON)',
    extensions: ['json'],
  );

  Future<void> _importCustomTheme(AppThemeController appTheme) async {
    try {
      final picked = await openFile(
        acceptedTypeGroups: const [_themeJsonTypeGroup],
      );
      if (picked == null) return;
      final result = await appTheme.importCustomThemeFile(File(picked.path));
      if (!mounted) return;
      if (result.warnings.isNotEmpty) {
        showDsToast(
          '已导入主题「${result.theme.name}」（${result.warnings.length} 项字段告警）',
          kind: DsToastKind.warning,
        );
      } else {
        showDsToast('已导入并应用主题「${result.theme.name}」', kind: DsToastKind.success);
      }
    } catch (error) {
      if (!mounted) return;
      showDsToast('导入主题失败：$error', kind: DsToastKind.error);
    }
  }

  Future<void> _exportThemeTemplate(AppThemeController appTheme) async {
    try {
      final active = appTheme.activeTheme;
      final location = await getSaveLocation(
        suggestedName: '${active.id}-custom.json',
        acceptedTypeGroups: const [_themeJsonTypeGroup],
      );
      if (location == null) return;
      await appTheme.exportThemeTemplate(File(location.path), theme: active);
      if (!mounted) return;
      showDsToast('已导出主题模板「${active.name}」', kind: DsToastKind.success);
    } catch (error) {
      if (!mounted) return;
      showDsToast('导出主题模板失败：$error', kind: DsToastKind.error);
    }
  }

  Future<void> _openThemesDirectory(AppThemeController appTheme) async {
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
      showDsToast('打开主题目录失败：$error', kind: DsToastKind.error);
    }
  }

  Future<void> _reloadCustomThemes(AppThemeController appTheme) async {
    final warnings = await appTheme.reloadCustomThemes();
    if (!mounted) return;
    if (warnings.isNotEmpty) {
      showDsToast(
        '主题已刷新，但有 ${warnings.length} 项告警：${warnings.first}',
        kind: DsToastKind.warning,
      );
    } else {
      showDsToast('自定义主题列表已刷新', kind: DsToastKind.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final appTheme = AppThemeScope.maybeOf(context);
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 8),
          IconButton(
            tooltip: widget.navigationExpanded ? '收起导航' : '展开导航',
            icon: const Icon(Icons.menu, size: 17),
            onPressed: widget.onMenu,
          ),
          if (widget.updateController case final updateController?) ...[
            IconButton(
              key: const ValueKey('app-update-check-button'),
              tooltip: '检查更新',
              icon: const Icon(Icons.system_update_alt, size: 17),
              onPressed: () => showAppUpdateDialog(
                context,
                controller: updateController,
                onExitForUpdate: widget.onExitForUpdate,
              ),
            ),
            AppUpdateButton(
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
            MenuAnchor(
              controller: _themeMenu,
              style: const MenuStyle(
                padding: WidgetStatePropertyAll(EdgeInsets.all(4)),
              ),
              menuChildren: buildThemeMenuChildren(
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
              child: IconButton(
                key: const ValueKey('app-theme-button'),
                tooltip:
                    '外观：${appTheme.activeTheme.name}（${appTheme.modeLabel}）',
                icon: const Icon(Icons.palette_outlined, size: 17),
                onPressed: () {
                  if (_themeMenu.isOpen) {
                    _themeMenu.close();
                  } else {
                    _themeMenu.open();
                  }
                },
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
            _windowButton(
              context,
              '最小化',
              Icons.horizontal_rule,
              () => windowManager.minimize(),
            ),
            _windowButton(
              context,
              _maximized ? '还原' : '最大化',
              _maximized ? Icons.filter_none : Icons.crop_square,
              _toggleMaximize,
            ),
            _windowButton(
              context,
              '关闭',
              Icons.close,
              () => windowManager.close(),
              close: true,
            ),
          ],
        ],
      ),
    );
  }
}
