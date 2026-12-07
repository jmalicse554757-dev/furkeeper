/// Light client-side checks for the account forms. Firebase is still the
/// truth (BR-03): these only catch typos before a request.
abstract final class Validators {
  /// Rules: `users/{uid}.name` is 1 to 50 characters.
  static const int maxNameLength = 50;

  /// Longest address email allows (RFC 5321); Firebase Auth refuses more.
  static const int maxEmailLength = 254;

  /// A soft cap: long enough for any passphrase or password manager.
  static const int maxPasswordLength = 128;

  static const String passwordHelp =
      '8+ characters, with a lowercase letter and a number.';

  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _lowercase = RegExp('[a-z]');
  static final RegExp _digit = RegExp('[0-9]');

  static bool isBlank(String? value) => value == null || value.trim().isEmpty;

  static bool looksLikeEmail(String value) => _email.hasMatch(value.trim());

  /// Same rule as the Firebase password policy (Require mode): 8+ characters,
  /// a lowercase letter and a number.
  static bool meetsPasswordPolicy(String value) =>
      value.length >= 8 && _lowercase.hasMatch(value) && _digit.hasMatch(value);

  /// The live checklist under a new password (B2), in the policy's order.
  static List<({String label, bool met})> passwordChecks(String value) => [
    (label: '8+ characters', met: value.length >= 8),
    (label: 'A lowercase letter', met: _lowercase.hasMatch(value)),
    (label: 'A number', met: _digit.hasMatch(value)),
  ];

  /// Null when fine, otherwise the message to show under the field.
  static String? name(String value) =>
      isBlank(value) ? 'Please enter your name.' : null;

  static String? email(String value) {
    if (isBlank(value)) return 'Please enter your email.';
    if (!looksLikeEmail(value)) return 'Please check your email address.';
    return null;
  }

  static String? newPassword(String value) =>
      meetsPasswordPolicy(value) ? null : passwordHelp;

  /// Log in only checks that something was typed.
  static String? password(String value) =>
      value.isEmpty ? 'Please enter your password.' : null;
}
