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
  '/edit-pet/demo',
  AppPaths.addRecord,
};

/// What the table in the 2C plan says, written out per category.
String? _expected(
  SessionStatus status,
  String location, {
  required bool draft,
  required bool seen,
}) {
  if (location == AppPaths.splash ||
      devPaths.contains(location) ||
      location == AppPaths.legalTerms ||
      location == AppPaths.legalPrivacy) {
    return null;
  }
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
    // 28 routed prototype screens (32 minus 4 state widgets), My pets,
    // Edit pet, Theme preview, the gallery, Terms and Privacy Policy.
    expect(locations, hasLength(28 + 6));
    expect(
      locations,
      containsAll(<String>[..._appScreens, ...alwaysOpenPaths]),
    );
  });

  test('legal pages are open in every state (linked from Consent)', () {
    for (final SessionStatus status in SessionStatus.values) {
      for (final String path in [AppPaths.legalTerms, AppPaths.legalPrivacy]) {
        expect(
          redirectFor(
            FakeSession(status: status),
            hasSignUpDraft: false,
            location: path,
          ),
          isNull,
          reason: '${status.name} $path',
        );
      }
    }
  });

  test('ready on Consent: stays while Create account is finishing', () {
    final FakeSession ready = FakeSession();
    expect(
      redirectFor(
        ready,
        hasSignUpDraft: true,
        signUpFinishing: true,
        location: AppPaths.consent,
      ),
      isNull,
    );
    expect(
      redirectFor(
        ready,
        hasSignUpDraft: false,
        signUpFinishing: false,
        location: AppPaths.consent,
      ),
      AppPaths.home,
    );
    // finishing only matters on Consent.
    expect(
      redirectFor(
        ready,
        hasSignUpDraft: true,
        signUpFinishing: true,
        location: AppPaths.signUp,
      ),
      AppPaths.home,
    );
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

  group('guardLocation: judge the page on screen', () {
    test('a refresh of the current pages judges the top (pushed) page', () {
      // Log in → Sign up → Consent: go_router re-checks "/log-in".
      expect(
        guardLocation(
          requested: AppPaths.logIn,
          currentBase: AppPaths.logIn,
          currentPages: [AppPaths.logIn, AppPaths.signUp, AppPaths.consent],
        ),
        AppPaths.consent,
      );
      expect(
        guardLocation(
          requested: AppPaths.welcome,
          currentBase: AppPaths.welcome,
          currentPages: [AppPaths.welcome, AppPaths.signUp],
        ),
        AppPaths.signUp,
      );
    });

    test('legal and debug pages on top: the page under them decides', () {
      // Home → gallery: Home is judged (sign out still leaves Home).
      expect(
        guardLocation(
          requested: AppPaths.home,
          currentBase: AppPaths.home,
          currentPages: [AppPaths.home, AppPaths.gallery],
        ),
        AppPaths.home,
      );
      // Consent → Terms: Consent is judged.
      expect(
        guardLocation(
          requested: AppPaths.logIn,
          currentBase: AppPaths.logIn,
          currentPages: [
            AppPaths.logIn,
            AppPaths.signUp,
            AppPaths.consent,
            AppPaths.legalTerms,
          ],
        ),
        AppPaths.consent,
      );
      // Only always-open pages: the top one.
      expect(
        guardLocation(
          requested: AppPaths.gallery,
          currentBase: AppPaths.gallery,
          currentPages: [AppPaths.gallery, AppPaths.themePreview],
        ),
        AppPaths.themePreview,
      );
    });

    test('a navigation to a new page judges that page', () {
      expect(
        guardLocation(
          requested: AppPaths.consent,
          currentBase: AppPaths.logIn,
          currentPages: [AppPaths.logIn, AppPaths.signUp],
        ),
        AppPaths.consent,
      );
      expect(
        guardLocation(
          requested: '/pets/demo',
          currentBase: AppPaths.home,
          currentPages: [AppPaths.home],
        ),
        '/pets/demo',
      );
    });

    test('no pages yet (app start) → the requested page', () {
      expect(
        guardLocation(requested: AppPaths.splash, currentBase: null),
        AppPaths.splash,
      );
    });

    test('decisions on a refresh use the top page', () {
      String? refresh(
        SessionStatus status,
        List<String> pages, {
        bool draft = false,
        bool finishing = false,
      }) => redirectFor(
        FakeSession(status: status),
        hasSignUpDraft: draft,
        signUpFinishing: finishing,
        location: guardLocation(
          requested: pages.first,
          currentBase: pages.first,
          currentPages: pages,
        ),
      );

      // Ready while Create account runs on a pushed Consent: stay
      // (from both bases).
      for (final String base in [AppPaths.logIn, AppPaths.welcome]) {
        expect(
          refresh(
            SessionStatus.ready,
            [base, AppPaths.signUp, AppPaths.consent],
            draft: true,
            finishing: true,
          ),
          isNull,
        );
      }
      // Ready on a pushed Consent, not finishing: Home.
      expect(
        refresh(SessionStatus.ready, [
          AppPaths.logIn,
          AppPaths.signUp,
          AppPaths.consent,
        ], draft: true),
        AppPaths.home,
      );
      // Ready on a pushed Sign up: Home.
      expect(
        refresh(SessionStatus.ready, [AppPaths.logIn, AppPaths.signUp]),
        AppPaths.home,
      );
      // Signed out on a pushed Sign up: stay.
      expect(
        refresh(SessionStatus.signedOut, [AppPaths.logIn, AppPaths.signUp]),
        isNull,
      );
      // Signed out on a pushed Consent with a draft: stay.
      expect(
        refresh(SessionStatus.signedOut, [
          AppPaths.welcome,
          AppPaths.consent,
        ], draft: true),
        isNull,
      );
      // Signed out on a pushed Consent with no draft: away.
      expect(
        refresh(SessionStatus.signedOut, [AppPaths.welcome, AppPaths.consent]),
        AppPaths.logIn,
      );
      // Signed out on Home under the debug gallery: Log in.
      expect(
        refresh(SessionStatus.signedOut, [AppPaths.home, AppPaths.gallery]),
        AppPaths.logIn,
      );
    });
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
