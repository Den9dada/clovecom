part of 'app_settings_dialog.dart';

class _About extends StatefulWidget {
  const _About({this.controller, this.onExit});
  final AppUpdateController? controller;
  final Future<void> Function()? onExit;

  @override
  State<_About> createState() => _AboutState();
}

class _AboutState extends State<_About> {
  AppUpdateInterval _lastInterval = AppUpdateInterval.sixHours;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    if (controller == null) return _content(context, null);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _content(context, controller),
    );
  }

  Widget _content(BuildContext context, AppUpdateController? controller) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 20,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 22),
          decoration: BoxDecoration(
            color: tokens.bgCanvas,
            borderRadius: FluentRadius.overlayBorder,
          ),
          child: Column(
            spacing: 8,
            children: [
              Image.asset(
                'assets/app_icon.png',
                width: 66,
                height: 66,
                excludeFromSemantics: true,
              ),
              Text(
                'CloveCOM',
                style: fluentText(
                  size: 20,
                  weight: FontWeight.w500,
                  color: tokens.textPrimary,
                ),
              ),
              Text(
                '版本 ${controller?.currentVersion ?? '—'}',
                style: TextStyle(color: tokens.textSecondary),
              ),
            ],
          ),
        ),
        if (controller != null)
          _updates(controller)
        else
          const _Group('更新', [
            Padding(padding: EdgeInsets.all(14), child: Text('当前环境暂不支持应用更新。')),
          ]),
        const _Group('链接', [
          _ProjectLink('更新日志', '查看', '/tree/master/changelog'),
          _ProjectLink('GitHub', 'Den9dada/clovecom', ''),
        ]),
      ],
    );
  }

  Widget _updates(AppUpdateController controller) {
    final interval = controller.checkInterval;
    final enabled = interval != AppUpdateInterval.disabled;
    final phase = controller.phase;
    final version = controller.result?.feed?.version;
    final status = switch (phase) {
      AppUpdatePhase.ready => '版本 $version 已通过校验，请保存工作后重启安装。',
      AppUpdatePhase.restarting => '正在重启并安装版本 $version…',
      AppUpdatePhase.available => '发现新版本 $version',
      AppUpdatePhase.downloading => '正在下载版本 $version',
      AppUpdatePhase.checking => '正在检查新版本…',
      AppUpdatePhase.idle when controller.result == null => '手动检查 CloveCOM 新版本',
      AppUpdatePhase.idle =>
        version == null ? '暂无可用的正式发行版。' : 'CloveCOM 已是最新版本',
    };
    return _Group('更新', [
      _SettingRow(
        '自动检查更新',
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            if (enabled)
              SizedBox(
                width: 98,
                child: FluentComboBox<AppUpdateInterval>(
                  key: const ValueKey('app-update-interval'),
                  value: interval,
                  enabled: !controller.savingInterval,
                  expand: true,
                  items: [
                    for (final option in AppUpdateInterval.values)
                      if (option != AppUpdateInterval.disabled)
                        FluentComboItem(value: option, label: option.label),
                  ],
                  onChanged: controller.setCheckInterval,
                ),
              ),
            Semantics(
              label: '自动检查更新',
              child: FluentToggleSwitch(
                key: const ValueKey('app-update-auto'),
                value: enabled,
                onChanged: controller.savingInterval
                    ? null
                    : (value) {
                        if (!value) _lastInterval = interval;
                        controller.setCheckInterval(
                          value ? _lastInterval : AppUpdateInterval.disabled,
                        );
                      },
              ),
            ),
          ],
        ),
        detail: enabled
            ? '启动时及每隔${interval.label}检查，有新版本时在状态栏提示'
            : '已关闭自动检查，仍可手动检查更新',
      ),
      _SettingRow(
        '软件更新',
        FluentButton(
          key: const ValueKey('app-update-check-button'),
          label: switch (phase) {
            AppUpdatePhase.idle => '检查更新',
            AppUpdatePhase.checking => '正在检查…',
            AppUpdatePhase.available => '下载更新',
            AppUpdatePhase.ready => '重启安装',
            AppUpdatePhase.downloading ||
            AppUpdatePhase.restarting => appUpdateLabel(controller),
          },
          variant: controller.visible
              ? FluentButtonVariant.accent
              : FluentButtonVariant.standard,
          onPressed: controller.busy
              ? null
              : () async {
                  if (phase == AppUpdatePhase.ready) {
                    await controller.restart(widget.onExit ?? () async {});
                  } else if (controller.visible) {
                    await controller.download();
                  } else {
                    await controller.check();
                  }
                },
        ),
        detail: status,
      ),
      if (phase == AppUpdatePhase.downloading)
        Padding(
          padding: const EdgeInsets.all(12),
          child: FluentProgressBar(value: controller.progress?.fraction),
        ),
      if (controller.error case final error?)
        Padding(
          padding: const EdgeInsets.all(12),
          child: FluentErrorMessage(appUpdateError(error)),
        ),
    ]);
  }
}

class _ProjectLink extends StatelessWidget {
  const _ProjectLink(this.label, this.caption, this.path);
  final String label;
  final String caption;
  final String path;

  Future<void> _open() async {
    final url = 'https://github.com/Den9dada/clovecom$path';
    try {
      final launcher = Platform.isWindows
          ? 'explorer.exe'
          : Platform.isMacOS
          ? 'open'
          : 'xdg-open';
      await Process.start(launcher, [url], mode: ProcessStartMode.detached);
    } on ProcessException {
      showFluentToast('无法打开链接：$url', kind: FluentToastKind.error);
    }
  }

  @override
  Widget build(BuildContext context) => FluentInteraction(
    onTap: _open,
    showBorder: false,
    semanticsButton: true,
    child: _SettingRow(
      label,
      Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          Text(caption, style: TextStyle(color: context.tokens.textSecondary)),
          Icon(
            path.isEmpty ? FluentAppIcons.link : FluentAppIcons.chevronRight,
            size: 13,
          ),
        ],
      ),
    ),
  );
}
