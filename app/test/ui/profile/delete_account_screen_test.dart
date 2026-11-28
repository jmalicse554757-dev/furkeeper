import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/account/account_repository_fake.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/profile/delete_account_screen.dart';
import 'package:furkeeper/ui/profile/privacy_data_screen.dart';
import 'package:furkeeper/ui/profile/widgets/relogin_sheet.dart';

import '../../helpers/fake_connectivity.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

class _App {
  _App({bool online = true, bool recentSignIn = true}) {
    users = UserRepositoryFake(
      profiles: {
        'u1': const UserProfile(
          name: 'Joshua Malicse',
          email: 'joshua@example.com',
          policyVersion: '2026-11-12',
          petCount: 2,
        ),
      },
    );
    auth = AuthRepositoryFake(
      users: users,
      signedIn: const AppUser(
        uid: 'u1',
        email: 'joshua@example.com',
        emailVerified: true,
        providerIds: ['password'],
      ),
    )..recentSignIn = recentSignIn;
    account = AccountRepositoryFake(auth);
    phone = FakeConnectivityService(online: online);
  }

  late final UserRepositoryFake users;
  late final AuthRepositoryFake auth;
  late final AccountRepositoryFake account;
  late final FakeConnectivityService phone;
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
    connectivity: app.phone,
    settle: false,
  );
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  router.pushNamed(AppRouteNames.deleteAccount);
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return router;
}

FilledButton _deleteButton(WidgetTester tester) =>
    tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, DeleteAccountScreen.deleteLabel),
    );

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('the warning, the 3 lines, and no reason chips', (tester) async {
    await _open(tester, _App());

    expect(find.text(DeleteAccountScreen.title), findsOneWidget);
    expect(find.text(DeleteAccountScreen.mochiLine), findsOneWidget);
    expect(find.text(DeleteAccountScreen.willDeleteAccount), findsOneWidget);
    expect(find.text(DeleteAccountScreen.willDeletePets), findsOneWidget);
    expect(find.text(DeleteAccountScreen.willDeleteReports), findsOneWidget);
    expect(
      find.textContaining(DeleteAccountScreen.graceDays),
      findsOneWidget,
    );
    expect(find.text(DeleteAccountScreen.photosNote), findsOneWidget);
    expect(find.text(DeleteAccountScreen.tickLabel), findsOneWidget);
    expect(find.text(DeleteAccountScreen.keepLabel), findsOneWidget);

    expect(find.textContaining('Why are you leaving?'), findsNothing);
    expect(find.text('My pet passed away'), findsNothing);
    expect(find.text('Something else'), findsNothing);
  });

  testWidgets('gray until the tick, then red; the delete signs out', (
    tester,
  ) async {
    final _App app = _App();
    await _open(tester, app);

    expect(_deleteButton(tester).onPressed, isNull);

    await _tap(tester, find.byType(Checkbox));
    expect(_deleteButton(tester).onPressed, isNotNull);

    await _tap(tester, find.text(DeleteAccountScreen.deleteLabel));

    expect(app.account.calls['deleteAccount'], 1);
    expect(app.notices.pending, AccountNotice.deletionScheduled);
  });

  testWidgets('offline: the gray button and the reason', (tester) async {
    final _App app = _App(online: false);
    await _open(tester, app);

    await _tap(tester, find.byType(Checkbox));

    expect(find.text(AuthError.needsOnline.message!), findsOneWidget);
    expect(_deleteButton(tester).onPressed, isNull);
  });

  testWidgets('Delete: re-login sheet, then the request runs', (tester) async {
    final _App app = _App(recentSignIn: false);
    await _open(tester, app);
    await _tap(tester, find.byType(Checkbox));

    await _tap(tester, find.text(DeleteAccountScreen.deleteLabel));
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

    expect(app.account.calls['deleteAccount'], 2);
    expect(app.notices.pending, AccountNotice.deletionScheduled);
  });

  testWidgets('a spinner while the request runs', (tester) async {
    final _App app = _App();
    await _open(tester, app);
    await _tap(tester, find.byType(Checkbox));
    app.account.gate = Completer<void>();

    await _tap(tester, find.text(DeleteAccountScreen.deleteLabel));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    app.account.gate!.complete();
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('Keep my account closes the screen', (tester) async {
    await _open(tester, _App());

    await _tap(tester, find.text(DeleteAccountScreen.keepLabel));

    expect(find.byType(DeleteAccountScreen), findsNothing);
  });

  testWidgets('Download my data first opens screen 28', (tester) async {
    await _open(tester, _App());

    await _tap(tester, find.text(DeleteAccountScreen.downloadFirst));

    expect(find.byType(PrivacyDataScreen), findsOneWidget);
  });
}
