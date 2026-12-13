import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/text_limits.dart';

/// BR-08 limits, the same as `validPet` in firestore.rules. Text limits are
/// UTF-16 units (an emoji counts 2), like Rules `size()`.
abstract final class PetLimits {
  static const int name = 30;
  static const int otherSpecies = 40;
  static const int breed = 50;
  static const int allergies = 200;
  static const double minWeightKg = 0.05;
  static const double maxWeightKg = 150;
}

/// Checks for the Add pet / Edit pet form. Each returns the error text, or
/// null when the value is fine.
abstract final class PetValidators {
  static String? name(String value) =>
      value.trim().isEmpty ? 'Please enter a name.' : null;

  /// The kind typed in for "Other": required (1+ char after trimming) only
  /// when [species] is [Species.other]. Optional for every other species.
  static String? otherSpecies(Species? species, String value) =>
      species == Species.other && value.trim().isEmpty
      ? 'Please say what kind of pet.'
      : null;

  /// The weight typed in kg ("12.5", "12,5" or "12"), or null when it's
  /// empty or not a number.
  static double? parseWeight(String value) {
    final String text = value.trim().replaceAll(',', '.');
    if (text.isEmpty) return null;
    if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(text)) return null;
    return double.tryParse(text);
  }

  static const String weightMessage = 'Enter a weight from 0.05 to 150 kg.';

  /// Optional: empty is fine.
  static String? weight(String value) {
    if (value.trim().isEmpty) return null;
    final double? kg = parseWeight(value);
    if (kg == null ||
        kg < PetLimits.minWeightKg ||
        kg > PetLimits.maxWeightKg) {
      return weightMessage;
    }
    return null;
  }

  /// Oldest birthday the form takes: the same limit as the picker.
  static const int maxAgeYears = 40;

  /// BR-08: not after today, and not more than [maxAgeYears] ago. Optional
  /// (many adopted pets have none).
  static String? birthday(DateTime? date, DateTime now) {
    if (date == null) return null;
    final DateTime day = DateTime(date.year, date.month, date.day);
    final DateTime today = DateTime(now.year, now.month, now.day);
    if (day.isAfter(today)) return "Birthday can't be in the future.";
    final DateTime oldest = DateTime(
      today.year - maxAgeYears,
      today.month,
      today.day,
    );
    if (day.isBefore(oldest)) {
      return "Birthday can't be more than $maxAgeYears years ago.";
    }
    return null;
  }

  /// The name as saved: trimmed and cut to the limit at whole characters.
  static String nameValue(String value) =>
      fitUtf16(value.trim(), PetLimits.name);

  /// An optional text as saved: trimmed, cut to [maxUnits] at whole
  /// characters; empty → null (removed, never "").
  static String? optionalText(String value, int maxUnits) {
    final String text = fitUtf16(value.trim(), maxUnits).trim();
    return text.isEmpty ? null : text;
  }
}
