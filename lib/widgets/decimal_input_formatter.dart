import 'package:flutter/services.dart';

/// A comma becomes the point: many keyboards offer only a comma.
class DecimalInputFormatter extends TextInputFormatter {
  const DecimalInputFormatter();

  static final _disallowed = RegExp(r'[^0-9.]');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text.replaceAll(',', '.');
    final text = raw.replaceAll(_disallowed, '');
    if ('.'.allMatches(text).length > 1) return oldValue;

    final cursor = newValue.selection.baseOffset;
    if (cursor < 0 || cursor > raw.length) return TextEditingValue(text: text);
    final before =
        raw.substring(0, cursor).replaceAll(_disallowed, '').length;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: before),
    );
  }
}
