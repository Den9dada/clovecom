// 芯片配置信息卡片

import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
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
            _infoRow(context, '接口', config.interfaceType),
            _infoRow(context, '设备地址', config.deviceAddressHex),
            _infoRow(
              context,
              '速率',
              '${config.speed} kHz${speedLabel.isNotEmpty ? ' → $speedLabel' : ''}',
            ),
            _infoRow(
              context,
              '基地址',
              '0x${config.baseAddress.toRadixString(16).toUpperCase().padLeft(8, '0')}',
            ),
            _infoRow(
              context,
              '字节序',
              config.littleEndian ? 'Little-Endian' : 'Big-Endian',
            ),
            _infoRow(context, '寄存器数', '$registerCount 个'),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(BuildContext context, String label, String value) {
    final tokens = context.fluentTokens;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(
              label,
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
