import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';
import '../../../../shared/l10n/l10n.dart';
import '../../application/communication_sessions.dart';

/// 会话顶部工具栏的双模式紧凑分段切换控件（`调试 | 终端`）。
class SessionModeSwitcher extends StatelessWidget {
  const SessionModeSwitcher({
    super.key,
    required this.sessionId,
    required this.mode,
    required this.onChanged,
    required this.foreground,
    required this.accent,
  });

  final String sessionId;
  final SessionViewMode mode;
  final ValueChanged<SessionViewMode> onChanged;
  final Color foreground;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.fluentTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.bgElevated,
          borderRadius: FluentRadius.mdBorder,
          border: Border.all(color: tokens.borderDefault),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _segment(
              context,
              key: ValueKey('session-mode-debug-$sessionId'),
              label: context.l10n.commModeDebug,
              selected: mode == SessionViewMode.debug,
              left: true,
              onTap: () => onChanged(SessionViewMode.debug),
            ),
            _segment(
              context,
              key: ValueKey('session-mode-terminal-$sessionId'),
              label: context.l10n.commModeTerminal,
              selected: mode == SessionViewMode.terminal,
              left: false,
              onTap: () => onChanged(SessionViewMode.terminal),
            ),
          ],
        ),
      ),
    );
  }

  Widget _segment(
    BuildContext context, {
    required Key key,
    required String label,
    required bool selected,
    required bool left,
    required VoidCallback onTap,
  }) {
    final tokens = context.fluentTokens;
    final radius = left
        ? const BorderRadius.horizontal(left: Radius.circular(5))
        : const BorderRadius.horizontal(right: Radius.circular(5));
    return FluentInteraction(
      key: key,
      selected: selected,
      showBorder: false,
      semanticsButton: true,
      borderRadius: radius,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
      onTap: onTap,
      child: Text(
        label,
        style: fluentText(
          size: FluentFontSizes.bodySm,
          weight: selected ? FontWeight.w600 : FontWeight.w500,
          color: selected ? tokens.accentPrimary : tokens.textSecondary,
        ),
      ),
    );
  }
}
