import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../shared/design_system/desktop_theme.dart';
import '../../shared/design_system/theme/traework_theme.dart';
import '../../shared/design_system/widgets/ds_widgets.dart';
import '../../shared/workbench/status_bar_service.dart';
import '../application/app_update.dart';
import '../../shared/workbench/page_module_id.dart';
import '../../shared/design_system/layout/responsive.dart';
import 'desktop_title_bar.dart';
import 'app_module_registry.dart';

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

class _HomeViewState extends State<HomeView> {
  PageModuleId _activeModule = PageModuleId.communication;
  bool _navigationExpanded = true;
  static const _modules = AppModuleRegistry.modules;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_handleModuleShortcut);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_handleModuleShortcut);
    super.dispose();
  }

  KeyEventResult _handleModuleShortcut(KeyEvent event) {
    for (final module in _modules) {
      if (module.shortcut.accepts(event, HardwareKeyboard.instance)) {
        // 模态页面打开时，保留对话框的按键行为。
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          DesktopTitleBar(
            navigationExpanded: _navigationExpanded,
            onMenu: () =>
                setState(() => _navigationExpanded = !_navigationExpanded),
            updateController: widget.updateController,
            onExitForUpdate: widget.onExitForUpdate,
          ),
          Expanded(
            child: Row(
              children: [
                if (_navigationExpanded)
                  _ModuleNavigation(
                    activeModule: _activeModule,
                    onSelected: _selectModule,
                  ),
                Expanded(
                  key: const ValueKey('home-content'),
                  child: IndexedStack(
                    index: _modules.indexWhere(
                      (module) => module.id == _activeModule,
                    ),
                    children: [
                      for (final module in _modules)
                        TickerMode(
                          key: ValueKey(module.id),
                          enabled: module.id == _activeModule,
                          child: ExcludeFocus(
                            excluding: module.id != _activeModule,
                            child: Builder(builder: module.builder),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _StatusBarWidget(moduleId: _activeModule),
        ],
      ),
    );
  }
}

class _ModuleNavigation extends StatelessWidget {
  const _ModuleNavigation({
    required this.activeModule,
    required this.onSelected,
  });

  final PageModuleId activeModule;
  final ValueChanged<PageModuleId> onSelected;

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
              18,
              previousGroup == null ? 14 : 18,
              12,
              6,
            ),
            child: Text(
              module.group,
              style: TextStyle(
                fontSize: TraeWorkFontSizes.sectionLabel,
                fontWeight: FontWeight.w600,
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
        DsListItem(
          key: ValueKey('navigate-${module.id.name}'),
          selected: selected,
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          onTap: () => onSelected(module.id),
          child: Row(
            children: [
              Icon(
                module.icon,
                size: 17,
                color: selected ? tokens.accentPrimary : tokens.textSecondary,
              ),
              const SizedBox(width: 10),
              Text(
                module.title,
                style: TextStyle(
                  fontSize: TraeWorkFontSizes.bodyMd,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? tokens.accentPrimary : tokens.textPrimary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      width: AppWindowMetrics.navWidth,
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(right: BorderSide(color: tokens.borderSubtle)),
      ),
      child: ListView(padding: EdgeInsets.zero, children: children),
    );
  }
}

/// 状态栏 — StatefulWidget 自行管理对 [StatusBarService.version] 的监听，
/// 确保监听器生命周期不依赖外层重建频率。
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
    // 页模块可能在构建时产生状态，延后刷新同级的状态栏。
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
    final info = _statusBar?.statusFor(widget.moduleId) ?? StatusBarInfo.empty;
    final tokens = context.tokens;

    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(top: BorderSide(color: tokens.borderSubtle, width: 1)),
      ),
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
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: info.color ?? tokens.textSecondary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
