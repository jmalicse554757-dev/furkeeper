import 'package:furkeeper/data/models/user_profile.dart';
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
}
