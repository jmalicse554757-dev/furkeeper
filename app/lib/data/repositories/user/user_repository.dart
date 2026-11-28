import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/user/user_firestore_mapping.dart';
import 'package:furkeeper/utils/result.dart';

/// What we know about `users/{uid}` right now.
sealed class ProfileState {
  const ProfileState();
}

/// Not known yet: nothing read, or "missing" but only from the phone's
/// cache (the server may still have it). Never treat this as missing.
final class ProfileLoading extends ProfileState {
  const ProfileLoading();
}

/// The server says there's no profile: the user hasn't consented yet.
final class ProfileMissing extends ProfileState {
  const ProfileMissing();
}

final class ProfilePresent extends ProfileState {
  const ProfilePresent(this.profile);

  final UserProfile profile;
}

/// The single source of truth for the user's profile and consents.
///
/// The Consent screen only gives the 2 required ticks; this repository
/// fills crash/tips (false at sign-up, current settings for BR-05).
abstract class UserRepository {
  Stream<ProfileState> watchProfile(String uid);

  /// BR-02: the consent and the profile in one batch. Optional consents
  /// start off (crash = false, tips = false) in both docs.
  Future<Result<void>> createProfileWithConsent({
    required String uid,
    required String name,
    required String email,
    required bool terms,
    required bool dataProcessing,
  });

  /// BR-05: a consent for the current policy version, copying the user's
  /// current settings.crash/tips, plus a policyVersion update. Settings
  /// stay as they are. Uses the latest profile from [watchProfile].
  Future<Result<void>> acceptPolicy({
    required String uid,
    required bool terms,
    required bool dataProcessing,
  });

  /// M8 (BR-27): `settings.buddy` = "mochi" or "none". Offline it stays
  /// queued (the phone already shows it) and still returns ok.
  Future<Result<void>> setBuddy({required String uid, required String buddy});

  /// M10 Edit profile (30): name (trimmed, 1–50 UTF-16), phone (pattern
  /// `^[0-9+() -]{1,20}$`) and city (≤ 60); a null or empty phone/city
  /// removes the field. Bad values → `invalidProfile`, nothing saved.
  /// Offline it stays queued and returns ok, like [setBuddy].
  Future<Result<void>> updateProfile({
    required String uid,
    required String name,
    String? phone,
    String? city,
  });

  /// M10 Profile → Reminders: `settings.remindAt` / `quietFrom` /
  /// `quietTo` ("HH:MM"); null = unchanged. Queued offline like [setBuddy].
  Future<Result<void>> setReminderTimes({
    required String uid,
    String? remindAt,
    String? quietFrom,
    String? quietTo,
  });

  /// BR-34 (Privacy and your data 28): the switch and its consentChanges
  /// log in one batch. Queued offline like [setBuddy].
  Future<Result<void>> setOptionalConsent({
    required String uid,
    required OptionalConsent consent,
    required bool value,
  });

  /// BR-36 Delete account: `deletionRequestedAt` = server time. Online
  /// only (never queued): offline → `needsOnline`; Rules refusal (sign-in
  /// older than 5 minutes) → `needsRecentLogin`. The caller checks the
  /// recent sign-in first.
  Future<Result<void>> requestDeletion(String uid);

  /// BR-36: a sign-in during the grace period removes the request (may
  /// queue offline; the purge script also skips anyone who signed in
  /// after asking).
  Future<Result<void>> cancelDeletion(String uid);

  /// After a verifyBeforeUpdateEmail link is opened, the sign-in token
  /// carries the new email: copy it into `users/{uid}.email` (Rules allow
  /// only the token's email). Queued offline like [setBuddy].
  Future<Result<void>> syncEmail({required String uid, required String email});

  /// When the user agreed to policy [version] (Privacy and your data 28),
  /// or null when unknown.
  Future<DateTime?> consentAcceptedAt({
    required String uid,
    required String version,
  });
}
