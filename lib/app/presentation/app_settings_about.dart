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
    final l10n = context.l10n;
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
                l10n.appTitle,
                style: fluentText(
                  size: 20,
                  weight: FontWeight.w500,
                  color: tokens.textPrimary,
                ),
              ),
              Text(
                l10n.aboutVersionLabel(
                  controller?.currentVersion?.toString() ?? '—',
                ),
                style: TextStyle(color: tokens.textSecondary),
              ),
            ],
          ),
        ),
        if (controller != null)
          _updates(context, controller)
        else
          _Group(l10n.aboutGroupUpdates, [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(l10n.aboutUpdatesUnsupported),
            ),
          ]),
        _Group(l10n.aboutGroupLinks, [
          _ProjectLink(
            l10n.aboutLinkChangelog,
            l10n.aboutLinkView,
            '/tree/master/changelog',
          ),
          const _ProjectLink('GitHub', 'Den9dada/clovecom', ''),
        ]),
      ],
    );
  }

  Widget _updates(BuildContext context, AppUpdateController controller) {
    final l10n = context.l10n;
    final interval = controller.checkInterval;
    final enabled = interval != AppUpdateInterval.disabled;
    final phase = controller.phase;
    final version = controller.result?.feed?.version;
    final versionText = version?.toString() ?? '';
    final status = switch (phase) {
      AppUpdatePhase.ready => l10n.updateStatusReady(versionText),
      AppUpdatePhase.restarting => l10n.updateStatusRestarting(versionText),
      AppUpdatePhase.available => l10n.updateStatusAvailable(versionText),
      AppUpdatePhase.downloading => l10n.updateStatusDownloading(versionText),
      AppUpdatePhase.checking => l10n.updateStatusChecking,
      AppUpdatePhase.idle when controller.result == null =>
        l10n.updateStatusManual,
      AppUpdatePhase.idle =>
        version == null ? l10n.updateStatusNoRelease : l10n.updateStatusLatest,
    };
    return _Group(l10n.aboutGroupUpdates, [
      _SettingRow(
        l10n.updateAutoCheckTitle,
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
                        FluentComboItem(
                          value: option,
                          label: appUpdateIntervalLabel(option, l10n: l10n),
                        ),
                  ],
                  onChanged: controller.setCheckInterval,
                ),
              ),
            Semantics(
              label: l10n.updateAutoCheckTitle,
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
            ? l10n.updateAutoCheckEnabledDetail(
                appUpdateIntervalLabel(interval, l10n: l10n),
              )
            : l10n.updateAutoCheckDisabledDetail,
      ),
      _SettingRow(
        l10n.updateSoftwareTitle,
        FluentButton(
          key: const ValueKey('app-update-check-button'),
          label: switch (phase) {
            AppUpdatePhase.idle => l10n.updateCheckButton,
            AppUpdatePhase.checking => l10n.updateCheckingButton,
            AppUpdatePhase.available => l10n.updateDownloadButton,
            AppUpdatePhase.ready => l10n.updateRestartInstallButton,
            AppUpdatePhase.downloading || AppUpdatePhase.restarting =>
              appUpdateLabel(controller, l10n: l10n),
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
          child: FluentErrorMessage(appUpdateError(error, l10n: l10n)),
        ),
    ]);
  }
}

class _ProjectLink extends StatelessWidget {
  const _ProjectLink(this.label, this.caption, this.path);
  final String label;
  final String caption;
  final String path;

  Future<void> _open(BuildContext context) async {
    final l10n = context.l10n;
    final url = 'https://github.com/Den9dada/clovecom$path';
    try {
      final launcher = Platform.isWindows
          ? 'explorer.exe'
          : Platform.isMacOS
          ? 'open'
          : 'xdg-open';
      await Process.start(launcher, [url], mode: ProcessStartMode.detached);
    } on ProcessException {
      showFluentToast(
        l10n.aboutOpenLinkFailed(url),
        kind: FluentToastKind.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) => FluentInteraction(
    onTap: () => _open(context),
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
