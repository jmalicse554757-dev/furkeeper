import 'package:flutter/foundation.dart';

enum SessionStatus {
  /// Not known yet (auth, profile or onboarding flag still loading).
  loading,
  signedOut,

  /// Signed in, but no profile yet or an old policy version (BR-02, BR-05).
  needsConsent,
  ready,
}

/// What the router guards and the Splash read about the session.
abstract interface class SessionState implements Listenable {
  SessionStatus get status;

  /// Signed-out users go to Log in once they've seen Welcome.
  bool get onboardingSeen;

  /// A profile exists. With needsConsent: true = new policy version (BR-05),
  /// false = no consent yet (new Google user, or a failed sign-up batch).
  bool get hasProfile;

  /// The profile's pet counter (BR-07), or null without a profile.
  int? get petCount;

  /// The profile name (for the Home greeting), or null without a profile.
  String? get profileName;
}
