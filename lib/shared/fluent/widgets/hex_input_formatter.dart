// HEX输入格式化器
//
// 当用户输入HEX字符时，每两个字符后自动添加空格。
// 例如：输入48656C6C6F -> 自动转换为 48 65 6C 6C 6F

import 'package:flutter/services.dart';

/// HEX输入格式化器
///
/// 自动在每两个十六进制字符后添加空格
class HexInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final newText = newValue.text;
    if (newText.isEmpty) return newValue;

    final cleanText = newText
        .replaceAll(' ', '')
        .replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    if (cleanText.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final buffer = StringBuffer();
    for (int i = 0; i < cleanText.length; i++) {
      if (i > 0 && i % 2 == 0) {
        buffer.write(' ');
      }
      buffer.write(cleanText[i]);
    }
    final formattedText = buffer.toString();
    return TextEditingValue(
      text: formattedText,
      selection: TextSelection.collapsed(offset: formattedText.length),
    );
  }
}
