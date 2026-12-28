import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';

import '../../shared/fluent/fluent.dart';
import '../application/app_update.dart';
import 'app_update_dialog.dart';

part 'app_settings_about.dart';
part 'app_settings_appearance.dart';

/// 设置始终从状态栏打开。更新任务的生命周期仍由应用持有。
class AppSettingsButton extends StatelessWidget {
  const AppSettingsButton({
    super.key,
    this.updateController,
    this.onExitForUpdate,
  });

  final AppUpdateController? updateController;
  final Future<void> Function()? onExitForUpdate;

  @override
  Widget build(BuildContext context) {
    final controller = updateController;
    final button = FluentButton(
      key: const ValueKey('app-settings-button'),
      size: FluentButtonSize.sm,
      variant: FluentButtonVariant.subtle,
      icon: FluentAppIcons.settings,
      label: '设置',
      tooltip: '应用设置',
      onPressed: () {
        controller?.loadInstalledApp();
        showFluentDialog<void>(
          context: context,
          builder: (_) => _SettingsWindow(
            updateController: controller,
            onExitForUpdate: onExitForUpdate,
          ),
        );
      },
    );
    if (controller == null) return button;
    return ListenableBuilder(
      listenable: controller,
      child: button,
      builder: (context, child) => Stack(
        children: [
          child!,
          if (controller.visible)
            Positioned(
              right: 0,
              top: 2,
              child: IgnorePointer(
                child: Semantics(
                  label: '有可用更新',
                  child: Container(
                    key: const ValueKey('app-settings-update-dot'),
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: controller.phase == AppUpdatePhase.ready
                          ? context.tokens.statusSuccess
                          : context.tokens.accentPrimary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

enum _Page {
  appearance(
    '外观',
    FluentAppIcons.themeContrast,
    '主题 配色 浅色 深色 系统 明暗模式 自定义 导入 导出 JSON',
  ),
  about(
    '关于',
    FluentAppIcons.info,
    'CloveCOM 版本 自动检查更新 间隔 下载 安装 软件更新 链接 更新日志 GitHub 项目主页',
  );

  const _Page(this.label, this.icon, this.keywords);
  final String label;
  final IconData icon;
  final String keywords;
}

class _SettingsWindow extends StatefulWidget {
  const _SettingsWindow({this.updateController, this.onExitForUpdate});

  final AppUpdateController? updateController;
  final Future<void> Function()? onExitForUpdate;

  @override
  State<_SettingsWindow> createState() => _SettingsWindowState();
}

class _SettingsWindowState extends State<_SettingsWindow> {
  _Page _selected = _Page.about;
  bool _expanded = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = FluentThemeScope.maybeOf(context);
    final query = _search.text.trim().toLowerCase();
    final pages = _Page.values
        .where(
          (page) =>
              (page != _Page.appearance || theme != null) &&
              '${page.label} ${page.keywords}'.toLowerCase().contains(query),
        )
        .toList();
    final current = pages.contains(_selected) ? _selected : pages.firstOrNull;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(_expanded ? 0 : 16),
        child: SizedBox(
          key: const ValueKey('app-settings-window'),
          width: _expanded ? double.infinity : 860,
          height: _expanded ? double.infinity : 600,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.bgPanel,
              borderRadius: _expanded
                  ? BorderRadius.zero
                  : FluentRadius.dialogBorder,
              border: _expanded
                  ? null
                  : Border.all(color: tokens.surfaceStrokeFlyout),
              boxShadow: _expanded
                  ? null
                  : [
                      BoxShadow(
                        color: tokens.shadowColor,
                        blurRadius: 32,
                        offset: const Offset(0, 12),
                      ),
                      BoxShadow(
                        color: tokens.shadowColor.withValues(alpha: 0.12),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: ClipRRect(
              borderRadius: _expanded
                  ? BorderRadius.zero
                  : FluentRadius.dialogBorder,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 620;
                  final navigation = _navigation(
                    context,
                    compact,
                    constraints.maxWidth,
                    pages,
                    current,
                  );
                  final header = _header(context, compact, current);
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!compact) navigation,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            header,
                            if (compact) navigation,
                            Expanded(
                              child: SingleChildScrollView(
                                key: ValueKey(current),
                                padding: EdgeInsets.fromLTRB(
                                  compact ? 12 : 22,
                                  compact ? 12 : 4,
                                  compact ? 12 : 22,
                                  20,
                                ),
                                child: switch (current) {
                                  _Page.about => _About(
                                    controller: widget.updateController,
                                    onExit: widget.onExitForUpdate,
                                  ),
                                  _Page.appearance => _Appearance(theme!),
                                  null => const Padding(
                                    padding: EdgeInsets.all(24),
                                    child: Center(child: Text('未找到匹配的设置')),
                                  ),
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _navigation(
    BuildContext context,
    bool compact,
    double width,
    List<_Page> pages,
    _Page? current,
  ) {
    final tokens = context.tokens;
    return Container(
      width: compact ? null : (width * .25).clamp(176, 250).toDouble(),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tokens.bgSidebar,
        border: compact
            ? Border(bottom: BorderSide(color: tokens.borderSubtle))
            : Border(right: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FluentTextBox(
            key: const ValueKey('settings-search'),
            controller: _search,
            placeholder: '搜索设置',
            prefix: Icon(
              FluentAppIcons.search,
              size: 15,
              color: tokens.textSecondary,
            ),
            suffix: _search.text.isEmpty
                ? null
                : FluentButton.icon(
                    icon: FluentAppIcons.close,
                    tooltip: '清空搜索',
                    size: FluentButtonSize.sm,
                    onPressed: () => setState(_search.clear),
                  ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Flex(
            direction: compact ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: compact
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.stretch,
            spacing: 3,
            children: [
              for (final page in pages)
                FluentInteraction(
                  key: ValueKey('settings-nav-${page.name}'),
                  onTap: () => setState(() => _selected = page),
                  semanticsButton: true,
                  semanticsToggled: page == current,
                  showBorder: false,
                  borderRadius: FluentRadius.mdBorder,
                  child: Container(
                    decoration: BoxDecoration(
                      color: page == current ? tokens.accentSubtle : null,
                      borderRadius: FluentRadius.mdBorder,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 10,
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: page == _Page.appearance
                                ? tokens.accentFill
                                : tokens.textSecondary,
                            borderRadius: FluentRadius.controlBorder,
                          ),
                          child: Icon(
                            page.icon,
                            size: 13,
                            color: tokens.accentFillFg,
                          ),
                        ),
                        Text(
                          page.label,
                          style: fluentText(
                            size: FluentFontSizes.bodyMd,
                            weight: page == current
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: page == current
                                ? tokens.accentPrimary
                                : tokens.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, bool compact, _Page? current) {
    final tokens = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Padding(
        padding: EdgeInsets.only(left: compact ? 14 : 22, right: 10),
        child: SizedBox(
          height: 48,
          child: Row(
            children: [
              Text('设置', style: TextStyle(color: tokens.textSecondary)),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 5),
                child: Icon(FluentAppIcons.chevronRight, size: 12),
              ),
              Expanded(
                child: Text(
                  current?.label ?? '搜索结果',
                  style: fluentText(
                    size: FluentFontSizes.headingXs,
                    weight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              FluentButton.icon(
                key: const ValueKey('app-settings-expand'),
                icon: _expanded
                    ? FluentAppIcons.windowRestore
                    : FluentAppIcons.windowMaximize,
                tooltip: _expanded ? '还原设置窗口' : '最大化设置窗口',
                onPressed: () => setState(() => _expanded = !_expanded),
              ),
              FluentButton.icon(
                key: const ValueKey('app-settings-close'),
                tooltip: '关闭设置',
                icon: FluentAppIcons.close,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 7),
          child: Text(
            title,
            style: fluentText(
              size: FluentFontSizes.sectionLabel,
              weight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.bgControl,
            borderRadius: FluentRadius.overlayBorder,
            border: Border.all(color: tokens.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, item) in children.indexed) ...[
                if (index > 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: FluentDivider(),
                  ),
                item,
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow(this.title, this.control, {this.detail});
  final String title;
  final Widget control;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Text(title),
        if (detail != null)
          Text(
            detail!,
            style: context.typography.caption.copyWith(
              color: context.tokens.textSecondary,
            ),
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: LayoutBuilder(
        builder: (context, size) => size.maxWidth < 350
            ? Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [label, control],
              )
            : Row(
                spacing: 14,
                children: [
                  Expanded(child: label),
                  control,
                ],
              ),
      ),
    );
  }
}
