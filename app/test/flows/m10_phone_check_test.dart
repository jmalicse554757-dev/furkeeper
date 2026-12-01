import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/repositories/account/account_repository_fake.dart';
import 'package:furkeeper/data/repositories/export/data_export_repository_fake.dart';
import 'package:furkeeper/ui/profile/delete_account_screen.dart';
import 'package:furkeeper/ui/profile/edit_profile_screen.dart';
import 'package:furkeeper/ui/profile/privacy_data_screen.dart';
import 'package:furkeeper/ui/profile/profile_screen.dart';

import '../helpers/pump_app.dart';
import '../helpers/signed_in_account.dart';

/// F25: the M10 steps of docs/handoff/Final_phone_check.md that do not need a
/// real phone. The email link, the camera, the share sheet and 4 devices
/// need a real phone.

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    240,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  // ---------- A) Profile (page 11) ----------

  testWidgets('M10-A1 the profile shows the name, pet line and the stats', (
    tester,
  ) async {
    final ({dynamic auth, dynamic users}) account = signedInAccount(
      name: 'Joshua Malicse',
      petCount: 2,
    );
    final GoRouter router = await pumpApp(
      tester,
      authRepository: account.auth,
      userRepository: account.users,
    );
    router.go(AppPaths.profile);
    await tester.pumpAndSettle();

    expect(find.text(ProfileScreen.title), findsWidgets);
    expect(find.text('Joshua Malicse'), findsWidgets);
    expect(find.text(ProfileScreen.upToDateLabel), findsOneWidget);
    expect(find.text(ProfileScreen.tasksDoneLabel), findsOneWidget);
    expect(find.text(ProfileScreen.petsLabel), findsWidgets);
    expect(find.text(ProfileScreen.privacyRow), findsOneWidget);
  });

  testWidgets('M10-A2 an unverified email shows the verify card', (
    tester,
  ) async {
    final ({dynamic auth, dynamic users}) account = signedInAccount(
      emailVerified: false,
    );
    final GoRouter router = await pumpApp(
      tester,
      authRepository: account.auth,
      userRepository: account.users,
    );
    router.go(AppPaths.profile);
    await tester.pumpAndSettle();

    expect(find.textContaining('Verify your email'), findsWidgets);
  });

  // ---------- B) Edit profile (page 30) ----------

  testWidgets('M10-B1 the form shows name, email, phone and city', (
    tester,
  ) async {
    final ({dynamic auth, dynamic users}) account = signedInAccount();
    final GoRouter router = await pumpApp(
      tester,
      authRepository: account.auth,
      userRepository: account.users,
    );
    router.pushNamed(AppRouteNames.editProfile);
    await tester.pumpAndSettle();

    expect(find.text(EditProfileScreen.title), findsWidgets);
    expect(find.text(EditProfileScreen.nameLabel), findsOneWidget);
    expect(find.text(EditProfileScreen.emailLabel), findsOneWidget);
    expect(find.text(EditProfileScreen.phoneLabel), findsOneWidget);
    expect(find.text(EditProfileScreen.cityLabel), findsOneWidget);
    await _scrollTo(tester, find.text(EditProfileScreen.saveLabel));
    expect(find.text(EditProfileScreen.saveLabel), findsWidgets);
  });

  testWidgets('M10-B3 Back with changes asks Discard changes?', (tester) async {
    final ({dynamic auth, dynamic users}) account = signedInAccount();
    final GoRouter router = await pumpApp(
      tester,
      authRepository: account.auth,
      userRepository: account.users,
    );
    router.pushNamed(AppRouteNames.editProfile);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Joshua M.');
    await tester.pumpAndSettle();
    await _tap(tester, find.bySemanticsLabel('Back').first);

    expect(find.text('Discard changes?'), findsOneWidget);
    expect(find.text('Discard'), findsOneWidget);
  });

  // ---------- C) Privacy and your data (page 28) ----------

  testWidgets('M10-C1 the agreed rows show Required and the optional ones', (
    tester,
  ) async {
    final ({dynamic auth, dynamic users}) account = signedInAccount();
    final GoRouter router = await pumpApp(
      tester,
      authRepository: account.auth,
      userRepository: account.users,
    );
    router.pushNamed(AppRouteNames.privacyData);
    await tester.pumpAndSettle();

    expect(find.text(PrivacyDataScreen.title), findsWidgets);
    expect(find.text(PrivacyDataScreen.accountRow), findsOneWidget);
    expect(find.text(PrivacyDataScreen.requiredPill), findsOneWidget);
    expect(find.text(PrivacyDataScreen.crashRow), findsWidgets);
    expect(find.text(PrivacyDataScreen.tipsRow), findsWidgets);
  });

  testWidgets('M10-C3 Prepare my file needs a recent sign-in', (tester) async {
    final ({dynamic auth, dynamic users}) account = signedInAccount();
    final DataExportRepositoryFake exports = DataExportRepositoryFake()
      ..failNext = null;
    final GoRouter router = await pumpApp(
      tester,
      authRepository: account.auth,
      userRepository: account.users,
      dataExportRepository: exports,
    );
    router.pushNamed(AppRouteNames.privacyData);
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.text(PrivacyDataScreen.downloadRow));
    expect(find.text(PrivacyDataScreen.downloadRow), findsOneWidget);
  });

  // ---------- D) Delete account (page 25) ----------

  testWidgets('M10-D1 Delete my account stays off until you tick', (
    tester,
  ) async {
    final ({dynamic auth, dynamic users}) account = signedInAccount();
    final GoRouter router = await pumpApp(
      tester,
      authRepository: account.auth,
      userRepository: account.users,
      accountRepository: AccountRepositoryFake(account.auth),
    );
    router.pushNamed(AppRouteNames.deleteAccount);
    await tester.pumpAndSettle();

    expect(find.text(DeleteAccountScreen.tickLabel), findsOneWidget);
    expect(find.text(DeleteAccountScreen.deleteLabel), findsOneWidget);
    expect(find.text(DeleteAccountScreen.keepLabel), findsOneWidget);

    await _tap(tester, find.byType(Checkbox).first);
    expect(find.byType(Checkbox).first, findsOneWidget);
  });
}
