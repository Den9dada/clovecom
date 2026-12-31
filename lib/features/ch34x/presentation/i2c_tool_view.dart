// I2C 工具主页面 — 3 个子 Tab + 公共设备栏
// 架构：仅设备栏监听 ViewModel 变化，3 个 Tab 不随 VM 通知重建

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../shared/fluent/fluent.dart';
import '../../../shared/l10n/l10n.dart';
import '../../../shared/workbench/page_module_host.dart';
import '../../../shared/workbench/page_module_id.dart';
import '../../../shared/workbench/status_bar_service.dart';
import '../../../shared/workbench/workspace_surface.dart';
import '../application/ch341_service_base.dart';
import '../application/i2c_tool_viewmodel.dart';
import 'widgets/i2c_device_bar.dart';
import 'widgets/i2c_new_register_tab.dart';
import 'widgets/i2c_register_tab.dart';
import 'widgets/i2c_transform_tab.dart';

class I2cToolView extends StatefulWidget {
  const I2cToolView({super.key});

  @override
  State<I2cToolView> createState() => _I2cToolViewState();
}

class _I2cToolViewState extends State<I2cToolView> {
  int _cur = 0;

  // 缓存 Tab 页面（VM 变化时不重建子 Tab）
  late final _tabs = <Widget>[
    const I2cRegisterTab(),
    const I2cNewRegisterTab(),
    const I2cTransformTab(),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;

    return ChangeNotifierProvider(
      create: (context) => I2cToolViewModel(
        service: context.read<Ch341ServiceFactory?>()?.call(),
      ),
      child: _I2cStatusBinder(
        child: Builder(
          builder: (context) {
            final vm = context.read<I2cToolViewModel>();
            return DropTarget(
              onDragEntered: (_) => vm.setDragHint(true),
              onDragExited: (_) => vm.setDragHint(false),
              onDragDone: (detail) {
                vm.setDragHint(false);
                final f = detail.files.firstOrNull;
                if (f != null && f.path.endsWith('.xlsx')) {
                  vm.loadExcelFile(f.path);
                }
              },
              child: Stack(
                children: [
                  ColoredBox(
                    color: WorkspaceSurface.fill(context, tokens.bgPanel),
                    isAntiAlias: false,
                    child: Column(
                      children: [
                        Consumer<I2cToolViewModel>(
                          builder: (_, deviceVm, _) =>
                              I2cDeviceBar(viewModel: deviceVm),
                        ),
                        FluentSubTabBar(
                          selectedId: '$_cur',
                          onSelected: (id) {
                            final next = int.tryParse(id) ?? 0;
                            setState(() => _cur = next);
                          },
                          items: [
                            FluentSubTabItem(
                              id: '0',
                              label: context.l10n.ch34xTabRegister,
                              icon: FluentAppIcons.table,
                            ),
                            FluentSubTabItem(
                              id: '1',
                              label: context.l10n.ch34xTabNewRegister,
                              icon: FluentAppIcons.documentAdd,
                            ),
                            FluentSubTabItem(
                              id: '2',
                              label: context.l10n.ch34xTabTransform,
                              icon: FluentAppIcons.swapHorizontal,
                            ),
                          ],
                        ),
                        Expanded(
                          child: PageModuleHost(
                            activeIndex: _cur,
                            itemCount: _tabs.length,
                            wrapWithTickerAndFocus: false,
                            itemBuilder: (_, index) => _tabs[index],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Selector<I2cToolViewModel, bool>(
                    selector: (_, model) => model.showDragHint,
                    builder: (context, showDragHint, _) => showDragHint
                        ? _dragOverlay(context)
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _dragOverlay(BuildContext context) {
    final tokens = context.fluentTokens;
    return Positioned.fill(
      child: IgnorePointer(
        child: Container(
          color: tokens.accentSubtle,
          child: Center(
            child: Container(
              padding: const EdgeInsets.all(FluentSpacing.s24),
              decoration: BoxDecoration(
                color: tokens.bgElevated,
                borderRadius: FluentRadius.overlayBorder,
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
                    FluentAppIcons.fileText,
                    size: 40,
                    color: tokens.accentPrimary,
                  ),
                  const SizedBox(height: FluentSpacing.s12),
                  Text(
                    context.l10n.ch34xDropHint,
                    style: fluentText(
                      size: FluentFontSizes.headingSm,
                      weight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: FluentSpacing.s4),
                  Text(
                    context.l10n.ch34xDropFormatHint,
                    style: fluentText(
                      size: FluentFontSizes.bodyMd,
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
    final active = TickerMode.valuesOf(context).enabled;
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
    if (!mounted) return;
    final l10n = context.l10n;
    final vm = _vm;
    final tokens = context.fluentTokens;
    if (!vm.driverLoaded) {
      context.read<StatusBarService?>()?.update(
        PageModuleId.ch34x,
        StatusBarInfo(
          text: l10n.ch34xDriverNotLoaded,
          icon: FluentAppIcons.error,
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
          text: l10n.ch34xConnectedDevice(
            dev?.description ?? 'CH341 #${vm.selectedDeviceIndex}',
          ),
          icon: FluentAppIcons.checkCircleFilled,
          color: tokens.statusSuccess,
        ),
      );
      return;
    }
    final count = vm.availableDevices.length;
    context.read<StatusBarService?>()?.update(
      PageModuleId.ch34x,
      StatusBarInfo(
        text: count > 0
            ? l10n.ch34xReadyWithDevices(count)
            : l10n.ch34xReadyNoDevice,
        icon: FluentAppIcons.circleOutlined,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
