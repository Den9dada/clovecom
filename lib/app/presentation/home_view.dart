import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../../shared/fluent/fluent.dart';
import '../../shared/l10n/l10n.dart';
import '../../shared/workbench/page_module_host.dart';
import '../../shared/workbench/page_module_id.dart';
import '../../shared/workbench/rectangular_border_painter.dart';
import '../../shared/workbench/status_bar_service.dart';
import '../../shared/workbench/window_chrome_insets.dart';
import '../../shared/workbench/workspace_surface.dart';
import '../application/app_update.dart';
import 'app_module_registry.dart';
import 'app_settings_dialog.dart';
import 'desktop_title_bar.dart';

// 全高无框分栏（Full-Height Split View）无需外层缝隙，仅以 1px hairline 分隔侧栏与主工作区。

class HomeView extends StatefulWidget {
  const HomeView({
    super.key,
    this.updateController,
    this.onExitForUpdate,
  });

  final AppUpdateController? updateController;
  final Future<void> Function()? onExitForUpdate;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> with WindowListener {
  PageModuleId _activeModule = PageModuleId.communication;
  bool _navigationExpanded = true;
  final ValueNotifier<double> _navigationWidth = ValueNotifier(
    AppWindowMetrics.navWidth,
  );
  double? _navigationDragWidth;
  final ValueNotifier<({bool maximized, bool focused})> _win10WindowState =
      ValueNotifier((maximized: false, focused: true));
  static const _modules = AppModuleRegistry.modules;

  static final bool _isWindows10Desktop = (() {
    if (kIsWeb || !Platform.isWindows) return false;
    final match = RegExp(
      r'Build\s+(\d+)',
    ).firstMatch(Platform.operatingSystemVersion);
    final build = int.tryParse(match?.group(1) ?? '');
    return build != null && build < 22000;
  })();

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_handleModuleShortcut);
    if (_isWindows10Desktop) {
      windowManager.addListener(this);
      _syncWin10MaximizedState();
    }
  }

  Future<void> _syncWin10MaximizedState() async {
    try {
      final maximized = await windowManager.isMaximized();
      if (!mounted) return;
      final current = _win10WindowState.value;
      if (current.maximized != maximized) {
        _win10WindowState.value = (
          maximized: maximized,
          focused: current.focused,
        );
      }
    } catch (_) {
      // Widget 测试环境无原生 window_manager 通道时忽略。
    }
  }

  @override
  void dispose() {
    if (_isWindows10Desktop) {
      windowManager.removeListener(this);
    }
    _navigationWidth.dispose();
    _win10WindowState.dispose();
    FocusManager.instance.removeEarlyKeyEventHandler(_handleModuleShortcut);
    super.dispose();
  }

  @override
  void onWindowMaximize() {
    final current = _win10WindowState.value;
    _win10WindowState.value = (maximized: true, focused: current.focused);
  }

  @override
  void onWindowUnmaximize() {
    final current = _win10WindowState.value;
    _win10WindowState.value = (maximized: false, focused: current.focused);
  }

  @override
  void onWindowFocus() {
    final current = _win10WindowState.value;
    _win10WindowState.value = (maximized: current.maximized, focused: true);
  }

  @override
  void onWindowBlur() {
    final current = _win10WindowState.value;
    _win10WindowState.value = (maximized: current.maximized, focused: false);
  }

  KeyEventResult _handleModuleShortcut(KeyEvent event) {
    for (final module in _modules) {
      if (module.shortcut.accepts(event, HardwareKeyboard.instance)) {
        if (ModalRoute.of(context)?.isCurrent == false) {
          return KeyEventResult.ignored;
        }
        _selectModule(module.id);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  void _selectModule(PageModuleId id) {
    if (_activeModule != id) setState(() => _activeModule = id);
  }

  void _toggleNavigation() {
    setState(() => _navigationExpanded = !_navigationExpanded);
  }

  void _resizeNavigation(double delta) {
    final nextRaw =
        ((_navigationDragWidth ?? _navigationWidth.value) + delta).clamp(
          double.negativeInfinity,
          AppWindowMetrics.navMaxWidth,
        );
    if (nextRaw <=
        AppWindowMetrics.navMinWidth - AppWindowMetrics.navCollapseOvershoot) {
      setState(() {
        _navigationExpanded = false;
        _navigationDragWidth = null;
      });
      return;
    }
    _navigationDragWidth = nextRaw;
    final clamped = nextRaw.clamp(
      AppWindowMetrics.navMinWidth,
      AppWindowMetrics.navMaxWidth,
    );
    if (clamped != _navigationWidth.value) {
      _navigationWidth.value = clamped;
    }
  }

  void _endNavigationResize() {
    _navigationDragWidth = null;
  }

  void _resetNavigationWidth() {
    _navigationDragWidth = null;
    _navigationWidth.value = AppWindowMetrics.navWidth;
  }

  @override
  Widget build(BuildContext context) {
    final fluent = context.fluent;
    final tokens = fluent.tokens;
    final micaActive = fluent.micaActive;
    final isDesktop = WindowDragArea.isDesktop;

    final chromeInsets = WindowChromeInsetsData(
      topBarHeight: kDesktopChromeTopBarHeight,
      leadingInset: _navigationExpanded ? 0 : kCollapsedSidebarToggleInset,
      trailingInset: isDesktop ? kDesktopCaptionButtonsInset : 0,
    );

    final sidebarSurface = micaActive
        ? tokens.micaChromeSurface(true)
        : tokens.bgSidebar;
    // 让 Impeller 直接以整窗工作区底色清屏，仅给周边区域补色。
    // Mica 等半透明主题仍先铺侧栏底色，避免遮住系统材质。
    final panelAsBase = sidebarSurface.a == 1 && tokens.bgPanel.a == 1;
    final chromeColor = panelAsBase ? sidebarSurface : const Color(0x00000000);
    final workspacePane = WorkspaceSurface(
      key: const ValueKey('home-content'),
      color: tokens.bgPanel,
      paintedByWindow: panelAsBase,
      child: WindowChromeInsets(
        data: chromeInsets,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: PageModuleHost(
                activeIndex: _modules.indexWhere(
                  (module) => module.id == _activeModule,
                ),
                itemCount: _modules.length,
                itemKeyBuilder: (index) => ValueKey(_modules[index].id),
                retentionPolicyBuilder: (index) =>
                    _modules[index].id == PageModuleId.communication
                    ? PageRetentionPolicy.alwaysMounted
                    : PageRetentionPolicy.keepAliveAfterFirstVisit,
                itemBuilder: (context, index) =>
                    _modules[index].builder(context),
              ),
            ),
            // 左侧边栏折叠后，仅在右侧内容区左上角显示单个折叠/展开按键
            if (!_navigationExpanded)
              Positioned(
                top: 0,
                left: 0,
                height: kDesktopChromeTopBarHeight,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Center(
                    child: FluentButton.icon(
                      key: const ValueKey('sidebar-expand-button'),
                      icon: FluentAppIcons.menu,
                      tooltip: context.l10n.windowExpandNav,
                      onPressed: _toggleNavigation,
                    ),
                  ),
                ),
              ),
            // 右上角内嵌窗口控制三键（尊重 Windows 桌面习惯）
            if (isDesktop)
              const Positioned(
                top: 0,
                right: 0,
                height: kDesktopChromeTopBarHeight,
                child: DesktopWindowCaptionButtons(),
              ),
          ],
        ),
      ),
    );

    final content = ColoredBox(
      color: panelAsBase ? tokens.bgPanel : sidebarSurface,
      isAntiAlias: false,
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                if (_navigationExpanded)
                  ColoredBox(
                    color: chromeColor,
                    isAntiAlias: false,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ValueListenableBuilder<double>(
                          valueListenable: _navigationWidth,
                          builder: (context, width, _) => _ModuleNavigation(
                            key: const ValueKey('home-navigation'),
                            width: width,
                            activeModule: _activeModule,
                            onSelected: _selectModule,
                            onCollapse: _toggleNavigation,
                          ),
                        ),
                        _NavigationResizeGap(
                          onResize: _resizeNavigation,
                          onResizeEnd: _endNavigationResize,
                          onResetWidth: _resetNavigationWidth,
                        ),
                      ],
                    ),
                  ),
                Expanded(child: workspacePane),
              ],
            ),
          ),
          ColoredBox(
            color: chromeColor,
            isAntiAlias: false,
            child: _StatusBarWidget(
              moduleId: _activeModule,
              updateController: widget.updateController,
              onExitForUpdate: widget.onExitForUpdate,
            ),
          ),
        ],
      ),
    );

    if (!_isWindows10Desktop) return content;
    return ValueListenableBuilder<({bool maximized, bool focused})>(
      valueListenable: _win10WindowState,
      child: content,
      builder: (context, winState, child) {
        final t = context.tokens;
        return CustomPaint(
          foregroundPainter: winState.maximized
              ? null
              : RectangularBorderPainter(
                  color: winState.focused ? t.borderDefault : t.borderSubtle,
                ),
          child: child,
        );
      },
    );
  }
}

class _ModuleNavigation extends StatelessWidget {
  const _ModuleNavigation({
    super.key,
    required this.width,
    required this.activeModule,
    required this.onSelected,
    required this.onCollapse,
  });

  final double width;
  final PageModuleId activeModule;
  final ValueChanged<PageModuleId> onSelected;
  final VoidCallback onCollapse;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    final showShortcut = width >= 176;
    final children = <Widget>[];
    String? previousGroup;
    for (var i = 0; i < AppModuleRegistry.modules.length; i++) {
      final module = AppModuleRegistry.modules[i];
      final group = module.group(l10n);
      if (previousGroup != group) {
        children.add(
          Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              previousGroup == null ? 6 : 16,
              12,
              6,
            ),
            child: Text(
              group,
              style: fluentText(
                size: FluentFontSizes.sectionLabel,
                weight: FontWeight.w600,
                letterSpacing: 0.5,
                color: tokens.textMuted,
              ),
            ),
          ),
        );
      }
      previousGroup = group;
      final selected = module.id == activeModule;
      children.add(
        FluentListItem(
          key: ValueKey('navigate-${module.id.name}'),
          selected: selected,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
          onTap: () => onSelected(module.id),
          child: Row(
            children: [
              Icon(
                selected ? module.activeIcon : module.icon,
                size: 16,
                color: selected ? tokens.accentPrimary : tokens.textSecondary,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  module.title(l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: fluentText(
                    size: FluentFontSizes.bodyMd,
                    weight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected ? tokens.accentPrimary : tokens.textPrimary,
                  ),
                ),
              ),
              if (showShortcut) ...[
                const SizedBox(width: 6),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: selected
                        ? tokens.accentPrimary.withValues(alpha: 0.12)
                        : tokens.bgHover,
                    borderRadius: FluentRadius.smBorder,
                    border: Border.all(
                      color: selected
                          ? tokens.accentPrimary.withValues(alpha: 0.20)
                          : tokens.borderSubtle,
                      width: 0.5,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    child: Text(
                      'Ctrl ${i + 1}',
                      style: fluentMono(
                        size: FluentFontSizes.bodyXs,
                        color: selected
                            ? tokens.accentPrimary
                            : tokens.textMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return SizedBox(
      width: width,
      child: Column(
        children: [
          DesktopSidebarHeader(onCollapse: onCollapse),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 8),
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavigationResizeGap extends StatefulWidget {
  const _NavigationResizeGap({
    required this.onResize,
    required this.onResizeEnd,
    required this.onResetWidth,
  });

  final ValueChanged<double> onResize;
  final VoidCallback onResizeEnd;
  final VoidCallback onResetWidth;

  @override
  State<_NavigationResizeGap> createState() => _NavigationResizeGapState();
}

class _NavigationResizeGapState extends State<_NavigationResizeGap> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final active = _hovered || _dragging;
    return SizedBox(
      width: 5,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeLeftRight,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Semantics(
          container: true,
          label: context.l10n.windowResizeNavSemantics,
          onTap: widget.onResetWidth,
          child: GestureDetector(
            key: const ValueKey('navigation-resize'),
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onDoubleTap: widget.onResetWidth,
            onHorizontalDragStart: (_) => setState(() => _dragging = true),
            onHorizontalDragUpdate: (event) => widget.onResize(event.delta.dx),
            onHorizontalDragEnd: (_) {
              setState(() => _dragging = false);
              widget.onResizeEnd();
            },
            onHorizontalDragCancel: () {
              setState(() => _dragging = false);
              widget.onResizeEnd();
            },
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: active ? 2 : 1,
                color: active ? tokens.accentPrimary : tokens.borderSubtle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 状态栏 — 落在壳层底色上，右侧承载应用设置入口。
class _StatusBarWidget extends StatefulWidget {
  const _StatusBarWidget({
    required this.moduleId,
    this.updateController,
    this.onExitForUpdate,
  });

  final AppUpdateController? updateController;
  final Future<void> Function()? onExitForUpdate;

  final PageModuleId moduleId;

  @override
  State<_StatusBarWidget> createState() => _StatusBarWidgetState();
}

class _StatusBarWidgetState extends State<_StatusBarWidget> {
  bool _refreshScheduled = false;
  StatusBarService? _statusBar;

  void _onVersionChanged() {
    if (!mounted || _refreshScheduled) return;
    final scheduler = SchedulerBinding.instance;
    if (scheduler.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      setState(() {});
      return;
    }
    _refreshScheduled = true;
    scheduler.addPostFrameCallback((_) {
      _refreshScheduled = false;
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final statusBar = context.watch<StatusBarService?>();
    if (identical(_statusBar, statusBar)) return;
    _statusBar?.version.removeListener(_onVersionChanged);
    _statusBar = statusBar;
    _statusBar?.version.addListener(_onVersionChanged);
  }

  @override
  void dispose() {
    _statusBar?.version.removeListener(_onVersionChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final info = _statusBar?.statusFor(widget.moduleId) ?? StatusBarInfo.empty;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: tokens.borderSubtle)),
      ),
      child: SizedBox(
        height: 26,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: FluentSpacing.s10),
          child: Row(
            children: [
              if (info.icon != null) ...[
                Icon(
                  info.icon,
                  size: 13,
                  color: info.color ?? tokens.textSecondary,
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  info.text,
                  style: context.typography.caption.copyWith(
                    color: info.color ?? tokens.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: FluentSpacing.s8),
              AppSettingsButton(
                updateController: widget.updateController,
                onExitForUpdate: widget.onExitForUpdate,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
