import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/app/router/app_router.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/router/route_guards.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/widgets/app_shell.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/dev/screen_gallery_screen.dart';

import 'package:furkeeper/ui/offline/no_internet_view.dart';
import 'package:furkeeper/ui/guide/guide_article_screen.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/signed_in_account.dart';

/// Screens that are built (no longer placeholders) and a text each shows.
const Map<int, String> _builtScreenText = {
  1: "Your pet's health, always on time.",
  2: "Your pet's vet booklet, now in your pocket",
  3: 'Create your account',
  4: 'Your privacy',
  5: 'Add a pet', // the gallery opens the normal mode
  6: 'Mochi is waiting for a friend', // pumpApp has no pets
  7: 'This pet is no longer here.', // the gallery's demo id
  8: 'New record', // no pet in the gallery link
  9: 'Nearby vets',
  10: 'This clinic is no longer listed.', // the gallery's demo id
  16: 'Find the closest vet, fast',
  18: "Mochi couldn't sniff one out",
  20: 'Your Buddy',
  21: 'What your Buddy does',
  29: NoInternetView.title,
  31: 'Pet care guide',
  32: GuideArticleScreen.missing, // the gallery's demo id
  23: 'This record is no longer here.', // the gallery's demo ids
  17: 'Mochi is waiting for a friend',
  19: "Mochi is fetching your pets' records…",
  13: 'Welcome back',
  15: 'Let Mochi remind you',
  22: 'Mochi checked your list',
  14: 'Forgot password?',
  12: 'WHAT KIND OF PROBLEM?',
  26: 'No reports yet.', // pumpApp's FakeReportRepository has none
  27: 'HOW DO YOU LIKE FURKEEPER?',
  11: 'Welcome to FurKeeper', // signed in, no pets
  30: 'Change profile photo',
  28: 'WHAT YOU AGREED TO',
  25: "I understand this deletes all my pets' records",
  24: 'This pet is no longer here.', // the gallery's demo pet id
};

/// M10 screens read the signed-in account (pumpApp's default has none).
const Set<int> _needsAccount = {11, 30, 28, 25};

Future<GoRouter> _pumpApp(
  WidgetTester tester, {
  SessionState? session,
  SignUpDraft? signUpDraft,
  bool includeDevRoutes = true,
  bool signedIn = false,
}) {
  final account = signedIn ? signedInAccount() : null;
  return pumpApp(
    tester,
    session: session,
    signUpDraft: signUpDraft,
    includeDevRoutes: includeDevRoutes,
    authRepository: account?.auth,
    userRepository: account?.users,
  );
}

/// A router only used to turn route names into locations.
GoRouter createAppRouterForPaths() {
  final GoRouter router = createAppRouter(
    session: FakeSession(),
    signUpDraft: SignUpDraft(),
    includeDevRoutes: true,
  );
  addTearDown(router.dispose);
  return router;
}

/// A session that may open [location]: signed out (with a sign-up draft)
/// for the sign-up and log-in screens, ready for everything else.
(FakeSession, SignUpDraft) _sessionFor(String location) {
  final SignUpDraft draft = SignUpDraft();
  if (!authFlowPaths.contains(location)) return (FakeSession(), draft);
  draft.set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
  return (FakeSession(status: SessionStatus.signedOut), draft);
}

Future<void> _tapTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(AppTabBar), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('every route builds', () {
    final Iterable<GalleryEntry> routes = [
      ...galleryScreens,
      ...galleryExtras,
    ].where((entry) => entry.routeName != null);

    for (final GalleryEntry entry in routes) {
      testWidgets(entry.name, (tester) async {
        final GoRouter probe = createAppRouterForPaths();
        final String location = probe.namedLocation(
          entry.routeName!,
          pathParameters: entry.params,
        );
        final (FakeSession session, SignUpDraft draft) = _sessionFor(location);
        final GoRouter router = await _pumpApp(
          tester,
          session: session,
          signUpDraft: draft,
          signedIn: _needsAccount.contains(entry.number),
        );

        router.go(location);
        await tester.pump();

        // Checked on the first frame (the Splash moves on by itself), or
        // once settled for screens that load their data first.
        final String? builtText = _builtScreenText[entry.number];
        final bool shownAtOnce =
            builtText != null && find.text(builtText).evaluate().isNotEmpty;

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (builtText != null && !shownAtOnce) {
          expect(find.text(builtText), findsWidgets);
        }
        if (builtText == null) {
          expect(find.text(entry.name), findsWidgets);
          if (entry.number != null) {
            expect(find.text('Screen ${entry.number}'), findsOneWidget);
          }
        }
      });
    }
  });

  group('every state widget builds', () {
    final Iterable<GalleryEntry> states = galleryScreens.where(
      (entry) => entry.stateView != null,
    );

    for (final GalleryEntry entry in states) {
      testWidgets(entry.name, (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(body: entry.stateView),
          ),
        );

        expect(tester.takeException(), isNull);
        final String? builtText = _builtScreenText[entry.number];
        expect(
          find.text(builtText ?? 'Screen ${entry.number}'),
          findsOneWidget,
        );
      });
    }
  });

  testWidgets('the tabs switch', (tester) async {
    await _pumpApp(tester, signedIn: true);
    expect(find.byType(HomeScreen), findsOneWidget);

    await _tapTab(tester, 'Pets');
    expect(find.text('My pets'), findsOneWidget);
    expect(find.text('Mochi is waiting for a friend'), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);

    await _tapTab(tester, 'Vets');
    expect(find.text('Nearby vets'), findsOneWidget);

    await _tapTab(tester, 'Profile');
    expect(find.text('Welcome to FurKeeper'), findsOneWidget);

    await _tapTab(tester, 'Home');
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('a tab keeps its place after switching away', (tester) async {
    final GoRouter router = await _pumpApp(tester);

    router.go('${AppPaths.pets}/demo');
    await tester.pumpAndSettle();
    expect(find.text('This pet is no longer here.'), findsOneWidget);

    await _tapTab(tester, 'Home');
    await _tapTab(tester, 'Pets');
    expect(find.text('This pet is no longer here.'), findsOneWidget);
  });

  test('the gallery lists screens 1 to 32 in order', () {
    expect(
      galleryScreens.map((entry) => entry.number),
      List<int>.generate(32, (index) => index + 1),
    );
  });

  testWidgets('the gallery opens from Home', (tester) async {
    await _pumpApp(tester);

    await tester.tap(find.byTooltip('Screen gallery'));
    await tester.pumpAndSettle();

    expect(find.text('Screen gallery'), findsOneWidget);
  });

  testWidgets('the gallery route is missing without dev routes', (
    tester,
  ) async {
    final GoRouter router = await _pumpApp(tester, includeDevRoutes: false);

    router.go(AppPaths.gallery);
    await tester.pumpAndSettle();

    expect(find.text('Screen gallery'), findsNothing);
  });

  testWidgets('first launch, signed out → Welcome', (tester) async {
    await _pumpApp(
      tester,
      session: FakeSession(
        status: SessionStatus.signedOut,
        onboardingSeen: false,
      ),
    );

    expect(find.text(_builtScreenText[2]!), findsOneWidget);
  });

  testWidgets('a user without consent goes to Privacy consent', (tester) async {
    await _pumpApp(
      tester,
      session: FakeSession(status: SessionStatus.needsConsent),
    );

    expect(find.text('Your privacy'), findsOneWidget);
  });

  testWidgets('signed out: a deep link to Pets → Log in', (tester) async {
    final GoRouter router = await _pumpApp(
      tester,
      session: FakeSession(status: SessionStatus.signedOut),
    );

    router.go('${AppPaths.pets}/demo');
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('signing out on a tab sends the user to Log in', (tester) async {
    final FakeSession session = FakeSession();
    await _pumpApp(tester, session: session, signedIn: true);
    await _tapTab(tester, 'Profile');

    session.status = SessionStatus.signedOut;
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
  });

  testWidgets('Create account flow: Consent stays while loading, '
      'then Home when ready', (tester) async {
    final FakeSession session = FakeSession(status: SessionStatus.signedOut);
    final SignUpDraft draft = SignUpDraft()
      ..set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
    final GoRouter router = await _pumpApp(
      tester,
      session: session,
      signUpDraft: draft,
    );
    router.go(AppPaths.consent);
    await tester.pumpAndSettle();
    expect(find.text('Your privacy'), findsOneWidget);

    session.status = SessionStatus.loading; // account created, profile loading
    await tester.pumpAndSettle();
    expect(find.text('Your privacy'), findsOneWidget);

    session.status = SessionStatus.ready;
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('signed out on Consent: clearing the draft sends to Log in', (
    tester,
  ) async {
    final SignUpDraft draft = SignUpDraft()
      ..set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
    final GoRouter router = await _pumpApp(
      tester,
      session: FakeSession(status: SessionStatus.signedOut),
      signUpDraft: draft,
    );
    router.go(AppPaths.consent);
    await tester.pumpAndSettle();

    draft.clear();
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
  });
}
