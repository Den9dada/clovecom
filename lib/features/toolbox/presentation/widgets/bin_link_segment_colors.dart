import 'package:flutter/widgets.dart';

import '../../../../shared/fluent/fluent.dart';

/// 从当前主题的语义数据可视化色板获取 BIN 片段区分色（浅色/深色自动适配，零硬编码）。
Color binLinkSegmentColor(int index, {FluentDesignTokens? tokens}) =>
    (tokens ?? FluentDesignTokens.fallbackLight).dataColorAt(index);
