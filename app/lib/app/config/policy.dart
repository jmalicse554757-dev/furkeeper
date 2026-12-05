import 'package:flutter/foundation.dart';

/// The Privacy Policy and Terms version users accept (committed).
///
/// It is also the consent document id, `users/{uid}/consents/{version}`,
/// so it must match the Rules id format [policyVersionPattern].
/// Raising it sends every user back to the Consent screen (BR-05).
/// Never lower it: consents are create-only, so a user who accepted a newer
/// version could not accept an older one again.
const String kBasePolicyVersion = '2026-11-12';

/// Same as the Rules: `version.matches('^[A-Za-z0-9._-]{1,40}$')`.
final RegExp policyVersionPattern = RegExp(r'^[A-Za-z0-9._-]{1,40}$');

/// Debug-only test hook for BR-05, e.g.
/// `--dart-define=POLICY_VERSION_OVERRIDE=2026-11-13-test`.
const String _override = String.fromEnvironment('POLICY_VERSION_OVERRIDE');

/// The version the app asks for: [kBasePolicyVersion], or in debug builds a
/// valid POLICY_VERSION_OVERRIDE. Release builds ignore the override.
/// Read once at startup (main_dev.dart), so a bad override fails right away.
final String currentPolicyVersion = resolvePolicyVersion(
  override: _override,
  debug: kDebugMode,
);

/// Picks the policy version. Throws [StateError] for an invalid override in
/// a debug build.
String resolvePolicyVersion({required String override, required bool debug}) {
  if (!debug || override.isEmpty) return kBasePolicyVersion;
  if (!policyVersionPattern.hasMatch(override)) {
    throw StateError(
      'POLICY_VERSION_OVERRIDE must match ^[A-Za-z0-9._-]{1,40}\$ '
      '(the Rules consent id format).',
    );
  }
  return override;
}

/// BR-05: [stored] (the user's accepted version) counts as accepted when it
/// is the app's version or newer. Versions start with the release date
/// (`yyyy-mm-dd`, optional suffix), so text order is date order. A newer
/// stored version (accepted in a newer app) must never be asked again or
/// written back to the older one (Freebuff F17). Empty = never accepted.
bool policyAccepted(String stored, [String? app]) {
  final String current = app ?? currentPolicyVersion;
  return stored.isNotEmpty && stored.compareTo(current) >= 0;
}

/// Placeholder until Joshua sends the real privacy officer address
/// (M10_screens.md: "Contact our privacy officer" → mailto). The one copy:
/// Privacy and your data (28) and the Privacy Policy ({privacyEmail}) use it.
const String privacyOfficerEmail = 'privacy@furkeeper.example';
