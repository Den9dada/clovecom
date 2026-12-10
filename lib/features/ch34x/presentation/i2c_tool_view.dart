// I2C 工具主页面 — 3 个子 Tab + 公共设备栏
// 架构：仅设备栏监听 ViewModel 变化，3 个 Tab 不随 VM 通知重建

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:desktop_drop/desktop_drop.dart';

import '../../../shared/design_system/desktop_theme.dart';
import '../../../shared/design_system/theme/app_design_tokens.dart';
import '../../../shared/design_system/widgets/ds_widgets.dart';
import '../application/ch341_service_base.dart';
import '../../../shared/workbench/status_bar_service.dart';
import '../../../shared/workbench/page_module_id.dart';
import '../application/i2c_tool_viewmodel.dart';
import 'widgets/i2c_device_bar.dart';
import 'widgets/i2c_register_tab.dart';
import 'widgets/i2c_new_register_tab.dart';
import 'widgets/i2c_transform_tab.dart';

class I2cToolView extends StatefulWidget {
  const I2cToolView({super.key});

  @override
  State<I2cToolView> createState() => _I2cToolViewState();
}

class _I2cToolViewState extends State<I2cToolView>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  int _cur = 0;

  // 缓存 Tab 页面（VM 变化时不重建子 Tab）
  late final _tabs = <Widget>[
    const I2cRegisterTab(),
    const I2cNewRegisterTab(),
    const I2cTransformTab(),
  ];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _tabCtrl.addListener(() {
      if (!_tabCtrl.indexIsChanging) setState(() => _cur = _tabCtrl.index);
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return ChangeNotifierProvider(
      create: (context) => I2cToolViewModel(
        service: context.read<Ch341ServiceFactory?>()?.call(),
      ),
      child: _I2cStatusBinder(
        child: Consumer<I2cToolViewModel>(
          builder: (context, vm, _) {
            return DropTarget(
              onDragEntered: (_) => vm.setDragHint(true),
              onDragExited: (_) => vm.setDragHint(false),
              onDragDone: (detail) {
                vm.setDragHint(false);
                final f = detail.files.firstOrNull;
                if (f != null && f.path.endsWith('.xlsx'))
                  vm.loadExcelFile(f.path);
              },
              child: Stack(
                children: [
                  Scaffold(
                    backgroundColor: cs.surface,
                    body: Column(
                      children: [
                        I2cDeviceBar(viewModel: vm),
                        DsSubTabBar(
                          selectedIndex: _cur,
                          onSelected: (index) {
                            _tabCtrl.animateTo(index);
                            setState(() => _cur = index);
                          },
                          tabs: const [
                            DsSubTabItem(
                              label: 'Register',
                              icon: Icons.table_chart_outlined,
                            ),
                            DsSubTabItem(
                              label: 'New Register',
                              icon: Icons.note_add_outlined,
                            ),
                            DsSubTabItem(
                              label: 'Transform',
                              icon: Icons.swap_horiz,
                            ),
                          ],
                        ),
                        Expanded(
                          child: IndexedStack(index: _cur, children: _tabs),
                        ),
                      ],
                    ),
                  ),
                  if (vm.showDragHint) _dragOverlay(context),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _dragOverlay(BuildContext context) {
    final tokens = context.tokens;
    return Positioned.fill(
      child: IgnorePointer(
        child: Container(
          color: tokens.accentSubtle,
          child: Center(
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.s24),
              decoration: BoxDecoration(
                color: tokens.bgElevated,
                borderRadius: AppRadius.lgBorder,
                border: Border.all(
                  color: tokens.accentPrimary,
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: tokens.shadowColor,
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.file_present_outlined,
                    size: 40,
                    color: tokens.accentPrimary,
                  ),
                  const SizedBox(height: AppSpacing.s12),
                  Text(
                    '松开以加载寄存器映射',
                    style: TextStyle(
                      fontSize: TraeWorkFontSizes.headingSm,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s4),
                  Text(
                    '支持 .xlsx 格式',
                    style: TextStyle(
                      fontSize: TraeWorkFontSizes.bodyMd,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _I2cStatusBinder extends StatefulWidget {
  const _I2cStatusBinder({required this.child});
  final Widget child;

  @override
  State<_I2cStatusBinder> createState() => _I2cStatusBinderState();
}

class _I2cStatusBinderState extends State<_I2cStatusBinder> {
  late final I2cToolViewModel _vm;
  bool _active = false;

  @override
  void initState() {
    super.initState();
    _vm = context.read<I2cToolViewModel>();
    _vm.addListener(_updateStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateStatus();
    final active = TickerMode.of(context);
    if (active == _active) return;
    _active = active;
    if (!active) {
      _vm.stopAutoScan();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_active) return;
      if (_vm.driverLoaded) {
        _vm.startAutoScan();
      } else {
        _vm.loadDriver();
      }
    });
  }

  @override
  void dispose() {
    _vm.removeListener(_updateStatus);
    super.dispose();
  }

  void _updateStatus() {
    final vm = _vm;
    final tokens = context.tokens;
    if (!vm.driverLoaded) {
      context.read<StatusBarService?>()?.update(
        PageModuleId.ch34x,
        StatusBarInfo(
          text: 'CH341 驱动未加载',
          icon: Icons.error_outline,
          color: tokens.statusError,
        ),
      );
      return;
    }
    if (vm.isConnected && vm.selectedDeviceIndex != null) {
      final dev = vm.availableDevices
          .where((d) => d.deviceIndex == vm.selectedDeviceIndex)
          .firstOrNull;
      context.read<StatusBarService?>()?.update(
        PageModuleId.ch34x,
        StatusBarInfo(
          text: '已连接 ${dev?.description ?? "CH341 #${vm.selectedDeviceIndex}"}',
          icon: Icons.check_circle,
          color: tokens.statusSuccess,
        ),
      );
      return;
    }
    final count = vm.availableDevices.length;
    context.read<StatusBarService?>()?.update(
      PageModuleId.ch34x,
      StatusBarInfo(
        text: count > 0 ? '就绪 — $count 个设备可用' : '就绪 — 未检测到设备',
        icon: Icons.circle_outlined,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
