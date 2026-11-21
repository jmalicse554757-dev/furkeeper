import 'package:furkeeper/utils/pet_validators.dart';

/// M4 limits, the same as `validRecord` in firestore.rules. Text limits are
/// UTF-16 units (an emoji counts 2), like Rules `size()`.
abstract final class RecordLimits {
  static const int title = 60;
  static const int product = 60;
  static const int lotNo = 30;
  static const int clinicName = 80;
  static const int vetName = 60;
  static const int notes = 500;

  /// BR-16: photos per record (on the phone).
  static const int photos = 3;
}

/// Checks for the Add / Edit record form. Each returns the error text, or
/// null when the value is fine.
abstract final class RecordValidators {
  static String? title(String value) =>
      value.trim().isEmpty ? 'Please enter a name.' : null;

  /// BR-11: the date given can't be after today.
  static String? dateGiven(DateTime? value, DateTime today) {
    if (value == null) return 'Please pick the date given.';
    if (value.isAfter(today)) return "The date given can't be in the future.";
    return null;
  }

  /// BR-12: the next due date must be after the date given.
  static String? nextDue(DateTime? value, DateTime? dateGiven) {
    if (value == null || dateGiven == null) return null;
    if (!value.isAfter(dateGiven)) {
      return 'The next due date must be after the date given.';
    }
    return null;
  }

  /// Required for a weight record; optional otherwise.
  static String? weight(String value, {required bool required}) {
    if (required && value.trim().isEmpty) return 'Please enter the weight.';
    return PetValidators.weight(value);
  }
}
