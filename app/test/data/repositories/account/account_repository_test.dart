import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/device/device_repository_fake.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/firestore_cache_cleaner.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_export_service.dart';
import '../../../helpers/fake_local_prefs.dart';
import '../../../helpers/fake_pet_photo_service.dart';
import '../../../helpers/fake_record_service.dart';

class _FakeProfilePhotos implements ProfilePhotoService {
  final Set<String> saved = {'u1/profile', 'u1/cover', 'u2/profile'};

  @override
  Future<void> deleteProfilePhoto(String uid, ProfilePhotoKind kind) async =>
      saved.remove('$uid/${kind.name}');

  @override
  Future<File?> profilePhotoFor(String uid, ProfilePhotoKind kind) async =>
      saved.contains('$uid/${kind.name}') ? File('$uid.jpg') : null;

  @override
  Future<void> saveProfilePhoto(
    String uid,
    ProfilePhotoKind kind,
    PreparedPhoto photo,
  ) async => saved.add('$uid/${kind.name}');
}

AuthError? _errorOf(Result<void> r) => switch (r) {
  Error(error: AuthException(:final error)) => error,
  _ => null,
};

/// Delete account (BR-36) and sign-out with clean-up (15.7, BR-06).
void main() {
  late UserRepositoryFake users;
  late AuthRepositoryFake auth;
  late DeviceRepositoryFake devices;
  late PetRepositoryFake pets;
  late FakePetPhotoService petPhotos;
  late FakeRecordPhotoService recordPhotos;
  late _FakeProfilePhotos profilePhotos;
  late FakeFileShareService share;
  late FakeLocalPrefsService prefs;
  late AccountRepositoryImpl repo;
  final List<String> logs = [];

  Pet pet(String id) => Pet(id: id, name: 'Pet $id', species: Species.dog);

  setUp(() {
    users = UserRepositoryFake(
      profiles: {
        'u1': const UserProfile(
          name: 'Ana',
          email: 'ana@example.com',
          policyVersion: 'v1',
        ),
      },
    );
    auth = AuthRepositoryFake(
      users: users,
      signedIn: const AppUser(uid: 'u1', email: 'ana@example.com'),
    );
    devices = DeviceRepositoryFake();
    pets = PetRepositoryFake(pets: [pet('p1'), pet('p2')]);
    petPhotos = FakePetPhotoService([])
      ..saved['p1'] = 'x'
      ..saved['other-users-pet'] = 'y';
    recordPhotos = FakeRecordPhotoService([])
      ..saved['p1/r1'] = ['a.jpg']
      ..saved['p2/r9'] = ['b.jpg'];
    profilePhotos = _FakeProfilePhotos();
    share = FakeFileShareService();
    prefs = FakeLocalPrefsService()
      ..values[NotificationRepositoryFirestore.readKey] = ['k1']
      ..values['onboardingSeen'] = true
      ..values['device.id'] = 'A' * 20;
    logs.clear();
    repo = AccountRepositoryImpl(
      auth: auth,
      users: users,
      devices: devices,
      pets: pets,
      petPhotos: petPhotos,
      recordPhotos: recordPhotos,
      profilePhotos: profilePhotos,
      share: share,
      prefs: prefs,
      log: logs.add,
    );
  });

  group('signOut', () {
    test(
      'forgets this phone, clears personal prefs, keeps app flags',
      () async {
        expect(await repo.signOut(), isA<Ok<void>>());
        expect(auth.currentUser, isNull);
        expect(devices.calls['forgetThisDevice'], 1);
        expect(devices.calls['revokeAll'], isNull);
        expect(
          prefs.values.containsKey(NotificationRepositoryFirestore.readKey),
          isFalse,
        );
        expect(prefs.values['onboardingSeen'], isTrue);
        expect(prefs.values['device.id'], 'A' * 20);
        expect(prefs.values[clearFirestoreCacheKey], isTrue);
        expect(share.clears, 1);
      },
    );

    test('all devices: revokes everything first, then signs out', () async {
      expect(await repo.signOut(allDevices: true), isA<Ok<void>>());
      expect(devices.calls['revokeAll'], 1);
      expect(devices.calls['forgetThisDevice'], isNull);
      expect(auth.currentUser, isNull);
    });

    test('all devices offline: nothing is signed out', () async {
      devices.failNext = AuthError.needsOnline;
      expect(
        _errorOf(await repo.signOut(allDevices: true)),
        AuthError.needsOnline,
      );
      expect(auth.currentUser, isNotNull);
      expect(prefs.values[clearFirestoreCacheKey], isNull);
    });
  });

  group('deleteAccount (BR-36)', () {
    test('request saved, this account\'s photos gone, signed out', () async {
      expect(await repo.deleteAccount(), isA<Ok<void>>());
      expect(users.profileOf('u1')!.deletionRequestedAt, isNotNull);
      expect(petPhotos.saved.keys, ['other-users-pet']);
      expect(recordPhotos.saved, isEmpty);
      expect(profilePhotos.saved, {'u2/profile'});
      expect(auth.currentUser, isNull);
      expect(prefs.values[clearFirestoreCacheKey], isTrue);
    });

    test('old sign-in → needsRecentLogin; nothing deleted', () async {
      auth.recentSignIn = false;
      expect(_errorOf(await repo.deleteAccount()), AuthError.needsRecentLogin);
      expect(users.profileOf('u1')!.deletionRequestedAt, isNull);
      expect(petPhotos.saved.containsKey('p1'), isTrue);
      expect(auth.currentUser, isNotNull);
    });

    test(
      'request fails (offline) → nothing deleted, still signed in',
      () async {
        users.failNextWrite = AuthError.needsOnline;
        expect(_errorOf(await repo.deleteAccount()), AuthError.needsOnline);
        expect(petPhotos.saved.containsKey('p1'), isTrue);
        expect(profilePhotos.saved, contains('u1/profile'));
        expect(auth.currentUser, isNotNull);
      },
    );

    test('pet list never loads: request + profile photos still go', () async {
      pets = PetRepositoryFake(state: const PetsLoading());
      repo = AccountRepositoryImpl(
        auth: auth,
        users: users,
        devices: devices,
        pets: pets,
        petPhotos: petPhotos,
        recordPhotos: recordPhotos,
        profilePhotos: profilePhotos,
        share: share,
        prefs: prefs,
        petsWait: const Duration(milliseconds: 20),
        log: logs.add,
      );
      expect(await repo.deleteAccount(), isA<Ok<void>>());
      expect(users.profileOf('u1')!.deletionRequestedAt, isNotNull);
      expect(profilePhotos.saved, {'u2/profile'});
      expect(logs.join(), contains('pet photos kept'));
    });

    test('signed out already → accountGone', () async {
      await auth.signOut();
      expect(_errorOf(await repo.deleteAccount()), AuthError.accountGone);
    });
  });

  group('clearFirestoreCacheIfAsked (next start)', () {
    test('clears once when asked, then removes the flag', () async {
      int clears = 0;
      prefs.values[clearFirestoreCacheKey] = true;
      await clearFirestoreCacheIfAsked(
        prefs: prefs,
        clearPersistence: () async => clears++,
      );
      await clearFirestoreCacheIfAsked(
        prefs: prefs,
        clearPersistence: () async => clears++,
      );
      expect(clears, 1);
      expect(prefs.values.containsKey(clearFirestoreCacheKey), isFalse);
    });

    test('a failed clear keeps the flag for the next start', () async {
      prefs.values[clearFirestoreCacheKey] = true;
      await clearFirestoreCacheIfAsked(
        prefs: prefs,
        clearPersistence: () async => throw StateError('in use'),
      );
      expect(prefs.values[clearFirestoreCacheKey], isTrue);
    });

    test('before the next sign-in: terminate + clear, flag removed', () async {
      final List<String> steps = [];
      prefs.values[clearFirestoreCacheKey] = true;
      await clearFirestoreCacheBeforeSignIn(
        prefs: prefs,
        terminateAndClear: () async => steps.add('terminate+clear'),
      );
      expect(steps, ['terminate+clear']);
      expect(prefs.values.containsKey(clearFirestoreCacheKey), isFalse);
      // Cleared already: the next start does nothing.
      int startClears = 0;
      await clearFirestoreCacheIfAsked(
        prefs: prefs,
        clearPersistence: () async => startClears++,
      );
      expect(startClears, 0);
    });

    test(
      'a failed clear before sign-in leaves it for the next start',
      () async {
        prefs.values[clearFirestoreCacheKey] = true;
        await clearFirestoreCacheBeforeSignIn(
          prefs: prefs,
          terminateAndClear: () async => throw StateError('still running'),
        );
        int startClears = 0;
        await clearFirestoreCacheIfAsked(
          prefs: prefs,
          clearPersistence: () async => startClears++,
        );
        expect(startClears, 1);
        expect(prefs.values.containsKey(clearFirestoreCacheKey), isFalse);
      },
    );

    test('sign out, then sign in: cleared before the sign-in', () async {
      await repo.signOut();
      expect(prefs.values[clearFirestoreCacheKey], isTrue);
      int clears = 0;
      await clearFirestoreCacheBeforeSignIn(
        prefs: prefs,
        terminateAndClear: () async => clears++,
      );
      expect(clears, 1);
    });

    test('not asked: nothing is cleared', () async {
      int clears = 0;
      await clearFirestoreCacheIfAsked(
        prefs: prefs,
        clearPersistence: () async => clears++,
      );
      expect(clears, 0);
    });
  });
}
