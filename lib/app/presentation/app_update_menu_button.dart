import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../shared/fluent/fluent.dart';
import '../application/app_update.dart';
import 'app_update_dialog.dart';

/// 标题栏更新控件（纯 Fluent 2）。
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
  final _menuKey = GlobalKey<FluentMenuButtonState<String>>();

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
      showFluentToast(
        appUpdateError(widget.controller.error!),
        kind: FluentToastKind.error,
      );
    }
  }

  Future<void> _handleManualCheck() async {
    await widget.controller.check();
    if (!mounted) return;
    final controller = widget.controller;
    if (controller.error != null) {
      showFluentToast(
        appUpdateError(controller.error!),
        kind: FluentToastKind.error,
      );
      return;
    }
    if (controller.visible) {
      showFluentToast(
        '发现新版本 ${controller.result!.feed!.version}，点击更新按键开始下载',
        kind: FluentToastKind.success,
      );
    } else if (controller.result?.feed == null) {
      showFluentToast('当前暂无可用的正式发行版，请稍后再试', kind: FluentToastKind.warning);
    } else {
      showFluentToast('当前已是最新版本', kind: FluentToastKind.success);
    }
  }

  Future<void> _handleDownload() async {
    await widget.controller.download();
    if (!mounted) return;
    if (widget.controller.error != null) {
      showFluentToast(
        appUpdateError(widget.controller.error!),
        kind: FluentToastKind.error,
      );
    }
  }

  Future<void> _handleRestart() async {
    await widget.controller.restart(widget.onExit);
    if (!mounted) return;
    if (widget.controller.error != null) {
      showFluentToast(
        appUpdateError(widget.controller.error!),
        kind: FluentToastKind.error,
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

    return FluentMenuButton<String>(
      key: _menuKey,
      minWidth: 196,
      tooltip: checking ? '正在检测更新…' : '检测更新',
      entriesBuilder: () => [
        FluentMenuItem<String>(
          key: const ValueKey('app-update-version-item'),
          label: versionText,
          icon: FluentAppIcons.info,
          enabled: false,
        ),
        const FluentMenuDivider(),
        FluentMenuSubmenu<String>(
          key: const ValueKey('app-update-interval-submenu'),
          label: '检测更新间隔',
          icon: FluentAppIcons.history,
          minWidth: 150,
          children: [
            for (final interval in AppUpdateInterval.values)
              FluentMenuItem<String>(
                key: ValueKey('app-update-interval-${interval.name}'),
                label: interval.label,
                selected: interval == controller.checkInterval,
                enabled: !controller.savingInterval,
                onTap: () => unawaited(_handleSelectInterval(interval)),
              ),
          ],
        ),
        FluentMenuItem<String>(
          key: const ValueKey('app-update-check-now-item'),
          label: checking ? '正在检测更新…' : '检测更新',
          leading: checking
              ? FluentProgressRing(
                  size: 14,
                  strokeWidth: 1.8,
                  color: tokens.accentPrimary,
                )
              : null,
          icon: checking ? null : FluentAppIcons.refresh,
          enabled: !controller.busy,
          onTap: () => unawaited(_handleManualCheck()),
        ),
      ],
      child: SizedBox(
        key: const ValueKey('app-update-check-button'),
        width: 28,
        height: 28,
        child: Center(
          child: checking
              ? FluentProgressRing(
                  size: 14,
                  strokeWidth: 1.8,
                  color: tokens.accentPrimary,
                )
              : Icon(
                  FluentAppIcons.update,
                  size: 16,
                  color: tokens.textSecondary,
                ),
        ),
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
        child: FluentTooltip(
          message: percent == null
              ? '正在下载新版本 $version…'
              : '正在下载新版本 $version（$percent%）',
          child: SizedBox(
            key: const ValueKey('app-update-check-button'),
            width: 28,
            height: 28,
            child: Center(
              child: FluentProgressRing(
                key: const ValueKey('app-update-progress-ring'),
                value: fraction,
                size: 16,
                strokeWidth: 2.0,
                color: tokens.accentPrimary,
              ),
            ),
          ),
        ),
      );
    }

    if (controller.phase == AppUpdatePhase.restarting) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FluentTooltip(
          message: '正在重启并安装新版本 $version…',
          child: SizedBox(
            key: const ValueKey('app-update-check-button'),
            width: 28,
            height: 28,
            child: Center(
              child: FluentProgressRing(
                key: const ValueKey('app-update-progress-ring'),
                size: 16,
                strokeWidth: 2.0,
                color: tokens.statusSuccess,
              ),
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
      child: _CircleActionButton(
        key: const ValueKey('app-update-check-button'),
        tooltip: tooltipMessage,
        icon: isReady ? FluentAppIcons.refresh : FluentAppIcons.download,
        accentColor: accentColor,
        fillColor: fillColor,
        onPressed: () =>
            unawaited(isReady ? _handleRestart() : _handleDownload()),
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

class _CircleActionButton extends StatefulWidget {
  const _CircleActionButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.accentColor,
    required this.fillColor,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color accentColor;
  final Color fillColor;
  final VoidCallback onPressed;

  @override
  State<_CircleActionButton> createState() => _CircleActionButtonState();
}

class _CircleActionButtonState extends State<_CircleActionButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bg = _pressed
        ? widget.accentColor.withValues(alpha: tokens.isDark ? 0.36 : 0.28)
        : _hovered
        ? widget.accentColor.withValues(alpha: tokens.isDark ? 0.28 : 0.20)
        : widget.fillColor;
    return FluentTooltip(
      message: widget.tooltip,
      child: Semantics(
        container: true,
        button: true,
        label: widget.tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() {
            _hovered = false;
            _pressed = false;
          }),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            onTap: widget.onPressed,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: bg,
                border: Border.all(
                  color: widget.accentColor,
                  width: _pressed ? 1.5 : 1.2,
                ),
              ),
              child: Icon(widget.icon, size: 15, color: widget.accentColor),
            ),
          ),
        ),
      ),
    );
  }
}
