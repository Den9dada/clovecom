import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../shared/design_system/desktop_theme.dart';
import '../../shared/design_system/theme/app_design_tokens.dart';
import '../../shared/design_system/widgets/ds_toast.dart';
import '../application/app_update.dart';
import 'app_update_dialog.dart';

/// 标题栏更新控件：
/// - 未检测到更新时为下拉列表按键（当前版本、检测更新间隔子列表、检测更新）；
/// - 检测到更新后切换为更新按键，点击后开始下载；
/// - 下载中按键中心显示下载进度，外框为圆形进度条；
/// - 下载完成后切换为重启安装按键。
class AppUpdateMenuButton extends StatefulWidget {
  const AppUpdateMenuButton({
    super.key,
    required this.controller,
    required this.onExit,
  });

  final AppUpdateController controller;
  final Future<void> Function() onExit;

  @override
  State<AppUpdateMenuButton> createState() => _AppUpdateMenuButtonState();
}

class _AppUpdateMenuButtonState extends State<AppUpdateMenuButton> {
  final _menuController = MenuController();

  static const _compactMenuStyle = MenuStyle(
    padding: WidgetStatePropertyAll(EdgeInsets.all(4)),
  );

  static const _compactItemStyle = ButtonStyle(
    padding: WidgetStatePropertyAll(
      EdgeInsetsDirectional.fromSTEB(10, 0, 10, 0),
    ),
    minimumSize: WidgetStatePropertyAll(Size(0, 30)),
    maximumSize: WidgetStatePropertyAll(Size(double.infinity, 30)),
    visualDensity: VisualDensity.compact,
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
    ),
    side: WidgetStatePropertyAll(BorderSide.none),
    overlayColor: WidgetStatePropertyAll(Colors.transparent),
  );

  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.loadInstalledApp());
  }

  @override
  void didUpdateWidget(covariant AppUpdateMenuButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      unawaited(widget.controller.loadInstalledApp());
    }
  }

  Future<void> _handleSelectInterval(AppUpdateInterval interval) async {
    await widget.controller.setCheckInterval(interval);
    if (!mounted) return;
    if (widget.controller.error != null) {
      showDsToast(
        appUpdateError(widget.controller.error!),
        kind: DsToastKind.error,
      );
    }
  }

  Future<void> _handleManualCheck() async {
    await widget.controller.check();
    if (!mounted) return;
    final controller = widget.controller;
    if (controller.error != null) {
      showDsToast(appUpdateError(controller.error!), kind: DsToastKind.error);
      return;
    }
    if (controller.visible) {
      showDsToast(
        '发现新版本 ${controller.result!.feed!.version}，点击更新按键开始下载',
        kind: DsToastKind.success,
      );
    } else if (controller.result?.feed == null) {
      showDsToast('当前暂无可用的正式发行版，请稍后再试', kind: DsToastKind.warning);
    } else {
      showDsToast('当前已是最新版本', kind: DsToastKind.success);
    }
  }

  Future<void> _handleDownload() async {
    await widget.controller.download();
    if (!mounted) return;
    if (widget.controller.error != null) {
      showDsToast(
        appUpdateError(widget.controller.error!),
        kind: DsToastKind.error,
      );
    }
  }

  Future<void> _handleRestart() async {
    await widget.controller.restart(widget.onExit);
    if (!mounted) return;
    if (widget.controller.error != null) {
      showDsToast(
        appUpdateError(widget.controller.error!),
        kind: DsToastKind.error,
      );
    }
  }

  Widget _buildDropdownButton(
    BuildContext context,
    AppUpdateController controller,
  ) {
    final tokens = context.tokens;
    final checking = controller.phase == AppUpdatePhase.checking;
    final versionText = controller.currentVersion != null
        ? '当前版本：${controller.currentVersion}'
        : '当前版本：—';

    return MenuAnchor(
      controller: _menuController,
      style: _compactMenuStyle,
      menuChildren: [
        MenuItemButton(
          key: const ValueKey('app-update-version-item'),
          onPressed: null,
          style: _compactItemStyle.copyWith(
            foregroundColor: WidgetStatePropertyAll(tokens.textSecondary),
          ),
          leadingIcon: Icon(
            Icons.info_outline,
            size: 16,
            color: tokens.textMuted,
          ),
          child: Text(
            versionText,
            style: TextStyle(color: tokens.textSecondary),
          ),
        ),
        const ExcludeSemantics(child: Divider(height: 6)),
        SubmenuButton(
          key: const ValueKey('app-update-interval-submenu'),
          style: _compactItemStyle,
          menuStyle: _compactMenuStyle,
          leadingIcon: const Icon(Icons.schedule, size: 16),
          menuChildren: [
            for (final interval in AppUpdateInterval.values)
              _SelectableIntervalMenuItem(
                itemKey: ValueKey('app-update-interval-${interval.name}'),
                selected: interval == controller.checkInterval,
                enabled: !controller.savingInterval,
                onPressed: () => unawaited(_handleSelectInterval(interval)),
                child: Text(interval.label),
              ),
          ],
          child: const Text('检测更新间隔'),
        ),
        MenuItemButton(
          key: const ValueKey('app-update-check-now-item'),
          requestFocusOnHover: false,
          style: _compactItemStyle,
          leadingIcon: checking
              ? SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: tokens.accentPrimary,
                  ),
                )
              : const Icon(Icons.refresh, size: 16),
          onPressed: controller.busy
              ? null
              : () => unawaited(_handleManualCheck()),
          child: Text(checking ? '正在检测更新…' : '检测更新'),
        ),
      ],
      child: IconButton(
        key: const ValueKey('app-update-check-button'),
        tooltip: checking ? '正在检测更新…' : '检测更新',
        icon: checking
            ? SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: tokens.accentPrimary,
                ),
              )
            : const Icon(Icons.system_update_alt, size: 17),
        onPressed: () {
          if (_menuController.isOpen) {
            _menuController.close();
          } else {
            if (controller.currentVersion == null) {
              unawaited(controller.loadInstalledApp());
            }
            _menuController.open();
          }
        },
      ),
    );
  }

  Widget _buildUpdateActionButton(
    BuildContext context,
    AppUpdateController controller,
  ) {
    final tokens = context.tokens;
    final version = controller.result!.feed!.version;

    if (controller.phase == AppUpdatePhase.downloading) {
      final fraction = controller.progress?.fraction;
      final percent = fraction == null ? null : (fraction * 100).floor();
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Tooltip(
          message: percent == null
              ? '正在下载新版本 $version…'
              : '正在下载新版本 $version（$percent%）',
          child: SizedBox(
            key: const ValueKey('app-update-check-button'),
            width: 32,
            height: 32,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CircularProgressIndicator(
                    key: const ValueKey('app-update-progress-ring'),
                    value: fraction,
                    strokeWidth: 2.2,
                    color: tokens.accentPrimary,
                    backgroundColor: tokens.accentSubtle,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      percent == null ? '…' : '$percent%',
                      key: const ValueKey('app-update-progress-text'),
                      style: TextStyle(
                        fontSize: TraeWorkFontSizes.badgeCompact,
                        fontWeight: FontWeight.w600,
                        height: 1.0,
                        color: tokens.accentPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (controller.phase == AppUpdatePhase.restarting) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Tooltip(
          message: '正在重启并安装新版本 $version…',
          child: SizedBox(
            key: const ValueKey('app-update-check-button'),
            width: 32,
            height: 32,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: CircularProgressIndicator(
                    key: const ValueKey('app-update-progress-ring'),
                    strokeWidth: 2.2,
                    color: tokens.statusSuccess,
                    backgroundColor: tokens.borderSubtle,
                  ),
                ),
                Icon(Icons.restart_alt, size: 15, color: tokens.statusSuccess),
              ],
            ),
          ),
        ),
      );
    }

    final isReady = controller.phase == AppUpdatePhase.ready;
    final accentColor = isReady ? tokens.statusSuccess : tokens.accentPrimary;
    final fillColor = isReady
        ? tokens.statusSuccess.withValues(alpha: tokens.isDark ? 0.18 : 0.12)
        : tokens.accentSubtle;
    final tooltipMessage = controller.error != null
        ? '${appUpdateError(controller.error!)}（点击重试）'
        : isReady
        ? '新版本 $version 已就绪，保存工作后点击重启安装'
        : '发现新版本 $version，点击下载更新';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Tooltip(
        message: tooltipMessage,
        child: SizedBox(
          width: 32,
          height: 32,
          child: IconButton(
            key: const ValueKey('app-update-check-button'),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            style: ButtonStyle(
              shape: WidgetStatePropertyAll(
                CircleBorder(side: BorderSide(color: accentColor, width: 1.2)),
              ),
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed) ||
                    states.contains(WidgetState.hovered)) {
                  return accentColor.withValues(
                    alpha: tokens.isDark ? 0.28 : 0.20,
                  );
                }
                return fillColor;
              }),
              foregroundColor: WidgetStatePropertyAll(accentColor),
            ),
            icon: Icon(
              isReady ? Icons.restart_alt : Icons.download_rounded,
              size: 16,
            ),
            onPressed: () =>
                unawaited(isReady ? _handleRestart() : _handleDownload()),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => widget.controller.visible
        ? _buildUpdateActionButton(context, widget.controller)
        : _buildDropdownButton(context, widget.controller),
  );
}

class _SelectableIntervalMenuItem extends StatelessWidget {
  const _SelectableIntervalMenuItem({
    required this.itemKey,
    required this.selected,
    required this.enabled,
    required this.onPressed,
    required this.child,
  });

  final Key itemKey;
  final bool selected;
  final bool enabled;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return MenuItemButton(
      key: itemKey,
      requestFocusOnHover: false,
      onPressed: enabled ? onPressed : null,
      leadingIcon: selected
          ? Icon(Icons.check, size: 15, color: tokens.accentPrimary)
          : const SizedBox(width: 15, height: 15),
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(
          EdgeInsetsDirectional.fromSTEB(10, 0, 12, 0),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(0, 30)),
        maximumSize: const WidgetStatePropertyAll(Size(double.infinity, 30)),
        visualDensity: VisualDensity.compact,
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: AppRadius.mdBorder),
        ),
        side: const WidgetStatePropertyAll(BorderSide.none),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        foregroundColor: WidgetStatePropertyAll(
          selected ? tokens.accentPrimary : tokens.textPrimary,
        ),
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (selected) {
            if (states.contains(WidgetState.pressed) ||
                states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused)) {
              return tokens.accentPrimary.withValues(
                alpha: tokens.isDark ? 0.22 : 0.18,
              );
            }
            return tokens.accentSubtle;
          }
          if (states.contains(WidgetState.pressed)) return tokens.bgActive;
          if (states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.focused)) {
            return tokens.bgHover;
          }
          return Colors.transparent;
        }),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: selected ? tokens.accentPrimary : tokens.textPrimary,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        ),
        child: child,
      ),
    );
  }
}
