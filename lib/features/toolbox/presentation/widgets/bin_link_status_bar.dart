import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';

class BinLinkStatusBar extends StatelessWidget {
  const BinLinkStatusBar({
    super.key,
    required this.segmentCount,
    required this.enabledCount,
    required this.usedFormatted,
    required this.paddingFormatted,
    required this.outputCrc32Hex,
    required this.hasConflict,
    this.errorMessage,
  });

  final int segmentCount;
  final int enabledCount;
  final String usedFormatted;
  final String paddingFormatted;
  final String outputCrc32Hex;
  final bool hasConflict;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tokens = context.fluentTokens;
    final hasError = errorMessage != null && errorMessage!.isNotEmpty;
    final labelStyle = fluentText(
      size: FluentFontSizes.bodySm,
      color: tokens.textPrimary,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.bgControl,
        border: Border(top: BorderSide(color: tokens.borderSubtle)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Icon(
              hasError ? FluentAppIcons.error : FluentAppIcons.checkCircle,
              size: 14,
              color: hasError ? tokens.statusError : tokens.accentPrimary,
            ),
            const SizedBox(width: 6),
            Text(
              hasError ? l10n.binLinkStateError : l10n.binLinkStateReady,
              style: labelStyle,
            ),
            const SizedBox(width: 12),
            Text(
              l10n.binLinkStatusSegments(enabledCount, segmentCount),
              style: labelStyle,
            ),
            const SizedBox(width: 12),
            Text(l10n.binLinkStatusUsed(usedFormatted), style: labelStyle),
            const SizedBox(width: 12),
            Text(
              l10n.binLinkStatusPadding(paddingFormatted),
              style: labelStyle,
            ),
            const SizedBox(width: 12),
            Text(
              'CRC32: $outputCrc32Hex',
              style: fluentMono(
                size: FluentFontSizes.bodySm,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(width: 12),
            FluentTag(
              label: hasConflict
                  ? l10n.binLinkConflictDetected
                  : l10n.binLinkNoConflict,
              variant: hasConflict
                  ? FluentTagVariant.error
                  : FluentTagVariant.brand,
            ),
          ],
        ),
      ),
    );
  }
}
