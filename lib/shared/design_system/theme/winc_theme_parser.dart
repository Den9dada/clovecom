import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'winc_themes.dart';

/// Winc 自定义主题 JSON 解析结果。
@immutable
class WincThemeParseResult {
  const WincThemeParseResult({required this.theme, this.warnings = const []});

  final WincThemeDefinition theme;
  final List<String> warnings;
}

/// 去除 JSONC 注释（`//`、`/* ... */`）与尾随逗号，使其可被标准 `jsonDecode` 解析。
String stripJsoncCommentsAndTrailingCommas(String input) {
  final buffer = StringBuffer();
  var i = 0;
  var inString = false;
  var escaped = false;
  final length = input.length;

  while (i < length) {
    final ch = input[i];
    if (inString) {
      buffer.write(ch);
      if (escaped) {
        escaped = false;
      } else if (ch == r'\') {
        escaped = true;
      } else if (ch == '"') {
        inString = false;
      }
      i++;
      continue;
    }

    if (ch == '"') {
      inString = true;
      buffer.write(ch);
      i++;
      continue;
    }

    if (ch == '/' && i + 1 < length) {
      final next = input[i + 1];
      if (next == '/') {
        i += 2;
        while (i < length && input[i] != '\n' && input[i] != '\r') {
          i++;
        }
        continue;
      }
      if (next == '*') {
        i += 2;
        while (i + 1 < length && !(input[i] == '*' && input[i + 1] == '/')) {
          i++;
        }
        i = (i + 1 < length) ? i + 2 : length;
        continue;
      }
    }

    buffer.write(ch);
    i++;
  }

  // 移除对象或数组结束符前的尾随逗号（跳过字符串内部）。
  final withoutComments = buffer.toString();
  final out = StringBuffer();
  inString = false;
  escaped = false;
  final len = withoutComments.length;

  for (var j = 0; j < len; j++) {
    final ch = withoutComments[j];
    if (inString) {
      out.write(ch);
      if (escaped) {
        escaped = false;
      } else if (ch == r'\') {
        escaped = true;
      } else if (ch == '"') {
        inString = false;
      }
      continue;
    }
    if (ch == '"') {
      inString = true;
      out.write(ch);
      continue;
    }
    if (ch == ',') {
      var k = j + 1;
      while (k < len && _isWhitespace(withoutComments.codeUnitAt(k))) {
        k++;
      }
      if (k < len &&
          (withoutComments[k] == '}' || withoutComments[k] == ']')) {
        continue;
      }
    }
    out.write(ch);
  }
  return out.toString();
}

bool _isWhitespace(int codeUnit) =>
    codeUnit == 0x20 || codeUnit == 0x09 || codeUnit == 0x0A || codeUnit == 0x0D;

/// 解析 Winc `#RGB` 或 `#RRGGBB` 十六进制颜色字符串。
Color? parseWincHexColor(Object? raw) {
  if (raw is! String) return null;
  final text = raw.trim();
  if (!text.startsWith('#')) return null;
  final hex = text.substring(1);
  if (hex.length == 3) {
    final r = int.tryParse(hex[0], radix: 16);
    final g = int.tryParse(hex[1], radix: 16);
    final b = int.tryParse(hex[2], radix: 16);
    if (r == null || g == null || b == null) return null;
    return Color.fromARGB(0xFF, r * 17, g * 17, b * 17);
  }
  if (hex.length == 6) {
    final rgb = int.tryParse(hex, radix: 16);
    if (rgb == null) return null;
    return Color(0xFF000000 | rgb);
  }
  return null;
}

/// 解析 Winc 自定义主题 JSON/JSONC 文本。
///
/// 兼容 Winc 原生格式（`name`、`base`、`dark`、`tintedTab`、`colors` 嵌套对象），
/// 同时容错支持 `snake_case` 键名、扁平顶层颜色字段以及 `syntax`/`ansi` 数组写法。
/// 顶层非 JSON 对象或语法损坏时抛出 [FormatException]；单个字段非法时回退到 `base`
/// 并在 [WincThemeParseResult.warnings] 中记录告警。
WincThemeParseResult parseWincThemeJson(
  String source, {
  required String id,
  int revision = 0,
}) {
  final cleaned = stripJsoncCommentsAndTrailingCommas(source);
  final Object? decoded;
  try {
    decoded = jsonDecode(cleaned);
  } on FormatException catch (error) {
    throw FormatException('主题「$id」JSON 语法错误：${error.message}');
  }
  if (decoded is! Map<String, dynamic>) {
    throw FormatException('主题「$id」根节点必须是 JSON 对象');
  }

  final warnings = <String>[];

  // 1. 解析 base 与 dark（严格对齐 Winc custom.rs 回退逻辑）
  WincThemeDefinition? baseTheme;
  final rawBase = decoded['base'];
  if (rawBase != null) {
    if (rawBase is String && rawBase.trim().isNotEmpty) {
      baseTheme = findBuiltInWincTheme(rawBase.trim());
      if (baseTheme == null) {
        warnings.add('base「$rawBase」不是已知内置主题，已回退默认基准');
      }
    } else {
      warnings.add('base 必须是字符串，已忽略');
    }
  }

  bool dark;
  final rawDark = decoded['dark'];
  if (rawDark is bool) {
    dark = rawDark;
  } else {
    if (rawDark != null) {
      warnings.add('dark 必须是布尔值，已回退基准值');
    }
    dark = baseTheme?.isDark ?? false;
  }

  final resolvedBase = baseTheme ?? defaultWincTheme(dark: dark);

  // 2. 解析显示名
  String name = id;
  final rawName = decoded['name'];
  if (rawName is String && rawName.trim().isNotEmpty) {
    name = rawName.trim();
  } else if (rawName != null) {
    warnings.add('name 必须是非空字符串，已回退为文件名「$id」');
  }

  // 3. 解析 tintedTab / tinted_tab
  bool tintedTab = resolvedBase.tokens.tintedTab;
  final rawTinted = _pick(decoded, const ['tintedTab', 'tinted_tab']);
  if (rawTinted is bool) {
    tintedTab = rawTinted;
  } else if (rawTinted != null) {
    warnings.add('tintedTab 必须是布尔值，已回退基准值');
  }

  // 4. 解析 colors（优先读 colors 子对象，也容错读取顶层扁平颜色字段）
  final Map<String, dynamic> colorsMap;
  final rawColors = decoded['colors'];
  if (rawColors == null) {
    colorsMap = decoded;
  } else if (rawColors is Map<String, dynamic>) {
    colorsMap = rawColors;
  } else {
    warnings.add('colors 必须是对象，已使用基准配色');
    colorsMap = const <String, dynamic>{};
  }

  Color pickColor(
    List<String> keys,
    Color fallback,
    String pathLabel,
  ) {
    final raw = _pick(colorsMap, keys);
    if (raw == null) return fallback;
    final parsed = parseWincHexColor(raw);
    if (parsed == null) {
      warnings.add('$pathLabel 色值「$raw」无效（需为 #RGB 或 #RRGGBB），已回退基准值');
      return fallback;
    }
    return parsed;
  }

  final baseTokens = resolvedBase.tokens;

  // 5. 解析 gutter
  var gutterNormal = baseTokens.gutterNormal;
  var gutterCurrent = baseTokens.gutterCurrent;
  final rawGutter = colorsMap['gutter'];
  if (rawGutter is Map<String, dynamic>) {
    gutterNormal = _pickColorFromMap(
      rawGutter,
      const ['normal'],
      gutterNormal,
      'colors.gutter.normal',
      warnings,
    );
    gutterCurrent = _pickColorFromMap(
      rawGutter,
      const ['current'],
      gutterCurrent,
      'colors.gutter.current',
      warnings,
    );
  } else if (rawGutter is List) {
    if (rawGutter.isNotEmpty) {
      gutterNormal = _parseIndexedColor(
        rawGutter[0],
        gutterNormal,
        'colors.gutter[0]',
        warnings,
      );
    }
    if (rawGutter.length >= 2) {
      gutterCurrent = _parseIndexedColor(
        rawGutter[1],
        gutterCurrent,
        'colors.gutter[1]',
        warnings,
      );
    }
  } else if (rawGutter != null) {
    warnings.add('colors.gutter 必须是对象或数组，已回退基准值');
  }

  // 6. 解析 git
  var gitModified = baseTokens.gitModified;
  var gitAdded = baseTokens.gitAdded;
  var gitDeleted = baseTokens.gitDeleted;
  var gitConflict = baseTokens.gitConflict;
  final rawGit = colorsMap['git'];
  if (rawGit is Map<String, dynamic>) {
    gitModified = _pickColorFromMap(
      rawGit,
      const ['modified'],
      gitModified,
      'colors.git.modified',
      warnings,
    );
    gitAdded = _pickColorFromMap(
      rawGit,
      const ['added'],
      gitAdded,
      'colors.git.added',
      warnings,
    );
    gitDeleted = _pickColorFromMap(
      rawGit,
      const ['deleted'],
      gitDeleted,
      'colors.git.deleted',
      warnings,
    );
    gitConflict = _pickColorFromMap(
      rawGit,
      const ['conflict'],
      gitConflict,
      'colors.git.conflict',
      warnings,
    );
  } else if (rawGit is List) {
    final defaults = [gitModified, gitAdded, gitDeleted, gitConflict];
    for (var i = 0; i < 4 && i < rawGit.length; i++) {
      defaults[i] = _parseIndexedColor(
        rawGit[i],
        defaults[i],
        'colors.git[$i]',
        warnings,
      );
    }
    gitModified = defaults[0];
    gitAdded = defaults[1];
    gitDeleted = defaults[2];
    gitConflict = defaults[3];
  } else if (rawGit != null) {
    warnings.add('colors.git 必须是对象或数组，已回退基准值');
  }

  // 7. 解析 syntax[10]
  final syntax = List<Color>.of(baseTokens.syntax);
  final rawSyntax = colorsMap['syntax'];
  if (rawSyntax is Map<String, dynamic>) {
    const syntaxKeys = <List<String>>[
      ['text', 'plain'],
      ['keyword'],
      ['type', 'builtin', 'builtIn'],
      ['string'],
      ['number'],
      ['comment'],
      ['function'],
      ['decorator'],
      ['property'],
      ['interpolation', 'interp', 'operator'],
    ];
    for (var i = 0; i < syntaxKeys.length; i++) {
      syntax[i] = _pickColorFromMap(
        rawSyntax,
        syntaxKeys[i],
        syntax[i],
        'colors.syntax.${syntaxKeys[i].first}',
        warnings,
      );
    }
  } else if (rawSyntax is List) {
    for (var i = 0; i < syntax.length && i < rawSyntax.length; i++) {
      syntax[i] = _parseIndexedColor(
        rawSyntax[i],
        syntax[i],
        'colors.syntax[$i]',
        warnings,
      );
    }
  } else if (rawSyntax != null) {
    warnings.add('colors.syntax 必须是对象或数组，已回退基准值');
  }

  // 8. 解析 ansi[16]
  final ansi = List<Color>.of(baseTokens.ansi);
  final rawAnsi = colorsMap['ansi'];
  if (rawAnsi is Map<String, dynamic>) {
    const ansiKeys = <List<String>>[
      ['black'],
      ['red'],
      ['green'],
      ['yellow'],
      ['blue'],
      ['magenta'],
      ['cyan'],
      ['white'],
      ['brightBlack', 'bright_black'],
      ['brightRed', 'bright_red'],
      ['brightGreen', 'bright_green'],
      ['brightYellow', 'bright_yellow'],
      ['brightBlue', 'bright_blue'],
      ['brightMagenta', 'bright_magenta'],
      ['brightCyan', 'bright_cyan'],
      ['brightWhite', 'bright_white'],
    ];
    for (var i = 0; i < ansiKeys.length; i++) {
      ansi[i] = _pickColorFromMap(
        rawAnsi,
        ansiKeys[i],
        ansi[i],
        'colors.ansi.${ansiKeys[i].first}',
        warnings,
      );
    }
  } else if (rawAnsi is List) {
    for (var i = 0; i < ansi.length && i < rawAnsi.length; i++) {
      ansi[i] = _parseIndexedColor(
        rawAnsi[i],
        ansi[i],
        'colors.ansi[$i]',
        warnings,
      );
    }
  } else if (rawAnsi != null) {
    warnings.add('colors.ansi 必须是对象或数组，已回退基准值');
  }

  final tokens = WincThemeTokens(
    dark: dark,
    tintedTab: tintedTab,
    frame: pickColor(const ['frame'], baseTokens.frame, 'colors.frame'),
    card: pickColor(const ['card'], baseTokens.card, 'colors.card'),
    popup: pickColor(const ['popup'], baseTokens.popup, 'colors.popup'),
    text: pickColor(const ['text'], baseTokens.text, 'colors.text'),
    textMuted: pickColor(
      const ['textMuted', 'text_muted'],
      baseTokens.textMuted,
      'colors.textMuted',
    ),
    textDim: pickColor(
      const ['textDim', 'text_dim'],
      baseTokens.textDim,
      'colors.textDim',
    ),
    accent: pickColor(const ['accent'], baseTokens.accent, 'colors.accent'),
    accentFill: pickColor(
      const ['accentFill', 'accent_fill'],
      baseTokens.accentFill,
      'colors.accentFill',
    ),
    selection: pickColor(
      const ['selection'],
      baseTokens.selection,
      'colors.selection',
    ),
    gutterNormal: gutterNormal,
    gutterCurrent: gutterCurrent,
    error: pickColor(const ['error'], baseTokens.error, 'colors.error'),
    warning: pickColor(const ['warning'], baseTokens.warning, 'colors.warning'),
    gitModified: gitModified,
    gitAdded: gitAdded,
    gitDeleted: gitDeleted,
    gitConflict: gitConflict,
    syntax: List<Color>.unmodifiable(syntax),
    ansi: List<Color>.unmodifiable(ansi),
  );

  final theme = WincThemeDefinition(
    id: id,
    name: name,
    series: WincThemeSeries.custom,
    tokens: tokens,
    isCustom: true,
    baseId: resolvedBase.id,
    adjustments: dark == resolvedBase.isDark ? resolvedBase.adjustments : null,
    revision: revision,
  );

  return WincThemeParseResult(
    theme: theme,
    warnings: List<String>.unmodifiable(warnings),
  );
}

Object? _pick(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    if (map.containsKey(key)) return map[key];
  }
  return null;
}

Color _pickColorFromMap(
  Map<String, dynamic> map,
  List<String> keys,
  Color fallback,
  String pathLabel,
  List<String> warnings,
) {
  final raw = _pick(map, keys);
  if (raw == null) return fallback;
  final parsed = parseWincHexColor(raw);
  if (parsed == null) {
    warnings.add('$pathLabel 色值「$raw」无效（需为 #RGB 或 #RRGGBB），已回退基准值');
    return fallback;
  }
  return parsed;
}

Color _parseIndexedColor(
  Object? raw,
  Color fallback,
  String pathLabel,
  List<String> warnings,
) {
  if (raw == null) return fallback;
  final parsed = parseWincHexColor(raw);
  if (parsed == null) {
    warnings.add('$pathLabel 色值「$raw」无效（需为 #RGB 或 #RRGGBB），已回退基准值');
    return fallback;
  }
  return parsed;
}
