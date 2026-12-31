import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../shared/fluent/fluent.dart';
import '../../shared/l10n/l10n.dart';
import '../application/app_update.dart';
import '../platform/windows_app_update.dart';

String appUpdateIntervalLabel(
  AppUpdateInterval interval, {
  AppLocalizations? l10n,
}) {
  if (l10n == null) return interval.label;
  return switch (interval) {
    AppUpdateInterval.disabled => l10n.updateIntervalDisabled,
    AppUpdateInterval.fiveMinutes => l10n.updateIntervalFiveMinutes,
    AppUpdateInterval.sixHours => l10n.updateIntervalSixHours,
    AppUpdateInterval.day => l10n.updateIntervalDay,
    AppUpdateInterval.week => l10n.updateIntervalWeek,
  };
}

String appUpdateError(Object error, {AppLocalizations? l10n}) => switch (error) {
  SocketException() ||
  TimeoutException() ||
  HandshakeException() =>
    l10n?.updateErrNetwork ?? '无法连接更新服务，请检查网络后重试。',
  HttpException(:final message) => message,
  FormatException(:final message) => message,
  FileSystemException() =>
    l10n?.updateErrFileSystem ?? '无法保存更新安装包，请检查磁盘空间和权限后重试。',
  PlatformException(:final message) =>
    message ?? (l10n?.updateErrLauncher ?? '无法启动更新安装程序。'),
  MissingPluginException() => l10n?.updateErrUnsupported ?? '当前环境不支持应用更新。',
  _ => l10n?.updateErrGeneric ?? '操作失败，请稍后重试。',
};

String appUpdateLabel(
  AppUpdateController controller, {
  AppLocalizations? l10n,
}) => switch (controller.phase) {
  AppUpdatePhase.downloading =>
    controller.progress?.fraction == null
        ? (l10n?.updateActionDownloading ?? '正在下载…')
        : (l10n?.updateActionDownloadingPercent(
              (controller.progress!.fraction! * 100).floor(),
            ) ??
            '下载 ${(controller.progress!.fraction! * 100).floor()}%'),
  AppUpdatePhase.ready => l10n?.updateActionRestart ?? '重启',
  AppUpdatePhase.restarting => l10n?.updateActionRestarting ?? '正在重启…',
  _ =>
    controller.error == null
        ? (l10n?.updateActionUpdate ?? '更新')
        : (l10n?.updateActionRetry ?? '重试更新'),
};

class AppUpdateButton extends StatelessWidget {
  const AppUpdateButton({
    super.key,
    required this.controller,
    required this.onExit,
  });

  final AppUpdateController controller;
  final Future<void> Function() onExit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.visible) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FluentTooltip(
            message: controller.error != null
                ? appUpdateError(controller.error!, l10n: l10n)
                : controller.phase == AppUpdatePhase.ready
                ? l10n.updateReadyTooltip
                : l10n.updateStatusAvailable(
                    controller.result!.feed!.version.toString(),
                  ),
            child: SizedBox(
              width: 132,
              height: 28,
              child: Stack(
                alignment: Alignment.bottomCenter,
                children: [
                  FluentButton(
                    label: appUpdateLabel(controller, l10n: l10n),
                    icon: controller.phase == AppUpdatePhase.ready
                        ? FluentAppIcons.refresh
                        : FluentAppIcons.update,
                    variant: FluentButtonVariant.accent,
                    expand: true,
                    onPressed: controller.busy
                        ? null
                        : () async {
                            if (controller.phase == AppUpdatePhase.ready) {
                              await controller.restart(onExit);
                            } else {
                              await controller.download();
                            }
                            if (context.mounted && controller.error != null) {
                              showFluentToast(
                                appUpdateError(controller.error!, l10n: l10n),
                                kind: FluentToastKind.error,
                              );
                            }
                          },
                  ),
                  if (controller.phase == AppUpdatePhase.downloading)
                    FluentProgressBar(
                      value: controller.progress?.fraction,
                      height: 2,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

Future<void> showAppUpdateDialog(
  BuildContext context, {
  AppUpdateController? controller,
  Future<void> Function()? onExitForUpdate,
}) => showFluentDialog<void>(
  context: context,
  builder: (_) =>
      AppUpdateDialog(controller: controller, onExitForUpdate: onExitForUpdate),
);

class AppUpdateDialog extends StatefulWidget {
  const AppUpdateDialog({
    super.key,
    this.service,
    this.controller,
    this.onExitForUpdate,
  });

  final AppUpdateService? service;
  final AppUpdateController? controller;
  final Future<void> Function()? onExitForUpdate;

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  late final AppUpdateController _controller;

  @override
  void initState() {
    super.initState();
    _controller =
        widget.controller ??
        AppUpdateController(
          service:
              widget.service ?? AppUpdateService(host: WindowsAppUpdateHost()),
        );
    unawaited(_controller.check());
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final result = _controller.result;
        return FluentDialog(
          maxWidth: 480,
          title: Row(
            children: [
              Expanded(child: Text(l10n.updateDialogTitle)),
              FluentTooltip(
                message: l10n.updateDialogIntervalTooltip,
                child: FluentComboBox<AppUpdateInterval>(
                  key: const ValueKey('app-update-interval'),
                  value: _controller.checkInterval,
                  enabled: !_controller.savingInterval,
                  items: [
                    for (final interval in AppUpdateInterval.values)
                      FluentComboItem(
                        value: interval,
                        label: appUpdateIntervalLabel(interval, l10n: l10n),
                      ),
                  ],
                  onChanged: (value) {
                    unawaited(_controller.setCheckInterval(value));
                  },
                ),
              ),
            ],
          ),
          error: _controller.error == null
              ? null
              : appUpdateError(_controller.error!, l10n: l10n),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              if (result != null)
                Text(
                  l10n.updateDialogCurrentVersion(
                    result.installed.version.toString(),
                  ),
                ),
              if (_controller.phase == AppUpdatePhase.checking)
                Text(l10n.updateDialogChecking)
              else if (result != null) ...[
                if (result.feed == null)
                  Text(l10n.updateDialogNoRelease)
                else if (!result.available)
                  Text(l10n.updateDialogLatest)
                else ...[
                  Text(
                    l10n.updateDialogFoundVersion(
                      result.feed!.version.toString(),
                    ),
                  ),
                  Text(l10n.updateDialogDownloadHint),
                ],
              ],
              if (_controller.phase == AppUpdatePhase.downloading)
                FluentProgressBar(value: _controller.progress?.fraction),
              if (_controller.phase == AppUpdatePhase.ready)
                Text(l10n.updateDialogReadyHint),
            ],
          ),
          actions: [
            FluentButton(
              label: l10n.commonClose,
              onPressed: () => Navigator.of(context).pop(),
            ),
            FluentButton(
              label: l10n.updateDialogRecheck,
              onPressed:
                  _controller.busy || _controller.phase == AppUpdatePhase.ready
                  ? null
                  : _controller.check,
            ),
            if (result?.available == true)
              FluentButton(
                label: appUpdateLabel(_controller, l10n: l10n),
                variant: FluentButtonVariant.accent,
                onPressed: _controller.busy
                    ? null
                    : () {
                        if (_controller.phase == AppUpdatePhase.ready) {
                          unawaited(
                            _controller.restart(
                              widget.onExitForUpdate ?? () async {},
                            ),
                          );
                        } else {
                          unawaited(_controller.download());
                        }
                      },
              ),
          ],
        );
      },
    );
  }
}
