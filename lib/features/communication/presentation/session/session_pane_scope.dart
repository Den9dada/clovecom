import 'package:flutter/widgets.dart';

/// 通信会话所属会话组的布局语义动作契约（零菜单项 UI 耦合）。
@immutable
class SessionLayoutActions {
  const SessionLayoutActions({
    required this.focusMode,
    required this.onToggleFocusMode,
    required this.canSplit,
    this.onSplitRight,
    this.onSplitDown,
    required this.canMerge,
    this.onMerge,
  });

  final bool focusMode;
  final VoidCallback onToggleFocusMode;
  final bool canSplit;
  final VoidCallback? onSplitRight;
  final VoidCallback? onSplitDown;
  final bool canMerge;
  final VoidCallback? onMerge;

  @override
  bool operator ==(Object other) =>
      other is SessionLayoutActions &&
      focusMode == other.focusMode &&
      canSplit == other.canSplit &&
      canMerge == other.canMerge;

  @override
  int get hashCode => Object.hash(focusMode, canSplit, canMerge);
}

/// 通信会话视窗作用域接缝。
///
/// 统一向子树提供专注模式状态与会话组布局语义动作，
/// 消除 `SessionFocusMode` 双轨传递及跨 5 层的 `layoutMenu` UI 透传。
class SessionPaneScope extends InheritedWidget {
  const SessionPaneScope({
    super.key,
    required this.focusMode,
    this.layoutActions,
    required super.child,
  });

  final bool focusMode;
  final SessionLayoutActions? layoutActions;

  static SessionPaneScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionPaneScope>();

  static bool isFocusMode(BuildContext context) =>
      maybeOf(context)?.focusMode ?? false;

  static SessionLayoutActions? layoutActionsOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SessionPaneScope>()?.layoutActions;

  @override
  bool updateShouldNotify(SessionPaneScope oldWidget) =>
      focusMode != oldWidget.focusMode ||
      layoutActions != oldWidget.layoutActions;
}
