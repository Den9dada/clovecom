import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../../shared/fluent/fluent.dart';
import '../../shared/workbench/page_module_host.dart';
import '../../shared/workbench/page_module_id.dart';
import '../../shared/workbench/status_bar_service.dart';
import '../../shared/workbench/window_chrome_insets.dart';
import '../application/app_update.dart';
import 'app_module_registry.dart';
import 'desktop_title_bar.dart';

const double _kWindowInset = 3;
const double _kPaneGap = 4;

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

    final workspacePane = DecoratedBox(
      key: const ValueKey('home-content'),
      decoration: BoxDecoration(
        color: tokens.bgPanel,
        borderRadius: FluentRadius.shellBorder,
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: ClipRRect(
          borderRadius: const BorderRadius.all(
            Radius.circular(FluentRadius.shell - 1),
          ),
          clipBehavior: Clip.antiAlias,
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
                      padding: const EdgeInsets.only(left: 6),
                      child: Center(
                        child: FluentButton.icon(
                          key: const ValueKey('sidebar-expand-button'),
                          icon: FluentAppIcons.menu,
                          tooltip: '展开导航',
                          onPressed: _toggleNavigation,
                        ),
                      ),
                    ),
                  ),
                // 方案 A：右上角内嵌胶囊窗口控制三键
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
        ),
      ),
    );

    final frameColor = micaActive
        ? tokens.micaChromeSurface(true)
        : tokens.bgCanvas;

    final content = ColoredBox(
      color: frameColor,
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                _kWindowInset,
                _kWindowInset,
                _kWindowInset,
                0,
              ),
              child: Row(
                children: [
                  if (_navigationExpanded) ...[
                    ValueListenableBuilder<double>(
                      valueListenable: _navigationWidth,
                      builder: (context, width, _) => _ModuleNavigation(
                        key: const ValueKey('home-navigation'),
                        width: width,
                        activeModule: _activeModule,
                        onSelected: _selectModule,
                        onCollapse: _toggleNavigation,
                        updateController: widget.updateController,
                        onExitForUpdate: widget.onExitForUpdate,
                      ),
                    ),
                    _NavigationResizeGap(
                      onResize: _resizeNavigation,
                      onResizeEnd: _endNavigationResize,
                      onResetWidth: _resetNavigationWidth,
                    ),
                  ],
                  Expanded(child: workspacePane),
                ],
              ),
            ),
          ),
          _StatusBarWidget(moduleId: _activeModule),
        ],
      ),
    );

    if (!_isWindows10Desktop) return content;
    return ValueListenableBuilder<({bool maximized, bool focused})>(
      valueListenable: _win10WindowState,
      child: content,
      builder: (context, winState, child) {
        final t = context.tokens;
        return DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: winState.maximized
              ? const BoxDecoration()
              : BoxDecoration(
                  border: Border.all(
                    color: winState.focused ? t.borderDefault : t.borderSubtle,
                    width: 1,
                  ),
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
    this.updateController,
    this.onExitForUpdate,
  });

  final double width;
  final PageModuleId activeModule;
  final ValueChanged<PageModuleId> onSelected;
  final VoidCallback onCollapse;
  final AppUpdateController? updateController;
  final Future<void> Function()? onExitForUpdate;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final children = <Widget>[];
    String? previousGroup;
    for (final module in AppModuleRegistry.modules) {
      if (previousGroup != module.group) {
        children.add(
          Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              previousGroup == null ? 10 : 16,
              12,
              6,
            ),
            child: Text(
              module.group,
              style: fluentText(
                size: FluentFontSizes.sectionLabel,
                weight: FontWeight.w600,
                letterSpacing: 0.6,
                color: tokens.textMuted,
              ),
            ),
          ),
        );
      }
      previousGroup = module.group;
      final selected = module.id == activeModule;
      children.add(
        FluentListItem(
          key: ValueKey('navigate-${module.id.name}'),
          selected: selected,
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          onTap: () => onSelected(module.id),
          child: Row(
            children: [
              Icon(
                selected ? module.activeIcon : module.icon,
                size: 17,
                color: selected ? tokens.accentPrimary : tokens.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  module.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: fluentText(
                    size: FluentFontSizes.bodyMd,
                    weight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.bgPanel,
          borderRadius: FluentRadius.shellBorder,
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: ClipRRect(
            borderRadius: const BorderRadius.all(
              Radius.circular(FluentRadius.shell - 1),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                DesktopSidebarHeader(
                  onCollapse: onCollapse,
                  updateController: updateController,
                  onExitForUpdate: onExitForUpdate,
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 8),
                    children: children,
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

class _NavigationResizeGap extends StatelessWidget {
  const _NavigationResizeGap({
    required this.onResize,
    required this.onResizeEnd,
    required this.onResetWidth,
  });

  final ValueChanged<double> onResize;
  final VoidCallback onResizeEnd;
  final VoidCallback onResetWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _kPaneGap,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeLeftRight,
        child: Semantics(
          container: true,
          label: '调整导航栏宽度，双击复位',
          onTap: onResetWidth,
          child: GestureDetector(
            key: const ValueKey('navigation-resize'),
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onDoubleTap: onResetWidth,
            onHorizontalDragUpdate: (event) => onResize(event.delta.dx),
            onHorizontalDragEnd: (_) => onResizeEnd(),
            onHorizontalDragCancel: onResizeEnd,
          ),
        ),
      ),
    );
  }
}

/// 状态栏 — 落在壳层底色上，右侧承载外观主题切换入口。
class _StatusBarWidget extends StatefulWidget {
  const _StatusBarWidget({required this.moduleId});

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

    return SizedBox(
      height: 24,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: FluentSpacing.s8),
        child: Row(
          children: [
            if (info.icon != null) ...[
              Icon(
                info.icon,
                size: 14,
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
            const AppThemeMenuButton(),
          ],
        ),
      ),
    );
  }
}
