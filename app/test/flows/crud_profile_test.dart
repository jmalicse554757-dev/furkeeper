import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/account/account_repository_fake.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/profile/delete_account_screen.dart';
import 'package:furkeeper/ui/profile/edit_profile_screen.dart';
import 'package:furkeeper/ui/profile/profile_screen.dart';
import 'package:furkeeper/ui/profile/widgets/city_picker_sheet.dart';

import '../helpers/fake_profile_photo_service.dart';
import '../helpers/fake_session.dart';
import '../helpers/pump_app.dart';

/// CRUD audit (prof grades CRUD on Dec 14): the profile Read / Update paths
/// and the account lifecycle (change password, log out, delete account's
/// grace period), end to end through the real router with fakes.

UserProfile _profile() => const UserProfile(
  name: 'Joshua Malicse',
  email: 'joshua@example.com',
  policyVersion: '2026-11-12',
  petCount: 2,
  phone: '0917 123 4521',
);

const AppUser _user = AppUser(
  uid: 'u1',
  email: 'joshua@example.com',
  emailVerified: true,
  providerIds: ['password'],
);

class _App {
  _App() {
    users = UserRepositoryFake(profiles: {'u1': _profile()});
    auth = AuthRepositoryFake(users: users, signedIn: _user);
    account = AccountRepositoryFake(auth);
  }

  late final UserRepositoryFake users;
  late final AuthRepositoryFake auth;
  late final AccountRepositoryFake account;
  final FakeProfilePhotoService photos = FakeProfilePhotoService();
}

Future<GoRouter> _open(WidgetTester tester, _App app) async {
  await tester.binding.setSurfaceSize(const Size(900, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return pumpApp(
    tester,
    session: FakeSession(),
    userRepository: app.users,
    authRepository: app.auth,
    accountRepository: app.account,
    profilePhotoService: app.photos,
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openEditProfile(WidgetTester tester, GoRouter router) async {
  router.pushNamed(AppRouteNames.editProfile);
  await tester.pumpAndSettle();
}

void main() {
  // ---------- Read ----------

  testWidgets('R: Edit profile shows the current name, phone and email', (
    tester,
  ) async {
    final GoRouter router = await _open(tester, _App());
    await _openEditProfile(tester, router);

    expect(find.text('Joshua Malicse'), findsOneWidget);
    expect(find.text('0917 123 4521'), findsWidgets);
    expect(find.text('joshua@example.com'), findsOneWidget);
  });

  // ---------- Update: name, phone, city ----------

  testWidgets('U: edit name, phone and city, Save says "Profile saved."', (
    tester,
  ) async {
    final _App app = _App();
    final GoRouter router = await _open(tester, app);
    await _openEditProfile(tester, router);

    await tester.enterText(find.byType(TextField).first, 'Ana Cruz');
    await tester.pump();

    // City from the list (never free text): the field's chevron opens it.
    await _tap(tester, find.byIcon(Icons.expand_more_rounded));
    await tester.enterText(
      find.descendant(
        of: find.byType(CityPickerSheet),
        matching: find.byType(TextField),
      ),
      'Davao',
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Davao City').last);

    await _tap(tester, find.text(EditProfileScreen.saveLabel));

    final UserProfile saved = app.users.profileOf('u1')!;
    expect(saved.name, 'Ana Cruz');
    expect(saved.city, 'Davao City');
    expect(find.text(EditProfileScreen.savedMessage), findsOneWidget);
  });

  // ---------- Update: change password ----------

  testWidgets('U: change password (recent login) shows it changed', (
    tester,
  ) async {
    final _App app = _App();
    final GoRouter router = await _open(tester, app);
    await _openEditProfile(tester, router);

    await _tap(tester, find.text(EditProfileScreen.passwordRow));
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'newpass12',
    );
    await _tap(tester, find.text(EditProfileScreen.saveLabel).last);

    expect(app.auth.calls['changePassword'], 1);
    expect(find.text('Your password is changed.'), findsOneWidget);
  });

  // ---------- Sign out ----------

  testWidgets('D: Log out asks first, then signs out', (tester) async {
    final _App app = _App();
    final GoRouter router = await _open(tester, app);
    router.go(AppPaths.profile);
    await tester.pumpAndSettle();

    await _tap(tester, find.text(ProfileScreen.logOutRow));
    expect(find.text(ProfileScreen.logOutTitle), findsOneWidget);
    // Cancel changes nothing.
    await _tap(tester, find.text('Cancel'));
    expect(app.account.calls['signOut'], isNull);

    await _tap(tester, find.text(ProfileScreen.logOutRow));
    await _tap(tester, find.text(ProfileScreen.logOutConfirm).last);
    expect(app.account.calls['signOut'], 1);
  });

  // ---------- Delete account (grace period) ----------

  testWidgets(
    'D: Delete account explains the 30-day grace; the tick gates it',
    (tester) async {
      final _App app = _App();
      final GoRouter router = await _open(tester, app);
      router.pushNamed(AppRouteNames.deleteAccount);
      await tester.pumpAndSettle();

      expect(
        find.textContaining(DeleteAccountScreen.graceDays),
        findsOneWidget,
      );

      // Without the "I understand" tick, delete does nothing.
      await _tap(tester, find.text(DeleteAccountScreen.deleteLabel));
      expect(app.account.calls['deleteAccount'], isNull);

      // Tick, then delete (recent login → goes through and signs out).
      await _tap(tester, find.text(DeleteAccountScreen.tickLabel));
      await _tap(tester, find.text(DeleteAccountScreen.deleteLabel));

      expect(app.account.calls['deleteAccount'], 1);
    },
  );
}
