import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';

class ToolStatusPanel extends StatelessWidget {
  const ToolStatusPanel({
    super.key,
    required this.title,
    required this.message,
    this.error,
    this.onDismissError,
  });

  final String title;
  final String message;
  final String? error;
  final VoidCallback? onDismissError;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    final hasError = error != null && error!.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: hasError ? tokens.statusErrorBg : tokens.bgControl,
        borderRadius: FluentRadius.overlayBorder,
        border: Border.all(
          color: hasError ? tokens.statusError : tokens.borderSubtle,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            hasError ? FluentAppIcons.error : FluentAppIcons.info,
            size: 16,
            color: hasError ? tokens.statusError : tokens.accentPrimary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: fluentText(
                    size: FluentFontSizes.bodyMd,
                    weight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  hasError ? error! : message,
                  style: fluentText(
                    size: FluentFontSizes.bodySm,
                    color: hasError ? tokens.statusError : tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (hasError && onDismissError != null) ...[
            const SizedBox(width: 8),
            FluentButton.icon(
              onPressed: onDismissError,
              tooltip: context.l10n.toolboxErrorCloseTooltip,
              size: FluentButtonSize.sm,
              icon: FluentAppIcons.close,
            ),
          ],
        ],
      ),
    );
  }
}
