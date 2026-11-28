import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/account/account_repository_fake.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/profile/profile_screen.dart';
import 'package:furkeeper/ui/profile/privacy_data_screen.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

UserProfile _profile({
  String name = 'Joshua Malicse',
  String? city = 'Davao City',
  int petCount = 2,
}) => UserProfile(
  name: name,
  email: 'joshua@example.com',
  policyVersion: '2026-11-12',
  petCount: petCount,
  city: city,
);

AppUser _user({bool verified = true}) => AppUser(
  uid: 'u1',
  email: 'joshua@example.com',
  emailVerified: verified,
  providerIds: const ['password'],
);

class _App {
  _App({
    UserProfile? profile,
    bool verified = true,
    UserSettings settings = const UserSettings(),
  }) {
    users = UserRepositoryFake(
      profiles: {
        'u1': (profile ?? _profile()).copyWith(settings: settings),
      },
    );
    auth = AuthRepositoryFake(users: users, signedIn: _user(verified: verified));
    account = AccountRepositoryFake(auth);
  }

  late final UserRepositoryFake users;
  late final AuthRepositoryFake auth;
  late final AccountRepositoryFake account;
  final AccountNotices notices = AccountNotices();
}

Future<GoRouter> _open(WidgetTester tester, _App app) async {
  await tester.binding.setSurfaceSize(const Size(900, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final GoRouter router = await pumpApp(
    tester,
    session: FakeSession(),
    userRepository: app.users,
    authRepository: app.auth,
    accountRepository: app.account,
    accountNotices: app.notices,
  );
  router.goNamed(AppRouteNames.profile);
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return router;
}

void main() {
  testWidgets('the card, stats and every row', (tester) async {
    final _App app = _App();
    await _open(tester, app);

    expect(find.text('Joshua Malicse'), findsOneWidget);
    expect(find.text('Fur parent of 2 · Davao City'), findsOneWidget);
    expect(find.text(ProfileScreen.editLabel), findsOneWidget);
    for (final String stat in [
      ProfileScreen.upToDateLabel,
      ProfileScreen.tasksDoneLabel,
      ProfileScreen.petsLabel,
    ]) {
      expect(find.text(stat), findsWidgets, reason: stat);
    }
    expect(find.text('—'), findsOneWidget); // no records yet
    expect(find.text('SETTINGS'), findsOneWidget);
    expect(find.text('HELP'), findsOneWidget);
    expect(find.text('ACCOUNT'), findsOneWidget);
    expect(find.text(ProfileScreen.remindersRow), findsOneWidget);
    expect(find.text('8:00 AM'), findsOneWidget);
    expect(find.text(ProfileScreen.buddyRow), findsOneWidget);
    expect(find.text('Mochi'), findsOneWidget);
    expect(find.text(ProfileScreen.privacyRow), findsOneWidget);
    expect(find.text(ProfileScreen.reportRow), findsOneWidget);
    expect(find.text(ProfileScreen.myReportsRow), findsOneWidget);
    expect(find.text(ProfileScreen.feedbackRow), findsOneWidget);
    expect(find.text(ProfileScreen.signOutAllRow), findsOneWidget);
    expect(find.text(ProfileScreen.logOutRow), findsOneWidget);
    expect(find.text(ProfileScreen.verifyText), findsNothing);
  });

  testWidgets('the subtitle: no city, then no pets', (tester) async {
    await _open(tester, _App(profile: _profile(city: null)));
    expect(find.text('Fur parent of 2'), findsOneWidget);

    await _open(tester, _App(profile: _profile(petCount: 0)));
    expect(find.text('Welcome to FurKeeper'), findsOneWidget);
  });

  testWidgets('not verified: the notice and the 60 s Resend', (tester) async {
    final _App app = _App(verified: false);
    await _open(tester, app);

    expect(find.text(ProfileScreen.verifyText), findsOneWidget);
    final Finder resend = find.text(ProfileScreen.resendLabel);
    expect(resend, findsOneWidget);

    await tester.ensureVisible(resend);
    await tester.tap(resend);
    await tester.pump(const Duration(milliseconds: 100));

    expect(app.auth.calls['resendVerificationEmail'], 1);
    expect(find.textContaining('Resend in'), findsOneWidget);
    expect(find.textContaining('Sent again'), findsOneWidget);

    // Close the screen so the cooldown timer stops.
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Log out asks first, and Cancel changes nothing', (tester) async {
    final _App app = _App();
    await _open(tester, app);

    await tester.tap(find.text(ProfileScreen.logOutRow));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(ProfileScreen.logOutTitle), findsOneWidget);
    expect(find.text(ProfileScreen.logOutBody), findsOneWidget);

    await tester.tap(find.text(ProfileScreen.cancelLabel));
    await tester.pump(const Duration(milliseconds: 300));
    expect(app.auth.calls['signOut'], isNull);

    await tester.tap(find.text(ProfileScreen.logOutRow));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(ProfileScreen.logOutConfirm).last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(app.account.calls['signOut'], 1);
    expect(app.account.lastAllDevices, isFalse);
  });

  testWidgets('Sign out of all devices: the two lines, then all devices',
      (tester) async {
    final _App app = _App();
    await _open(tester, app);

    await tester.tap(find.text(ProfileScreen.signOutAllRow));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(ProfileScreen.signOutAllTitle), findsOneWidget);
    expect(find.text(ProfileScreen.signOutAllBody), findsOneWidget);

    await tester.tap(find.text(ProfileScreen.signOutAllConfirm));
    await tester.pump(const Duration(milliseconds: 300));

    expect(app.account.calls['signOut'], 1);
    expect(app.account.lastAllDevices, isTrue);
    expect(app.notices.pending, AccountNotice.signedOutEverywhere);
  });

  testWidgets('a failed Sign out of all devices shows why', (tester) async {
    final _App app = _App();
    await _open(tester, app);
    app.account.failNext = AuthError.offline;

    await tester.tap(find.text(ProfileScreen.signOutAllRow));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text(ProfileScreen.signOutAllConfirm));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(AuthError.offline.message!), findsOneWidget);
    expect(app.notices.pending, isNull, reason: 'withdrawn on failure');
  });

  testWidgets('Privacy row opens screen 28', (tester) async {
    await _open(tester, _App());

    await tester.tap(find.text(ProfileScreen.privacyRow));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(PrivacyDataScreen), findsOneWidget);
  });
}
