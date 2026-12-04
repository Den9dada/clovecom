import 'package:flutter/widgets.dart';

/// 专注模式只改变会话的呈现，保留编辑状态和后台收发。
class SessionFocusMode extends InheritedWidget {
  const SessionFocusMode({
    super.key,
    required this.enabled,
    required super.child,
  });

  final bool enabled;

  static bool isEnabled(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionFocusMode>()?.enabled ??
      false;

  @override
  bool updateShouldNotify(SessionFocusMode oldWidget) =>
      enabled != oldWidget.enabled;
}
