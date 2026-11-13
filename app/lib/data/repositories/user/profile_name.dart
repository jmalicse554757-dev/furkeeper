/// Rules: `users/{uid}.name` is a string of 1 to 50 characters.
const int maxProfileNameLength = 50;

/// Used when even the email has nothing before the @.
const String fallbackProfileName = 'FurKeeper user';

/// The name rule: trim; if empty, the part of the email before @;
/// then cut to 50 characters (by code point, so an emoji isn't split).
String normalizeProfileName(String? name, String email) {
  String result = (name ?? '').trim();
  if (result.isEmpty) result = email.split('@').first.trim();
  if (result.isEmpty) result = fallbackProfileName;

  final List<int> runes = result.runes.toList();
  if (runes.length > maxProfileNameLength) {
    result = String.fromCharCodes(runes.take(maxProfileNameLength)).trim();
  }
  return result;
}

/// The name for a profile made after sign-in (Google, or a retry after a
/// failed sign-up): sign-up draft → Auth displayName → email part.
String resolveProfileName({
  String? draftName,
  String? displayName,
  required String email,
}) {
  for (final String? candidate in [draftName, displayName]) {
    if (candidate != null && candidate.trim().isNotEmpty) {
      return normalizeProfileName(candidate, email);
    }
  }
  return normalizeProfileName(null, email);
}
