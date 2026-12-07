import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/export/data_export_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/legal/legal_screen.dart';
import 'package:furkeeper/ui/profile/delete_account_screen.dart';
import 'package:furkeeper/ui/profile/privacy_data_screen.dart';
import 'package:furkeeper/ui/profile/widgets/relogin_sheet.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

UserProfile _profile({bool crash = false, bool tips = false}) => UserProfile(
  name: 'Joshua Malicse',
  email: 'joshua@example.com',
  policyVersion: '2026-11-12',
  petCount: 2,
  settings: UserSettings(crash: crash, tips: tips),
);

class _App {
  _App({
    UserProfile? profile,
    bool verified = true,
    bool recentSignIn = true,
  }) {
    users = UserRepositoryFake(profiles: {'u1': profile ?? _profile()});
    auth = AuthRepositoryFake(
      users: users,
      signedIn: AppUser(
        uid: 'u1',
        email: 'joshua@example.com',
        emailVerified: verified,
        providerIds: const ['password'],
      ),
    )..recentSignIn = recentSignIn;
    export = DataExportRepositoryFake();
  }

  late final UserRepositoryFake users;
  late final AuthRepositoryFake auth;
  late final DataExportRepositoryFake export;
}

Future<GoRouter> _open(WidgetTester tester, _App app) async {
  await tester.binding.setSurfaceSize(const Size(900, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final GoRouter router = await pumpApp(
    tester,
    session: FakeSession(),
    userRepository: app.users,
    authRepository: app.auth,
    dataExportRepository: app.export,
    settle: false,
  );
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  router.pushNamed(AppRouteNames.privacyData);
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return router;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('the agreed date and both optional switches', (tester) async {
    final _App app = _App(
      profile: _profile(crash: true),
      recentSignIn: true,
    );
    app.users.acceptedAt = DateTime(2026, 11, 16, 12);
    await _open(tester, app);

    Finder inScreen(Finder finder) => find.descendant(
      of: find.byType(PrivacyDataScreen),
      matching: finder,
    );
    expect(inScreen(find.text(PrivacyDataScreen.title)), findsOneWidget);
    expect(inScreen(find.text(PrivacyDataScreen.subtitle)), findsOneWidget);
    expect(find.text(PrivacyDataScreen.accountRow), findsOneWidget);
    expect(
      find.textContaining('Agreed Nov 16, 2026.'),
      findsOneWidget,
    );
    expect(find.text(PrivacyDataScreen.requiredPill), findsOneWidget);
    expect(find.text(PrivacyDataScreen.crashRow), findsOneWidget);
    expect(find.text(PrivacyDataScreen.tipsRow), findsOneWidget);
    expect(find.text(PrivacyDataScreen.photosNote), findsOneWidget);
    // X8: feedback isn't exported; the note gives the one privacy email.
    expect(find.text(PrivacyDataScreen.feedbackNote), findsOneWidget);
    expect(PrivacyDataScreen.feedbackNote, contains(privacyOfficerEmail));

    final List<Switch> switches = tester
        .widgetList<Switch>(find.byType(Switch))
        .toList();
    expect(switches, hasLength(2));
    expect(switches.first.value, isTrue); // crash
    expect(switches.last.value, isFalse); // tips
  });

  testWidgets('a switch writes settings.crash through the ViewModel', (
    tester,
  ) async {
    final _App app = _App();
    await _open(tester, app);

    await _tap(tester, find.byType(Switch).first);

    expect(app.users.profileOf('u1')!.settings.crash, isTrue);
    expect(app.users.consentChanges, hasLength(1));
    expect(app.users.consentChanges.first.value, isTrue);
  });

  testWidgets('not verified: the hint before Prepare my file', (tester) async {
    await _open(tester, _App(verified: false));

    expect(find.text(PrivacyDataScreen.verifyFirst), findsOneWidget);
    expect(find.text(PrivacyDataScreen.prepareLabel), findsOneWidget);
  });

  testWidgets('Prepare my file: one download and the ready note', (
    tester,
  ) async {
    final _App app = _App();
    await _open(tester, app);

    await _tap(tester, find.text(PrivacyDataScreen.prepareLabel));

    expect(app.export.downloads, 1);
    expect(find.text(PrivacyDataScreen.readyNote), findsOneWidget);
  });

  testWidgets('Prepare my file: re-login first, then it runs once', (
    tester,
  ) async {
    final _App app = _App(recentSignIn: false);
    await _open(tester, app);
    app.export.failNext = AuthError.needsRecentLogin;

    await _tap(tester, find.text(PrivacyDataScreen.prepareLabel));
    expect(find.text(ReloginSheet.title), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byType(ReloginSheet),
        matching: find.byType(TextField),
      ),
      'secret123',
    );
    await _tap(tester, find.text(ReloginSheet.continueLabel));
    await tester.pump(const Duration(milliseconds: 400));

    expect(app.export.downloads, 1);
    expect(find.text(PrivacyDataScreen.readyNote), findsOneWidget);
  });

  testWidgets('an offline download shows the error', (tester) async {
    final _App app = _App();
    await _open(tester, app);
    app.export.failNext = AuthError.offline;

    await _tap(tester, find.text(PrivacyDataScreen.prepareLabel));

    expect(find.text(AuthError.offline.message!), findsOneWidget);
    expect(app.export.downloads, 0);
  });

  testWidgets('the policy row opens the legal page', (tester) async {
    await _open(tester, _App());

    await _tap(tester, find.text(PrivacyDataScreen.policyRow));

    expect(find.byType(LegalScreen), findsOneWidget);
  });

  testWidgets('Delete my account opens screen 25', (tester) async {
    await _open(tester, _App());

    await _tap(tester, find.text(PrivacyDataScreen.deleteRow));

    expect(find.byType(DeleteAccountScreen), findsOneWidget);
  });
}
