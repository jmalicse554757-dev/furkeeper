import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/profile/edit_profile_viewmodel.dart';
import 'package:furkeeper/ui/profile/relogin_viewmodel.dart';

import '../../helpers/fake_pet_photo_service.dart';
import '../../helpers/fake_profile_photo_service.dart';

void main() {
  late UserRepositoryFake users;
  late AuthRepositoryFake auth;
  late FakePetPhotoService picker;
  late FakeProfilePhotoService photos;
  late List<String> events;

  EditProfileViewModel make({
    List<String> providers = const ['password'],
    Map<String, String>? saved,
  }) {
    users = UserRepositoryFake(
      profiles: {
        'u1': const UserProfile(
          name: 'Ana',
          email: 'ana@example.com',
          policyVersion: 'v1',
          phone: '0917 123 4521',
        ),
      },
    );
    auth = AuthRepositoryFake(
      users: users,
      signedIn: AppUser(
        uid: 'u1',
        email: 'ana@example.com',
        emailVerified: true,
        providerIds: providers,
      ),
    );
    events = [];
    picker = FakePetPhotoService(events);
    photos = FakeProfilePhotoService(saved);
    final EditProfileViewModel vm = EditProfileViewModel(
      auth: auth,
      users: users,
      picker: picker,
      photos: photos,
    );
    addTearDown(vm.dispose);
    return vm;
  }

  test('fills the form once; Save disabled until something changes', () async {
    final EditProfileViewModel vm = make();
    expect(vm.loading, isTrue);
    await pumpEventQueue();
    expect(vm.name, 'Ana');
    expect(vm.phone, '0917 123 4521');
    expect(vm.city, isNull);
    expect(vm.dirty, isFalse);
    expect(vm.canSave, isFalse);
    vm.chooseCity('Davao City');
    expect(vm.canSave, isTrue);
    vm.chooseCity(null);
    expect(vm.dirty, isFalse, reason: 'back to the saved value');
  });

  test('save writes name, phone and city', () async {
    final EditProfileViewModel vm = make();
    await pumpEventQueue();
    vm
      ..changeName('Ana M.')
      ..changePhone('+63 917-123-4521')
      ..chooseCity('Davao City');
    await vm.save.execute();
    expect(vm.saved, isTrue);
    final UserProfile p = users.profileOf('u1')!;
    expect(p.name, 'Ana M.');
    expect(p.phone, '+63 917-123-4521');
    expect(p.city, 'Davao City');
  });

  test('bad phone or empty name: inline errors, nothing saved', () async {
    final EditProfileViewModel vm = make();
    await pumpEventQueue();
    vm.changePhone('0917 CALL');
    await vm.save.execute();
    expect(vm.phoneError, isNotNull);
    expect(users.profileOf('u1')!.phone, '0917 123 4521');
    vm
      ..changePhone('')
      ..changeName('   ');
    await vm.save.execute();
    expect(vm.nameError, 'Please enter your name.');
    expect(vm.phoneError, isNull, reason: 'empty phone is fine');
  });

  test('name is cut at 50 UTF-16 units while typing (emoji whole)', () async {
    final EditProfileViewModel vm = make();
    await pumpEventQueue();
    vm.changeName('🐶' * 26); // 52 units
    expect(vm.name, '🐶' * 25);
  });

  test('city options come from the bundled list, Davao City once', () {
    final EditProfileViewModel vm = make();
    final List<String> all = vm.cityOptions();
    expect(all.first, 'Davao City');
    expect(all.where((c) => c == 'Davao City'), hasLength(1));
    expect(vm.cityOptions('manila'), contains('Manila'));
    expect(all.every((c) => c.length <= 60), isTrue);
  });

  group('photos', () {
    test('a pick shows at once and is saved only on Save', () async {
      final EditProfileViewModel vm = make();
      await pumpEventQueue();
      picker.next = const PreparedPhoto('tmp/new.jpg');
      await vm.pickPhoto.execute((
        kind: ProfilePhotoKind.cover,
        source: PhotoSource.gallery,
      ));
      expect(vm.photoFor(ProfilePhotoKind.cover)!.path, 'tmp/new.jpg');
      expect(photos.saved, isEmpty);
      expect(vm.canSave, isTrue);
      await vm.save.execute();
      expect(photos.saved['u1/cover'], 'tmp/new.jpg');
      expect(events, contains('discard tmp/new.jpg'));
    });

    test('remove deletes the saved photo on Save', () async {
      final EditProfileViewModel vm = make(saved: {'u1/profile': 'old.jpg'});
      await pumpEventQueue();
      expect(vm.hasPhoto(ProfilePhotoKind.profile), isTrue);
      vm.removePhoto(ProfilePhotoKind.profile);
      expect(vm.hasPhoto(ProfilePhotoKind.profile), isFalse);
      await vm.save.execute();
      expect(photos.saved, isEmpty);
    });

    test(
      'closing the picker changes nothing; a denied camera shows why',
      () async {
        final EditProfileViewModel vm = make();
        await pumpEventQueue();
        await vm.pickPhoto.execute((
          kind: ProfilePhotoKind.profile,
          source: PhotoSource.camera,
        ));
        expect(vm.dirty, isFalse);
        picker.pickError = const PhotoException(PhotoError.cameraDenied);
        await vm.pickPhoto.execute((
          kind: ProfilePhotoKind.profile,
          source: PhotoSource.camera,
        ));
        expect(vm.photoError, PhotoError.cameraDenied.message);
      },
    );

    test('Discard drops unsaved picks', () async {
      final EditProfileViewModel vm = make();
      await pumpEventQueue();
      picker.next = const PreparedPhoto('tmp/a.jpg');
      await vm.pickPhoto.execute((
        kind: ProfilePhotoKind.profile,
        source: PhotoSource.gallery,
      ));
      await vm.discardChanges();
      expect(vm.dirty, isFalse);
      expect(events, contains('discard tmp/a.jpg'));
    });
  });

  group('email and password (15.4 #4)', () {
    test(
      'change email: old sign-in asks for re-login, then sends the link',
      () async {
        final EditProfileViewModel vm = make();
        auth.recentSignIn = false;
        await vm.changeEmail.execute('ana.new@example.com');
        expect(needsRelogin(vm.changeEmail.result), isTrue);
        expect(vm.error, isNull, reason: 'the sheet handles it');
        auth.recentSignIn = true;
        await vm.changeEmail.execute('ana.new@example.com');
        expect(vm.emailLinkSentTo, 'ana.new@example.com');
        expect(auth.emailChangeLinks, ['ana.new@example.com']);
      },
    );

    test('change email: not an email → error, no call', () async {
      final EditProfileViewModel vm = make();
      await vm.changeEmail.execute('nope');
      expect(vm.error, AuthError.invalidProfile.message);
      expect(auth.emailChangeLinks, isEmpty);
    });

    test('change password: weak → policy text; ok after re-login', () async {
      final EditProfileViewModel vm = make();
      await vm.changePassword.execute('short');
      expect(vm.error, AuthError.weakPassword.message);
      auth.recentSignIn = false;
      await vm.changePassword.execute('newpass99');
      expect(needsRelogin(vm.changePassword.result), isTrue);
      auth.recentSignIn = true;
      await vm.changePassword.execute('newpass99');
      expect(vm.passwordChanged, isTrue);
    });

    test('Google-only: email managed by Google, no password row', () {
      final EditProfileViewModel vm = make(providers: ['google.com']);
      expect(vm.googleOnly, isTrue);
      expect(vm.canChangeEmail, isFalse);
      expect(vm.canChangePassword, isFalse);
    });

    test('Forgot password gets the account email', () {
      expect(make().forgotPasswordPrefill.email, 'ana@example.com');
    });
  });
}
