import 'package:flutter/services.dart';

/// Weight typing (AUDIT H1): digits and at most one `.` or `,`, at most
/// [maxLength] characters. Any other edit (a letter, a second separator, a
/// long or mixed paste) is refused whole and the field keeps its old text.
/// The range check stays with `PetValidators.weight`.
class DecimalInputFormatter extends TextInputFormatter {
  const DecimalInputFormatter({this.maxLength = 6});

  final int maxLength;

  static final RegExp _allowed = RegExp(r'^\d*[.,]?\d*$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final String text = newValue.text;
    if (text.length <= maxLength && _allowed.hasMatch(text)) return newValue;
    return oldValue;
  }
}
