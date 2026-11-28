import 'package:furkeeper/utils/ph_places.dart';
import 'package:furkeeper/utils/text_limits.dart';

/// Edit profile (30) limits, the same numbers as the Rules (MP 11).
abstract final class ProfileLimits {
  /// `users/{uid}.phone`: `^[0-9+() -]{1,20}$`.
  static const int phone = 20;

  /// `users/{uid}.city`: 1..60 UTF-16 units (picked from the PH places list).
  static const int city = 60;
}

/// Digits, +, spaces, dashes and brackets, 1 to 20 (Rules: same pattern).
final RegExp phonePattern = RegExp(r'^[0-9+() -]{1,20}$');

/// The characters a phone field accepts while typing.
final RegExp phoneCharacters = RegExp(r'[0-9+() -]');

/// A phone as saved: trimmed; empty → null (the field is removed).
/// Doesn't check the pattern; use [phoneError] for that.
String? normalizedPhone(String? raw) {
  final String value = (raw ?? '').trim();
  return value.isEmpty ? null : value;
}

/// Null when [raw] is empty (optional) or a valid phone; else the message.
String? phoneError(String? raw) {
  final String? phone = normalizedPhone(raw);
  if (phone == null || phonePattern.hasMatch(phone)) return null;
  return 'Use digits, spaces, +, - or brackets (up to 20).';
}

/// A city as saved: trimmed and cut to [ProfileLimits.city] UTF-16 units at
/// whole characters; empty → null (the field is removed).
String? normalizedCity(String? raw) {
  final String value = fitUtf16((raw ?? '').trim(), ProfileLimits.city).trim();
  return value.isEmpty ? null : value;
}

/// BR-17 / BR-18 "HH:MM", 24-hour clock (Rules `isTime`).
final RegExp settingsTimePattern = RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$');

/// Edit profile City choices from the bundled PH places list (no free
/// text, no geocoding): Davao City once (its districts fold into it), then
/// the other cities, matching [query] (any case). Each fits the 60-unit
/// limit.
List<String> profileCityOptions([String query = '']) {
  final String q = query.trim().toLowerCase();
  final List<String> out = [];
  for (final PhPlace p in phPlaces) {
    final String city = p.region == 'Davao City' ? 'Davao City' : p.name;
    if (out.contains(city)) continue;
    if (q.isEmpty ||
        city.toLowerCase().contains(q) ||
        p.region.toLowerCase().contains(q)) {
      out.add(city);
    }
  }
  return out;
}
