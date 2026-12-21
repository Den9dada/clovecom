import 'package:flutter/widgets.dart';

import '../theme/fluent_tokens.dart';

/// 左右/上下自适应分栏视图。
class ToolSplitView extends StatelessWidget {
  const ToolSplitView({
    super.key,
    required this.controls,
    required this.result,
    this.controlsWidth = 320,
    this.compactBreakpoint = 860,
    this.compactResultFlex = 2,
  });

  final Widget controls;
  final Widget result;
  final double controlsWidth;
  final double compactBreakpoint;
  final int compactResultFlex;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < compactBreakpoint;
        return Flex(
          direction: compact ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              flex: compact ? 1 : 0,
              fit: FlexFit.tight,
              child: SizedBox(
                width: compact ? null : controlsWidth,
                child: controls,
              ),
            ),
            const SizedBox(width: FluentSpacing.s8, height: FluentSpacing.s8),
            Expanded(flex: compact ? compactResultFlex : 1, child: result),
          ],
        );
      },
    );
  }
}
