import 'package:clovecom/shared/fluent/widgets/fluent_tooltip.dart';
import 'package:flutter_test/flutter_test.dart';

/// 匹配 FluentTooltip 提示文案（保留旧函数名兼容既有测试调用）。
Finder findMaterialTooltip(String message) => find.byWidgetPredicate(
  (widget) => widget is FluentTooltip && widget.message == message,
  description: 'FluentTooltip "$message"',
);
