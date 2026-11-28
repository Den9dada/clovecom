import 'package:material_ui/material_ui.dart';

import '../../src/application/communication_sessions.dart';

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
    final border = foreground.withValues(alpha: 0.2);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _segment(
              key: ValueKey('session-mode-debug-$sessionId'),
              label: '调试',
              selected: mode == SessionViewMode.debug,
              left: true,
              onTap: () => onChanged(SessionViewMode.debug),
            ),
            _segment(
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

  Widget _segment({
    required Key key,
    required String label,
    required bool selected,
    required bool left,
    required VoidCallback onTap,
  }) {
    final radius = left
        ? const BorderRadius.horizontal(left: Radius.circular(4))
        : const BorderRadius.horizontal(right: Radius.circular(4));
    return Material(
      color: selected ? accent.withValues(alpha: 0.18) : Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        key: key,
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'MiSans',
              fontSize: 11,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? accent : foreground.withValues(alpha: 0.78),
            ),
          ),
        ),
      ),
    );
  }
}
