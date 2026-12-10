import 'package:material_ui/material_ui.dart';

import '../../../../shared/design_system/desktop_theme.dart';
import '../../../../shared/design_system/theme/app_design_tokens.dart';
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
    final tokens = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.bgElevated,
          borderRadius: AppRadius.mdBorder,
          border: Border.all(color: tokens.borderDefault),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _segment(
              context,
              key: ValueKey('session-mode-debug-$sessionId'),
              label: '调试',
              selected: mode == SessionViewMode.debug,
              left: true,
              onTap: () => onChanged(SessionViewMode.debug),
            ),
            _segment(
              context,
              key: ValueKey('session-mode-terminal-$sessionId'),
              label: '终端',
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
    final tokens = context.tokens;
    final radius = left
        ? const BorderRadius.horizontal(left: Radius.circular(5))
        : const BorderRadius.horizontal(right: Radius.circular(5));
    return Material(
      color: selected ? tokens.accentSubtle : Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        key: key,
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'MiSans',
              fontSize: TraeWorkFontSizes.bodySm,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? tokens.accentPrimary : tokens.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
