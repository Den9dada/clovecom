import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Flutter 的内置查找器使用 SDK 中的 Tooltip 类型。
Finder findMaterialTooltip(String message) => find.byWidgetPredicate(
  (widget) => widget is Tooltip && widget.message == message,
  description: 'material_ui Tooltip "$message"',
);
