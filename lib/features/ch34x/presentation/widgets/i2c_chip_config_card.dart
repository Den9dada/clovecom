// 芯片配置信息卡片

import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../domain/i2c_register_map.dart';

class I2cChipConfigCard extends StatelessWidget {
  final I2cChipConfig config;
  final int registerCount;
  final String speedLabel; // 当前实际使用的速率挡位

  const I2cChipConfigCard({
    super.key,
    required this.config,
    required this.registerCount,
    this.speedLabel = '',
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: FluentCard(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  FluentAppIcons.memory,
                  size: 18,
                  color: tokens.accentPrimary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    config.moduleName,
                    style: fluentText(
                      size: FluentFontSizes.headingXs,
                      weight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (config.version.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  FluentTag(
                    label: config.version,
                    variant: FluentTagVariant.brand,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            _infoRow(context, context.l10n.ch34xInfoInterface, config.interfaceType),
            _infoRow(
              context,
              context.l10n.ch34xInfoDeviceAddr,
              config.deviceAddressHex,
            ),
            _infoRow(
              context,
              context.l10n.ch34xInfoSpeed,
              '${config.speed} kHz${speedLabel.isNotEmpty ? ' → $speedLabel' : ''}',
            ),
            _infoRow(
              context,
              context.l10n.ch34xInfoBaseAddr,
              '0x${config.baseAddress.toRadixString(16).toUpperCase().padLeft(8, '0')}',
            ),
            _infoRow(
              context,
              context.l10n.ch34xInfoByteOrder,
              config.littleEndian ? 'Little-Endian' : 'Big-Endian',
            ),
            _infoRow(
              context,
              context.l10n.ch34xInfoRegCount,
              context.l10n.ch34xRegCountValue(registerCount),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(BuildContext context, String label, String value) {
    final tokens = context.fluentTokens;
    final labelWidth = context.l10n.localeName == 'zh' ? 60.0 : 88.0;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          SizedBox(
            width: labelWidth,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: fluentText(
                size: FluentFontSizes.bodyMd,
                color: tokens.textSecondary,
              ),
            ),
          ),
          Flexible(
            child: Text(
              value,
              style: fluentText(
                size: FluentFontSizes.bodyMd,
                color: tokens.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
