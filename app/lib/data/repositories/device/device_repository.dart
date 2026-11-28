import 'package:furkeeper/utils/result.dart';

/// BR-06: at most this many devices signed in at once.
const int maxSignedInDevices = 3;

/// What [DeviceRepository.registerSignIn] did.
class DeviceSignIn {
  const DeviceSignIn({this.signedOutOldest = false});

  /// A 4th device: the oldest one was signed out. This phone shows once
  /// "We signed out your oldest device." (in-app only, extra scope a).
  final bool signedOutOldest;
}

/// The user's signed-in devices (BR-06, Master Plan 15.4 #1–3). Phase 1 is
/// enforced by the app: a revoked phone signs itself out when it sees the
/// flag. Phase 1.5 adds token revocation in a Function.
///
/// Errors come back as `AuthException` (needsOnline, needsRecentLogin,
/// unknown).
abstract class DeviceRepository {
  /// On every real sign-in (not app start): registers this phone, then, if
  /// more than [maxSignedInDevices] are signed in, revokes the oldest.
  Future<Result<DeviceSignIn>> registerSignIn(String uid);

  /// App start or resume with an existing session: updates lastSeenAt.
  /// Does nothing when this phone has no device doc yet (a session from
  /// before M10 registers at its next sign-in).
  Future<void> checkIn(String uid);

  /// True once another phone (or "Sign out of all devices") revoked this
  /// one: the app signs out with "Signed out: your account was used on a
  /// 4th device."
  Stream<bool> watchRevoked(String uid);

  /// "Sign out of all devices": revokes every device, this one too; the
  /// caller then signs out here. Needs to be online.
  Future<Result<void>> revokeAll(String uid);

  /// Plain sign-out: removes this phone's doc so it no longer counts.
  /// Best effort (errors are ignored).
  Future<void> forgetThisDevice(String uid);
}
