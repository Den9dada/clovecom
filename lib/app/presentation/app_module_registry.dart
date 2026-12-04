import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../features/protocol_editor/protocol_editor.dart';
import '../../features/protocol_editor/protocol_editor_page.dart';
import '../../shared/workbench/page_module_id.dart';
import '../../features/ch34x/ch34x.dart';
import '../../features/communication/communication_page.dart';
import '../../features/toolbox/toolbox.dart';

class AppModuleDefinition {
  const AppModuleDefinition({
    required this.id,
    required this.title,
    required this.icon,
    required this.group,
    required this.shortcut,
    required this.builder,
  });

  final PageModuleId id;
  final String title;
  final IconData icon;
  final String group;
  final SingleActivator shortcut;
  final WidgetBuilder builder;
}

abstract final class AppModuleRegistry {
  static const modules = [
    AppModuleDefinition(
      id: PageModuleId.communication,
      title: '接口通信',
      icon: Icons.device_hub,
      group: '设备通信',
      shortcut: SingleActivator(
        LogicalKeyboardKey.digit1,
        control: true,
        includeRepeats: false,
      ),
      builder: _communication,
    ),
    AppModuleDefinition(
      id: PageModuleId.toolbox,
      title: '工具箱',
      icon: Icons.handyman_outlined,
      group: '开发工具',
      shortcut: SingleActivator(
        LogicalKeyboardKey.digit2,
        control: true,
        includeRepeats: false,
      ),
      builder: _toolbox,
    ),
    AppModuleDefinition(
      id: PageModuleId.ch34x,
      title: 'CH34x调试',
      icon: Icons.memory_outlined,
      group: '开发工具',
      shortcut: SingleActivator(
        LogicalKeyboardKey.digit3,
        control: true,
        includeRepeats: false,
      ),
      builder: _ch34x,
    ),
    AppModuleDefinition(
      id: PageModuleId.protocolEditor,
      title: '协议编辑',
      icon: Icons.schema_outlined,
      group: '开发工具',
      shortcut: SingleActivator(
        LogicalKeyboardKey.digit4,
        control: true,
        includeRepeats: false,
      ),
      builder: _protocolEditor,
    ),
  ];

  static Widget _communication(BuildContext _) => const SerialPortView();

  static Widget _toolbox(BuildContext _) =>
      const ToolboxView();

  static Widget _ch34x(BuildContext _) =>
      const I2cToolView();

  static Widget _protocolEditor(BuildContext context) {
    final (library, initialized) = context.select<ProtocolLibrary?, (ProtocolLibrary?, bool)>(
      (value) => (value, value?.initialized ?? false),
    );
    if (library == null || !initialized) {
      return const Center(child: CircularProgressIndicator());
    }
    return ProtocolEditorPage(library: library);
  }
}
