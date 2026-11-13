import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_router.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/router/route_guards.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/dev/screen_gallery_screen.dart';

import '../../helpers/fake_session.dart';

/// Every routed screen (32 prototype screens + My pets + dev routes),
/// as a real location such as /pets/demo.
List<String> _allLocations() {
  final GoRouter router = createAppRouter(
    session: FakeSession(),
    signUpDraft: SignUpDraft(),
    includeDevRoutes: true,
  );
  addTearDown(router.dispose);
  return [
    for (final GalleryEntry entry in [...galleryScreens, ...galleryExtras])
      if (entry.routeName != null)
        router.namedLocation(entry.routeName!, pathParameters: entry.params),
    AppPaths.gallery,
  ];
}

const Set<String> _appScreens = {
  AppPaths.home,
  AppPaths.pets,
  AppPaths.vets,
  AppPaths.profile,
  AppPaths.addPet,
  AppPaths.addRecord,
};

/// What the table in the 2C plan says, written out per category.
String? _expected(
  SessionStatus status,
  String location, {
  required bool draft,
  required bool seen,
}) {
  if (location == AppPaths.splash || devPaths.contains(location)) return null;
  final bool isAuthFlow = authFlowPaths.contains(location);
  switch (status) {
    case SessionStatus.loading:
      return null;
    case SessionStatus.signedOut:
      if (signedOutPaths.contains(location)) return null;
      if (location == AppPaths.consent && draft) return null;
      return seen ? AppPaths.logIn : AppPaths.welcome;
    case SessionStatus.needsConsent:
      return location == AppPaths.consent ? null : AppPaths.consent;
    case SessionStatus.ready:
      return isAuthFlow ? AppPaths.home : null;
  }
}

void main() {
  test('the table covers every routed screen', () {
    final List<String> locations = _allLocations();
    // 28 routed prototype screens (32 minus 4 state widgets),
    // My pets, Theme preview and the gallery.
    expect(locations, hasLength(28 + 3));
    expect(locations, containsAll(<String>[..._appScreens, ...devPaths]));
  });

  group('every status × every route', () {
    for (final SessionStatus status in SessionStatus.values) {
      for (final bool draft in [false, true]) {
        for (final bool seen in [false, true]) {
          test('${status.name}, draft=$draft, seen=$seen', () {
            final FakeSession session = FakeSession(
              status: status,
              onboardingSeen: seen,
            );
            for (final String location in _allLocations()) {
              expect(
                redirectFor(session, hasSignUpDraft: draft, location: location),
                _expected(status, location, draft: draft, seen: seen),
                reason: location,
              );
            }
          });
        }
      }
    }
  });

  group('spot checks', () {
    String? go(
      SessionStatus status,
      String location, {
      bool draft = false,
      bool seen = true,
    }) => redirectFor(
      FakeSession(status: status, onboardingSeen: seen),
      hasSignUpDraft: draft,
      location: location,
    );

    test('Splash is never redirected', () {
      for (final SessionStatus status in SessionStatus.values) {
        expect(go(status, AppPaths.splash), isNull);
      }
    });

    test('debug gallery is open in every state', () {
      for (final SessionStatus status in SessionStatus.values) {
        expect(go(status, AppPaths.gallery), isNull);
        expect(go(status, AppPaths.themePreview), isNull);
      }
    });

    test('signed out: Consent only with a draft', () {
      expect(go(SessionStatus.signedOut, AppPaths.consent), AppPaths.logIn);
      expect(
        go(SessionStatus.signedOut, AppPaths.consent, draft: true),
        isNull,
      );
    });

    test('signed out: app screens → Log in, or Welcome on first launch', () {
      expect(go(SessionStatus.signedOut, AppPaths.home), AppPaths.logIn);
      expect(
        go(SessionStatus.signedOut, '/pets/demo', seen: false),
        AppPaths.welcome,
      );
    });

    test('needsConsent: everything → Consent', () {
      expect(go(SessionStatus.needsConsent, AppPaths.home), AppPaths.consent);
      expect(go(SessionStatus.needsConsent, AppPaths.logIn), AppPaths.consent);
      expect(go(SessionStatus.needsConsent, AppPaths.consent), isNull);
    });

    test('ready: sign-up and log-in screens → Home', () {
      for (final String path in authFlowPaths) {
        expect(go(SessionStatus.ready, path), AppPaths.home, reason: path);
      }
      expect(go(SessionStatus.ready, '/records/demo/demo'), isNull);
    });

    test('loading: no redirect, even mid sign-up on Consent', () {
      expect(go(SessionStatus.loading, AppPaths.consent), isNull);
      expect(go(SessionStatus.loading, AppPaths.home), isNull);
    });
  });
}
