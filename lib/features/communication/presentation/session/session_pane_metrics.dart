import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;

import '../../application/communication_sessions.dart';
import 'session_send_bar.dart';

/// 通信会话视窗各区域的显隐与尺寸约束策略（单一事实来源）。
@immutable
class SessionPaneMetrics {
  const SessionPaneMetrics({
    required this.showTabBar,
    required this.showToolbar,
    required this.showSendBar,
    required this.compactSendBar,
    required this.minSendHeight,
    required this.maxSendHeight,
    required this.sendBarHeight,
  });

  /// 各区域隐藏/降级阈值常量。
  static const double minTabBarHostHeight = 32.0;
  static const double minToolbarHostHeight = 40.0;
  static const double minSendBarHostHeight = 115.0;
  static const double compactSendBarMaxWidth = 245.0;
  static const double collapsedSendBarHeight = 24.0;
  static const double minDataViewHeight = 64.0;
  static const double minSendBarFloorHeight = 64.0;
  static const double maxSendBarHeight = 360.0;

  final bool showTabBar;
  final bool showToolbar;
  final bool showSendBar;
  final bool compactSendBar;
  final double minSendHeight;
  final double maxSendHeight;
  final double sendBarHeight;

  static bool shouldShowTabBar({
    required double maxHeight,
    required bool focusMode,
  }) => !focusMode && maxHeight >= minTabBarHostHeight;

  static bool shouldShowToolbar({
    required double maxHeight,
    required bool focusMode,
  }) => !focusMode && maxHeight >= minToolbarHostHeight;

  /// 双击发送栏分隔条复位时的默认高度。
  static double defaultSendBarHeight(SessionSendMode mode) => switch (mode) {
    SessionSendMode.data => 110.0,
    SessionSendMode.fileTransfer => SessionSendBar.minHeightFor(mode),
  };

  /// 根据当前窗格可用尺寸与会话模式求解所有区域显隐与发送栏高度区间。
  factory SessionPaneMetrics.resolve({
    required double width,
    required double height,
    required bool focusMode,
    required SessionSendMode sendMode,
    required bool sendBarCollapsed,
    required double preferredSendHeight,
  }) {
    final showTabBar = shouldShowTabBar(
      maxHeight: height,
      focusMode: focusMode,
    );
    final showToolbar = shouldShowToolbar(
      maxHeight: height,
      focusMode: focusMode,
    );
    final showSendBar = !focusMode && height >= minSendBarHostHeight;
    final compactSendBar = width < compactSendBarMaxWidth;

    final modeMin = SessionSendBar.minHeightFor(sendMode);
    // 优先保证数据区至少保留 minDataViewHeight 可见，再满足发送栏模式最小高度与 55% 比例上限
    final availableForSend = math.max(
      minSendBarFloorHeight,
      height - minDataViewHeight,
    );
    final naturalMax = (height * 0.55).clamp(
      minSendBarFloorHeight,
      maxSendBarHeight,
    );
    final maxSendHeight = math
        .min(
          availableForSend,
          math.max(naturalMax, modeMin).clamp(
            minSendBarFloorHeight,
            maxSendBarHeight,
          ),
        )
        .toDouble();
    final minSendHeight = modeMin
        .clamp(minSendBarFloorHeight, maxSendHeight)
        .toDouble();
    final sendBarHeight = sendBarCollapsed
        ? collapsedSendBarHeight
        : preferredSendHeight.clamp(minSendHeight, maxSendHeight).toDouble();

    return SessionPaneMetrics(
      showTabBar: showTabBar,
      showToolbar: showToolbar,
      showSendBar: showSendBar,
      compactSendBar: compactSendBar,
      minSendHeight: minSendHeight,
      maxSendHeight: maxSendHeight,
      sendBarHeight: sendBarHeight,
    );
  }
}
