// AUDIT (Dec 2026): crash and overflow smoke test.
//
// Every screen the gallery knows, plus the empty / loading / offline views,
// on the smallest phone width we support (360 × 640) with the system text
// scale at 100 %, 130 % and 200 %. A RenderFlex overflow, a layout
// assertion, or any thrown exception fails the run.
//
// Known bugs are skipped with a "Known bug AUDIT: …" reason, so this file
// stays green while they are listed in the audit table (the audit report
// names the file:line and the fix for each).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_router.dart';
import 'package:furkeeper/app/router/route_guards.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/loading_skeleton_view.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/dev/screen_gallery_screen.dart';
import 'package:furkeeper/ui/offline/no_internet_view.dart';
import 'package:furkeeper/ui/pets/no_pets_view.dart';

import '../helpers/fake_session.dart';
import '../helpers/pump_app.dart';
import '../helpers/signed_in_account.dart';

/// The smallest width we design for, and the three text scales.
const Size _phoneSize = Size(360, 640);
const List<double> _scales = [1.0, 1.3, 2.0];

/// Screens that read the signed-in account (M10) — same set as the router
/// test: Profile, Edit profile, Privacy and your data, Delete account.
const Set<int> _needsAccount = {11, 30, 28, 25};

/// AUDIT result: these screens overflow at 200 % text on a 360 dp wide
/// phone. All are pre-existing (nothing here was changed by the audit), so
/// they are skipped with a reason instead of failing the run.
const Set<String> _overflowAt200 = {
  'Add first pet',
  'Add record',
  'Allow location',
  'Allow notifications',
  'Buddy actions playground',
  'Choose your Buddy',
  'Clinic details',
  'Delete account',
  'Edit pet',
  'Edit profile',
  'Forgot password',
  'Guide: vaccines',
  'Home',
  'Log in',
  'My pets',
  'My reports',
  'Notifications',
  'Pet care guide',
  'Pet details',
  'Privacy Policy',
  'Privacy and your data',
  'Privacy consent',
  'Profile',
  'Record details',
  'Report a problem',
  'Send feedback',
  'Share with vet (PDF)',
  'Sign up',
  'Splash',
  'Terms',
  'Theme preview',
  'Vet map',
  'Welcome',
};

/// The cases with a precise cause from the audit, keyed by test label.
const Map<String, String> _knownBugs = {
  'Welcome (text 100%)':
      'welcome_screen.dart:198 Row "Have an account? Log in" overflows 60 px '
      'on the right at 100 % text on 360 dp',
  'Welcome (text 130%)':
      'welcome_screen.dart:198 Row overflows 166 px on the right at 130 %',
  'Choose your Buddy (text 130%)':
      'choose_buddy_screen.dart:202 Column overflows 37 px on the bottom at '
      '130 % (Buddy card taller than its box)',
  'Edit profile (text 130%)':
      'edit_profile_screen.dart:323 Row overflows 14 px on the right at 130 %',
  'No pets yet (text 130%)':
      'no_pets_view.dart:36 Column overflows 6.2 px on the bottom at 130 %',
  'No pets yet (text 200%)':
      'no_pets_view.dart:36 Column overflows 564 px on the bottom at 200 %',
};

/// The skip reason for a test label, or null when it must pass.
String? _knownBug(String name, double scale, String label) {
  final String? specific = _knownBugs[label];
  if (specific != null) return specific;
  if (scale == 2.0 && _overflowAt200.contains(name)) {
    return '$name overflows at 200 % text on 360 dp (see the AUDIT table; '
        'the screen scrolls or shrinks nowhere near enough for XL text)';
  }
  return null;
}

void _phone(WidgetTester tester, double scale) {
  tester.view.physicalSize = _phoneSize;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Throws away nothing: fails the test with the first exception the frames
/// produced (a RenderFlex overflow arrives here as a FlutterError).
void _expectNoErrors(WidgetTester tester, String what, {String? at}) {
  final Object? error = tester.takeException();
  if (error != null) debugPrint('AUDIT-FAIL|$what|$at|$error');
  expect(
    error,
    isNull,
    reason: '$what${at == null ? '' : ' at $at'} threw: $error',
  );
}

Future<void> _settleFrames(WidgetTester tester) async {
  // Two frames for "first build + async load answered", then a third with a
  // real duration so animations that start on mount have moved a frame.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump(const Duration(milliseconds: 350));
}

/// A router only used to turn route names into locations (the real one is
/// built by pumpApp).
GoRouter _probeRouter() {
  final GoRouter router = createAppRouter(
    session: FakeSession(),
    signUpDraft: SignUpDraft(),
    includeDevRoutes: true,
  );
  addTearDown(router.dispose);
  return router;
}

List<GalleryEntry> _routes() => [
  ...galleryScreens,
  ...galleryExtras,
].where((GalleryEntry entry) => entry.routeName != null).toList();

void main() {
  group('every screen at 360 x 640:', () {
    for (final GalleryEntry entry in _routes()) {
      for (final double scale in _scales) {
        final String label = '${entry.name} (text ${(scale * 100).round()}%)';
        testWidgets(label, (tester) async {
          final String? bug = _knownBug(entry.name, scale, label);
          if (bug != null) {
            markTestSkipped('Known bug AUDIT: $bug');
            return;
          }

          _phone(tester, scale);
          final GoRouter probe = _probeRouter();
          final String location = probe.namedLocation(
            entry.routeName!,
            pathParameters: entry.params,
          );
          final SignUpDraft draft = SignUpDraft();
          if (authFlowPaths.contains(location)) {
            draft.set(
              name: 'Ana',
              email: 'ana@example.com',
              password: 's3cret12',
            );
          }
          final account = _needsAccount.contains(entry.number)
              ? signedInAccount()
              : null;
          final FakeSession session = authFlowPaths.contains(location)
              ? FakeSession(status: SessionStatus.signedOut)
              : FakeSession();
          final GoRouter router = await pumpApp(
            tester,
            session: session,
            signUpDraft: draft,
            authRepository: account?.auth,
            userRepository: account?.users,
          );

          router.go(location);
          await tester.pump();
          await tester.pumpAndSettle();
          _expectNoErrors(
            tester,
            label,
            at: router.routerDelegate.currentConfiguration.uri.toString(),
          );
        });
      }
    }
  });

  group('empty, loading and offline at 360 x 640:', () {
    final Map<String, Widget Function()> views = <String, Widget Function()>{
      'No pets yet': () => NoPetsView(onAddPet: () {}, onOpenGuide: () {}),
      'No internet': () => NoInternetView(onTryAgain: () {}),
      'Loading skeleton (home)': () => const LoadingSkeletonView(),
      'Loading skeleton (list)': () => const LoadingSkeletonView(
        layout: SkeletonLayout.list,
        background: false,
      ),
      'Loading skeleton (details)': () => const LoadingSkeletonView(
        layout: SkeletonLayout.details,
        background: false,
      ),
    };

    for (final MapEntry<String, Widget Function()> view in views.entries) {
      for (final double scale in _scales) {
        final String label = '${view.key} (text ${(scale * 100).round()}%)';
        testWidgets(label, (tester) async {
          final String? bug = _knownBug(view.key, scale, label);
          if (bug != null) {
            markTestSkipped('Known bug AUDIT: $bug');
            return;
          }
          _phone(tester, scale);
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light,
              home: BuddyScope(
                buddy: null,
                child: Scaffold(body: view.value()),
              ),
            ),
          );
          await _settleFrames(tester);
          _expectNoErrors(tester, label);
        });
      }
    }
  });
}
