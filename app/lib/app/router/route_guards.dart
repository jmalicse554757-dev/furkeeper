import 'package:furkeeper/app/router/app_routes.dart';

/// What the router needs to know before it opens a screen.
abstract interface class RouteGuards {
  bool get isSignedIn;
  bool get hasConsented;
}

/// TODO(week2): replace with the real auth and consent state (BR-02).
class StubRouteGuards implements RouteGuards {
  const StubRouteGuards();

  @override
  bool get isSignedIn => true;

  @override
  bool get hasConsented => true;
}

const Set<String> _signedOutPaths = {
  AppPaths.splash,
  AppPaths.welcome,
  AppPaths.signUp,
  AppPaths.consent,
  AppPaths.logIn,
  AppPaths.forgotPassword,
};

/// Returns where to send the user instead, or null to continue.
///
/// TODO(week2): also send signed-in users away from the signed-out screens,
/// and start the app at Splash.
String? redirectForGuards(RouteGuards guards, String location) {
  if (!guards.isSignedIn) {
    return _signedOutPaths.contains(location) ? null : AppPaths.welcome;
  }
  if (!guards.hasConsented && location != AppPaths.consent) {
    return AppPaths.consent;
  }
  return null;
}
