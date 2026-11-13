import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';

/// Screens for signed-out users.
const Set<String> signedOutPaths = {
  AppPaths.welcome,
  AppPaths.signUp,
  AppPaths.logIn,
  AppPaths.forgotPassword,
};

/// Screens a ready user is sent away from.
const Set<String> authFlowPaths = {...signedOutPaths, AppPaths.consent};

/// Debug-only routes; open in every state.
const Set<String> devPaths = {AppPaths.gallery, AppPaths.themePreview};

/// Open in every state: the legal pages (linked from Consent before an
/// account exists) and the debug routes.
const Set<String> alwaysOpenPaths = {
  AppPaths.legalTerms,
  AppPaths.legalPrivacy,
  ...devPaths,
};

/// Where to send the user instead of [location], or null to stay.
///
/// - `/splash` is never redirected: the Splash moves on by itself after
///   its 2 s and once the session is known (Decisions Log 2026-11-13).
/// - loading: no redirect anywhere (the app starts on Splash; mid-flow
///   loading, for example right after Create account, must not bounce).
/// - signedOut: the 4 signed-out screens, plus /consent while a sign-up
///   draft exists; anything else → Log in (or Welcome on first launch).
/// - needsConsent: only /consent (BR-02, BR-05).
/// - ready: the sign-up and log-in screens → Home, except /consent while
///   Create account is [signUpFinishing] (Consent then goes to Add pet).
///
/// The Rules protect the data; these guards only steer the screens.
String? redirectFor(
  SessionState session, {
  required bool hasSignUpDraft,
  required String location,
  bool signUpFinishing = false,
}) {
  if (location == AppPaths.splash || alwaysOpenPaths.contains(location)) {
    return null;
  }

  switch (session.status) {
    case SessionStatus.loading:
      return null;
    case SessionStatus.signedOut:
      if (signedOutPaths.contains(location)) return null;
      if (location == AppPaths.consent && hasSignUpDraft) return null;
      return session.onboardingSeen ? AppPaths.logIn : AppPaths.welcome;
    case SessionStatus.needsConsent:
      return location == AppPaths.consent ? null : AppPaths.consent;
    case SessionStatus.ready:
      if (location == AppPaths.consent && signUpFinishing) return null;
      return authFlowPaths.contains(location) ? AppPaths.home : null;
  }
}
