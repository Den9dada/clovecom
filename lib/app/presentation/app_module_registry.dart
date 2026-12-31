import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../features/ch34x/ch34x.dart';
import '../../features/communication/communication_page.dart';
import '../../features/lua/lua.dart';
import '../../features/lua/lua_page.dart';
import '../../features/protocol_editor/protocol_editor.dart';
import '../../features/protocol_editor/protocol_editor_page.dart';
import '../../features/toolbox/toolbox.dart';
import '../../shared/fluent/fluent.dart';
import '../../shared/l10n/l10n.dart';
import '../../shared/workbench/page_module_id.dart';
import '../../shared/workbench/status_bar_service.dart';

class AppModuleDefinition {
  const AppModuleDefinition({
    required this.id,
    required this.titleBuilder,
    required this.icon,
    required this.activeIcon,
    required this.groupBuilder,
    required this.shortcut,
    required this.builder,
  });

  final PageModuleId id;
  final String Function(AppLocalizations l10n) titleBuilder;
  final IconData icon;
  final IconData activeIcon;
  final String Function(AppLocalizations l10n) groupBuilder;
  final SingleActivator shortcut;
  final WidgetBuilder builder;

  String title(AppLocalizations l10n) => titleBuilder(l10n);
  String group(AppLocalizations l10n) => groupBuilder(l10n);
}

abstract final class AppModuleRegistry {
  static String _groupCommunication(AppLocalizations l10n) =>
      l10n.navGroupCommunication;
  static String _groupTools(AppLocalizations l10n) => l10n.navGroupTools;
  static String _titleCommunication(AppLocalizations l10n) =>
      l10n.navModuleCommunication;
  static String _titleCh34x(AppLocalizations l10n) => l10n.navModuleCh34x;
  static String _titleToolbox(AppLocalizations l10n) => l10n.navModuleToolbox;
  static String _titleProtocolEditor(AppLocalizations l10n) =>
      l10n.navModuleProtocolEditor;
  static String _titleLua(AppLocalizations l10n) => l10n.navModuleLua;

  static const modules = [
    AppModuleDefinition(
      id: PageModuleId.communication,
      titleBuilder: _titleCommunication,
      icon: FluentAppIcons.navComm,
      activeIcon: FluentAppIcons.navCommActive,
      groupBuilder: _groupCommunication,
      shortcut: SingleActivator(
        LogicalKeyboardKey.digit1,
        control: true,
        includeRepeats: false,
      ),
      builder: _communication,
    ),
    AppModuleDefinition(
      id: PageModuleId.ch34x,
      titleBuilder: _titleCh34x,
      icon: FluentAppIcons.navCh34x,
      activeIcon: FluentAppIcons.navCh34xActive,
      groupBuilder: _groupCommunication,
      shortcut: SingleActivator(
        LogicalKeyboardKey.digit2,
        control: true,
        includeRepeats: false,
      ),
      builder: _ch34x,
    ),
    AppModuleDefinition(
      id: PageModuleId.toolbox,
      titleBuilder: _titleToolbox,
      icon: FluentAppIcons.navToolbox,
      activeIcon: FluentAppIcons.navToolboxActive,
      groupBuilder: _groupTools,
      shortcut: SingleActivator(
        LogicalKeyboardKey.digit3,
        control: true,
        includeRepeats: false,
      ),
      builder: _toolbox,
    ),
    AppModuleDefinition(
      id: PageModuleId.protocolEditor,
      titleBuilder: _titleProtocolEditor,
      icon: FluentAppIcons.navProtocol,
      activeIcon: FluentAppIcons.navProtocolActive,
      groupBuilder: _groupTools,
      shortcut: SingleActivator(
        LogicalKeyboardKey.digit4,
        control: true,
        includeRepeats: false,
      ),
      builder: _protocolEditor,
    ),
    AppModuleDefinition(
      id: PageModuleId.lua,
      titleBuilder: _titleLua,
      icon: FluentAppIcons.navLua,
      activeIcon: FluentAppIcons.navLuaActive,
      groupBuilder: _groupTools,
      shortcut: SingleActivator(
        LogicalKeyboardKey.digit5,
        control: true,
        includeRepeats: false,
      ),
      builder: _lua,
    ),
  ];

  static Widget _communication(BuildContext _) => const SerialPortView();

  static Widget _toolbox(BuildContext _) => const ToolboxView();

  static Widget _ch34x(BuildContext _) => const I2cToolView();

  static Widget _protocolEditor(BuildContext context) {
    final (library, initialized) = context
        .select<ProtocolLibrary?, (ProtocolLibrary?, bool)>(
          (value) => (value, value?.initialized ?? false),
        );
    if (library == null || !initialized) {
      return const Center(child: FluentProgressRing());
    }
    return ProtocolEditorPage(library: library);
  }

  static Widget _lua(BuildContext context) {
    final (workspace, workspaceReady) = context
        .select<LuaWorkspaceService?, (LuaWorkspaceService?, bool)>(
          (value) => (value, value?.initialized ?? false),
        );
    if (workspace == null || !workspaceReady) {
      return const Center(child: FluentProgressRing());
    }
    return LuaPage(
      workspaceService: workspace,
      statusBar: context.read<StatusBarService?>(),
    );
  }
}
