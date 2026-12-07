import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/utils/decimal_input.dart';
import 'package:furkeeper/utils/pet_validators.dart';

/// What the field holds after going from [from] to [to] in one edit.
String _type(String from, String to) => const DecimalInputFormatter()
    .formatEditUpdate(TextEditingValue(text: from), TextEditingValue(text: to))
    .text;

void main() {
  test('digits and one . or , are typed', () {
    for (final String ok in [
      '',
      '1',
      '12',
      '12.',
      '12.5',
      '12,5',
      '.5',
      '150',
    ]) {
      expect(_type('', ok), ok, reason: ok);
    }
  });

  test('letters, signs and a second separator are refused', () {
    expect(_type('12', '12a'), '12');
    expect(_type('', 'abc'), '');
    expect(_type('1.2', '1.2.'), '1.2');
    expect(_type('1,2', '1,2.3'), '1,2');
    expect(_type('', '-5'), '');
    expect(_type('', '1e3'), '');
    expect(_type('12', '12 '), '12');
  });

  test('a paste with anything else, or longer than 6, is refused whole', () {
    expect(_type('', '12.5kg'), '');
    expect(_type('3', '1234567'), '3');
    expect(_type('', '1' * 40), '');
    expect(_type('', '123.45'), '123.45'); // exactly 6
  });

  test('"12,5" stays the range gate\'s job and saves as 12.5', () {
    expect(_type('', '12,5'), '12,5');
    expect(PetValidators.parseWeight('12,5'), 12.5);
    expect(PetValidators.weight(_type('', '999')), PetValidators.weightMessage);
  });
}
