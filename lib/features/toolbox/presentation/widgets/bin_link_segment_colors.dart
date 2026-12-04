import 'package:material_ui/material_ui.dart';

import '../../../../shared/design_system/theme/app_design_tokens.dart';

/// 从当前主题的语义数据可视化色板获取 BIN 片段区分色（浅色/深色自动适配，零硬编码）。
Color binLinkSegmentColor(int index, {AppDesignTokens? tokens}) =>
    (tokens ?? AppDesignTokens.fallbackLight).dataColorAt(index);
