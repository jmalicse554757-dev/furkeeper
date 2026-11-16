import 'package:furkeeper/utils/text_limits.dart';

/// Rules: `users/{uid}.name` size() is 1 to 50. size() counts UTF-16 units,
/// so an emoji like 🐶 counts as 2 (see utils/text_limits.dart).
const int maxProfileNameLength = 50;

/// Used when even the email has nothing before the @.
const String fallbackProfileName = 'FurKeeper user';

/// The name rule: trim; if empty, the part of the email before @; then cut
/// to 50 UTF-16 units at a whole character (never half an emoji).
String normalizeProfileName(String? name, String email) {
  String result = (name ?? '').trim();
  if (result.isEmpty) result = email.split('@').first.trim();
  if (result.isEmpty) result = fallbackProfileName;
  return fitUtf16(result, maxProfileNameLength).trim();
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
