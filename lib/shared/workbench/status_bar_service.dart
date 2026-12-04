import 'package:material_ui/material_ui.dart';

import 'page_module_id.dart';

/// 状态栏信息
class StatusBarInfo {
  final String text;
  final IconData? icon;
  final Color? color;

  const StatusBarInfo({required this.text, this.icon, this.color});

  static const empty = StatusBarInfo(text: '');
}

/// 每个应用实例的跨模块状态栏。
///
/// 各模块通过 [update] / [updateToolboxStatus] 上报状态。
/// 状态栏监听 [version] 局部刷新。
///
/// 工具箱子工具按稳定入口 id 键控（见 ToolboxToolRegistry），
/// 工具箱页模块显示当前活跃子工具的状态。
class StatusBarService {
  final Map<PageModuleId, StatusBarInfo> _statuses = {};
  final Map<String, StatusBarInfo> _toolboxStatuses = {};
  String? _activeToolboxToolId;
  final ValueNotifier<int> version = ValueNotifier(0);
  bool _disposed = false;

  void update(PageModuleId moduleId, StatusBarInfo info) {
    if (_disposed || _sameStatus(_statuses[moduleId], info)) return;
    _statuses[moduleId] = info;
    version.value++;
  }

  void dispose() {
    _disposed = true;
    version.dispose();
  }

  // ─── 工具箱子工具（按入口 id 键控）─────────────────────────────

  /// 子工具调用，按自身入口 id 写入；若恰好是当前活跃子工具则同步刷新。
  void updateToolboxStatus(String toolId, StatusBarInfo info) {
    if (_sameStatus(_toolboxStatuses[toolId], info)) return;
    _toolboxStatuses[toolId] = info;
    if (toolId == _activeToolboxToolId) {
      update(PageModuleId.toolbox, info);
    }
  }

  /// ToolboxView 切子 Tab 时调用，切换到对应入口 id 的已缓存状态。
  void setActiveToolboxTool(String toolId) {
    _activeToolboxToolId = toolId;
    update(
      PageModuleId.toolbox,
      _toolboxStatuses[toolId] ?? StatusBarInfo.empty,
    );
  }

  // ─── 查询 ────────────────────────────────────────────────────

  StatusBarInfo statusFor(PageModuleId moduleId) =>
      _statuses[moduleId] ?? StatusBarInfo.empty;

  bool _sameStatus(StatusBarInfo? old, StatusBarInfo next) =>
      old != null &&
      old.text == next.text &&
      old.icon == next.icon &&
      old.color == next.color;
}
