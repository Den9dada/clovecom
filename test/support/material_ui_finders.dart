import 'package:clovecom/shared/fluent/widgets/fluent_tooltip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// 过渡期同时匹配 material_ui Tooltip 与 FluentTooltip。
Finder findMaterialTooltip(String message) => find.byWidgetPredicate(
  (widget) =>
      (widget is Tooltip && widget.message == message) ||
      (widget is FluentTooltip && widget.message == message),
  description: 'Tooltip/FluentTooltip "$message"',
);
