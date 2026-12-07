import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/core/widgets/password_checklist.dart';
import 'package:furkeeper/ui/profile/edit_profile_screen.dart';
import 'package:furkeeper/ui/profile/widgets/city_picker_sheet.dart';
import 'package:furkeeper/ui/profile/widgets/relogin_sheet.dart';
import 'package:furkeeper/utils/validators.dart';

import '../../helpers/fake_pet_photo_service.dart';
import '../../helpers/fake_profile_photo_service.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

const String _dog = '🐶';

UserProfile _profile({String? phone = '0917 123 4521', String? city}) =>
    UserProfile(
      name: 'Joshua Malicse',
      email: 'joshua@example.com',
      policyVersion: '2026-11-12',
      petCount: 2,
      phone: phone,
      city: city,
    );

AppUser _user({List<String> providers = const ['password']}) => AppUser(
  uid: 'u1',
  email: 'joshua@example.com',
  emailVerified: true,
  providerIds: providers,
);

class _App {
  _App({UserProfile? profile, List<String> providers = const ['password']}) {
    users = UserRepositoryFake(profiles: {'u1': profile ?? _profile()});
    auth = AuthRepositoryFake(
      users: users,
      signedIn: _user(providers: providers),
    );
    photos = FakeProfilePhotoService();
  }

  late final UserRepositoryFake users;
  late final AuthRepositoryFake auth;
  late final FakeProfilePhotoService photos;
  final FakePetPhotoService picker = FakePetPhotoService([]);
}

Future<GoRouter> _open(WidgetTester tester, _App app) async {
  await tester.binding.setSurfaceSize(const Size(900, 1800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final GoRouter router = await pumpApp(
    tester,
    session: FakeSession(),
    userRepository: app.users,
    authRepository: app.auth,
    profilePhotoService: app.photos,
    petPhotoService: app.picker,
    settle: false,
  );
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  router.pushNamed(AppRouteNames.editProfile);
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
  testWidgets('the fields, the Verified pill and Change password', (
    tester,
  ) async {
    await _open(tester, _App());

    expect(find.text(EditProfileScreen.title), findsOneWidget);
    expect(find.text('Joshua Malicse'), findsOneWidget);
    expect(find.text('0917 123 4521'), findsWidgets);
    expect(find.text('joshua@example.com'), findsOneWidget);
    expect(find.text(EditProfileScreen.verified), findsOneWidget);
    expect(find.text(EditProfileScreen.emailHelper), findsOneWidget);
    expect(find.text(EditProfileScreen.phoneHelper), findsOneWidget);
    expect(find.text(EditProfileScreen.passwordRow), findsOneWidget);
    expect(find.text(EditProfileScreen.saveLabel), findsOneWidget);
  });

  testWidgets('Google only: Managed by Google, no Change password', (
    tester,
  ) async {
    await _open(tester, _App(providers: const ['google.com']));

    expect(find.text(EditProfileScreen.managedByGoogle), findsOneWidget);
    expect(find.text(EditProfileScreen.verified), findsNothing);
    expect(find.text(EditProfileScreen.passwordRow), findsNothing);
    expect(find.text(EditProfileScreen.emailHelper), findsNothing);
  });

  testWidgets('name: 26 × 🐶 keeps 25, and Save stores the name', (
    tester,
  ) async {
    final _App app = _App();
    await _open(tester, app);

    await tester.enterText(find.byType(TextField).first, _dog * 26);
    await tester.pump();

    final TextField name = tester.widget<TextField>(
      find.byType(TextField).first,
    );
    expect(name.controller!.text.runes.length, 25);
    expect(name.controller!.text, _dog * 25);

    await _tap(tester, find.text(EditProfileScreen.saveLabel));

    expect(app.users.profileOf('u1')!.name, _dog * 25);
  });

  testWidgets('typing then deleting back is not dirty: no dialog, no Save', (
    tester,
  ) async {
    await _open(tester, _App());

    FilledButton save() => tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, EditProfileScreen.saveLabel),
    );
    expect(save().onPressed, isNull);

    await tester.enterText(find.byType(TextField).first, 'Joshua Malicsex');
    await tester.pump();
    expect(save().onPressed, isNotNull);

    await tester.enterText(find.byType(TextField).first, 'Joshua Malicse');
    await tester.pump();
    expect(save().onPressed, isNull);

    await _tap(tester, find.byIcon(Icons.chevron_left_rounded));
    expect(find.text('Discard changes?'), findsNothing);
    expect(find.byType(EditProfileScreen), findsNothing);
  });

  testWidgets('a dirty back asks "Discard changes?"', (tester) async {
    await _open(tester, _App());

    await tester.enterText(find.byType(TextField).first, 'Ana Cruz');
    await tester.pump();
    await _tap(tester, find.byIcon(Icons.chevron_left_rounded));

    expect(find.text('Discard changes?'), findsOneWidget);
    await _tap(tester, find.text('Discard'));
    expect(find.byType(EditProfileScreen), findsNothing);
  });

  testWidgets('change email: re-login sheet, then the link message', (
    tester,
  ) async {
    final _App app = _App();
    await _open(tester, app);
    app.auth
      ..recentSignIn = false
      ..reauthPassword = 'secret123';

    await _tap(tester, find.text('joshua@example.com'));
    expect(find.text(EditProfileScreen.newEmailLabel), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'new@example.com',
    );
    await _tap(tester, find.text(EditProfileScreen.sendLink));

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

    expect(app.auth.emailChangeLinks, ['new@example.com']);
    expect(
      find.textContaining('We sent a link to new@example.com'),
      findsOneWidget,
    );
  });

  Finder dialogField() => find.descendant(
    of: find.byType(AlertDialog),
    matching: find.byType(TextField),
  );

  testWidgets('new email: errors show under the field, cap 254 (AUDIT M1)', (
    tester,
  ) async {
    final _App app = _App();
    await _open(tester, app);
    await _tap(tester, find.text('joshua@example.com'));

    await tester.enterText(dialogField(), 'not-an-email');
    await _tap(tester, find.text(EditProfileScreen.sendLink));
    expect(find.byType(AlertDialog), findsOneWidget); // stays open
    expect(
      tester.widget<TextField>(dialogField()).decoration!.errorText,
      'Please check your email address.',
    );
    expect(app.auth.emailChangeLinks, isEmpty);

    await tester.enterText(dialogField(), '${'a' * 250}@example.com');
    await tester.pump();
    expect(
      tester.widget<TextField>(dialogField()).controller!.text.length,
      Validators.maxEmailLength,
    );
    // Typing clears the error.
    expect(
      tester.widget<TextField>(dialogField()).decoration!.errorText,
      isNull,
    );
  });

  testWidgets('new password: policy error under the field, cap 128 (M1)', (
    tester,
  ) async {
    await _open(tester, _App());
    await _tap(tester, find.text(EditProfileScreen.passwordRow));

    // B2: the checklist ticks as the owner types.
    expect(find.byType(PasswordChecklist), findsOneWidget);
    expect(find.bySemanticsLabel('A number, not yet'), findsOneWidget);
    await tester.enterText(dialogField(), 'short');
    await tester.pump();
    expect(find.bySemanticsLabel('A lowercase letter, done'), findsOneWidget);
    expect(find.bySemanticsLabel('8+ characters, not yet'), findsOneWidget);
    await _tap(tester, find.text(EditProfileScreen.saveLabel).last);
    expect(find.byType(AlertDialog), findsOneWidget); // stays open
    expect(
      tester.widget<TextField>(dialogField()).decoration!.errorText,
      Validators.passwordHelp,
    );

    await tester.enterText(dialogField(), 'a1' * 100);
    expect(
      tester.widget<TextField>(dialogField()).controller!.text.length,
      Validators.maxPasswordLength,
    );
  });

  testWidgets('an offline Save shows why', (tester) async {
    final _App app = _App();
    await _open(tester, app);
    app.users.failNextWrite = AuthError.offline;

    await tester.enterText(find.byType(TextField).first, 'Ana Cruz');
    await tester.pump();
    await _tap(tester, find.text(EditProfileScreen.saveLabel));

    expect(find.text(AuthError.offline.message!), findsOneWidget);
    expect(find.byType(EditProfileScreen), findsOneWidget);
  });

  testWidgets('a new photo shows at once and is saved on Save', (tester) async {
    final _App app = _App();
    await _open(tester, app);
    app.picker.next = const PreparedPhoto('/tmp/me.jpg');

    await _tap(tester, find.text(EditProfileScreen.photoLabel));
    await _tap(tester, find.text('Take photo'));

    expect(find.byType(Image), findsWidgets);
    expect(find.text(EditProfileScreen.saveLabel), findsOneWidget);

    await _tap(tester, find.text(EditProfileScreen.saveLabel));
    expect(app.photos.saved['u1/profile'], '/tmp/me.jpg');
  });

  testWidgets('the City field picks from the list, never free text', (
    tester,
  ) async {
    final _App app = _App();
    await _open(tester, app);

    expect(find.text(EditProfileScreen.pickCity), findsWidgets);
    // The field's chevron is unique (the placeholder text is also the
    // sheet's title).
    await _tap(tester, find.byIcon(Icons.expand_more_rounded));

    expect(
      find.descendant(
        of: find.byType(CityPickerSheet),
        matching: find.text(CityPickerSheet.title),
      ),
      findsOneWidget,
    );
    await tester.enterText(
      find.descendant(
        of: find.byType(CityPickerSheet),
        matching: find.byType(TextField),
      ),
      'Davao',
    );
    await tester.pump(const Duration(milliseconds: 100));
    await _tap(tester, find.text('Davao City').last);

    expect(find.text(CityPickerSheet.title), findsNothing);
    expect(find.text('Davao City'), findsOneWidget);
    expect(app.users.profileOf('u1')!.city, isNull, reason: 'only on Save');
  });
}
