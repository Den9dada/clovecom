// 公共设备连接栏 — 设备选择/刷新/速率/连接

import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../../../shared/workbench/window_chrome_insets.dart';
import '../../application/i2c_tool_viewmodel.dart';

class I2cDeviceBar extends StatelessWidget {
  final I2cToolViewModel viewModel;

  const I2cDeviceBar({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final chrome = WindowChromeInsets.of(context);
    final vm = viewModel;

    final deviceItems = vm.availableDevices.isEmpty
        ? <FluentComboItem<int>>[
            FluentComboItem<int>(
              value: -1,
              label: l10n.ch34xNoDeviceDetected,
              enabled: false,
            ),
          ]
        : vm.availableDevices
              .map(
                (d) => FluentComboItem<int>(
                  value: d.deviceIndex,
                  label: d.description,
                ),
              )
              .toList();

    final speedItems = I2cToolViewModel.i2cSpeedOptions
        .map(
          (opt) => FluentComboItem<int>(
            value: opt['value'] as int,
            label: opt['label'] as String,
          ),
        )
        .toList();

    return Container(
      constraints: BoxConstraints(
        minHeight: chrome.topBarHeight > 0 ? chrome.topBarHeight : 0,
      ),
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Stack(
        children: [
          const Positioned.fill(child: WindowDragArea()),
          Padding(
            padding: EdgeInsets.fromLTRB(
              FluentSpacing.s12 + chrome.leadingInset,
              6,
              FluentSpacing.s12 + chrome.trailingInset,
              6,
            ),
            child: Row(
        children: [
          // 状态指示
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: vm.isConnected ? tokens.statusSuccess : tokens.textMuted,
            ),
          ),
          // 设备选择
          Expanded(
            flex: 3,
            child: FluentComboBox<int>(
              expand: true,
              value: vm.selectedDeviceIndex,
              placeholder: l10n.ch34xNoDeviceDetected,
              items: deviceItems,
              enabled: !vm.isConnected,
              onChanged: vm.isConnected
                  ? null
                  : (idx) {
                      if (idx >= 0) vm.connect(idx);
                    },
            ),
          ),
          const SizedBox(width: 6),
          // 刷新
          FluentButton.icon(
            icon: FluentAppIcons.refresh,
            size: FluentButtonSize.md,
            tooltip: l10n.ch34xRefreshDevicesTooltip,
            onPressed: vm.isConnecting ? null : () => vm.refreshDevices(),
          ),
          const SizedBox(width: 6),
          // 速率
          SizedBox(
            width: 144,
            child: FluentComboBox<int>(
              expand: true,
              value: vm.i2cSpeed,
              placeholder: l10n.ch34xI2cSpeedPlaceholder,
              items: speedItems,
              enabled: !vm.isConnected,
              onChanged: vm.isConnected ? null : vm.setI2cSpeed,
            ),
          ),
          const SizedBox(width: 8),
          // 连接/断开
          if (vm.isConnected)
            FluentButton(
              label: l10n.ch34xDisconnect,
              icon: FluentAppIcons.linkOff,
              variant: FluentButtonVariant.danger,
              size: FluentButtonSize.md,
              onPressed: () => vm.disconnect(),
            )
          else
            FluentButton(
              label: vm.isConnecting ? l10n.ch34xConnecting : l10n.ch34xConnect,
              icon: FluentAppIcons.link,
              variant: FluentButtonVariant.accent,
              size: FluentButtonSize.md,
              busy: vm.isConnecting,
              onPressed: vm.isConnecting || vm.availableDevices.isEmpty
                  ? null
                  : () {
                      final idx =
                          vm.selectedDeviceIndex ??
                          vm.availableDevices.first.deviceIndex;
                      vm.connect(idx);
                    },
            ),
        ],
      ),
          ),
        ],
      ),
    );
  }
}
