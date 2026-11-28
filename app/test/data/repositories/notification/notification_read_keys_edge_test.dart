import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/notification_firestore_service.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';

import '../../../helpers/fake_local_prefs.dart';

// M5 edge cases for the phone's read state of the Notifications list: the
// 400-key cap and what a bad or repeated value does.
//
// Already covered by notification_repository_test.dart, not repeated here:
// updates following the user, bad docs, errors, markUpdateRead, the read-key
// stream and 500 keys capped at 400.
//
// The code keeps the NEWEST 400 in the order they were first added
// (`unique.sublist(unique.length - 400)`), so the earliest keys drop off.

class _FakeService implements NotificationFirestoreService {
  final Map<String, StreamController<List<PetDoc>>> streams = {};

  StreamController<List<PetDoc>> of(String uid) =>
      streams.putIfAbsent(uid, StreamController<List<PetDoc>>.broadcast);

  @override
  Stream<List<PetDoc>> watch(String uid) => of(uid).stream;

  @override
  Future<void> setRead({
    required String uid,
    required String id,
    required bool read,
  }) async {}
}

void main() {
  late FakeLocalPrefsService prefs;
  late NotificationRepositoryFirestore repo;

  setUp(() {
    prefs = FakeLocalPrefsService();
    repo = NotificationRepositoryFirestore(
      service: _FakeService(),
      auth: AuthRepositoryFake(
        users: UserRepositoryFake(),
        signedIn: const AppUser(uid: 'u1', email: 'ana@example.com'),
      ),
      prefs: prefs,
    );
  });

  test('exactly 400 keys: every one is kept', () async {
    await repo.markRemindersRead([for (int i = 0; i < 400; i++) 'k$i']);
    final Set<String> keys = await repo.readReminderKeys();
    expect(keys, hasLength(400));
    expect(keys, contains('k0'));
    expect(keys, contains('k399'));
  });

  test('the 401st key drops only the oldest one', () async {
    await repo.markRemindersRead([for (int i = 0; i < 400; i++) 'k$i']);
    await repo.markRemindersRead(['k400']);
    final Set<String> keys = await repo.readReminderKeys();
    expect(keys, hasLength(400));
    expect(keys, isNot(contains('k0')));
    expect(keys, contains('k1'), reason: 'only one drops');
    expect(keys, contains('k400'));
  });

  test('the stored list keeps the newest 400, newest last', () async {
    await repo.markRemindersRead([for (int i = 0; i < 400; i++) 'k$i']);
    await repo.markRemindersRead(['newest']);
    final List<String> stored =
        prefs.values[NotificationRepositoryFirestore.readKey] as List<String>;
    expect(stored, hasLength(400));
    expect(stored.first, 'k1');
    expect(stored.last, 'newest');
  });

  test('adding a key that is already stored keeps its old place', () async {
    await repo.markRemindersRead([for (int i = 0; i < 400; i++) 'k$i']);
    // k0 is the oldest; reading it again does not move it to the newest.
    await repo.markRemindersRead(['k0']);
    final Set<String> keys = await repo.readReminderKeys();
    expect(keys, hasLength(400));
    expect(keys, contains('k0'), reason: 'no new slot was needed');
    await repo.markRemindersRead(['k0', 'k400']);
    expect(await repo.readReminderKeys(), hasLength(400));
    expect(
      (prefs.values[NotificationRepositoryFirestore.readKey] as List).first,
      'k1',
      reason: 'k0 and k400 were added on top; the oldest still goes',
    );
  });

  test('duplicates in one call use one slot', () async {
    await repo.markRemindersRead(['a', 'a', 'b', 'a']);
    expect(await repo.readReminderKeys(), {'a', 'b'});
  });

  test('an empty call changes nothing', () async {
    await repo.markRemindersRead(['a', 'b']);
    await repo.markRemindersRead(const []);
    expect(await repo.readReminderKeys(), {'a', 'b'});
  });

  test('no stored value, an empty list or the wrong type → no keys', () async {
    expect(await repo.readReminderKeys(), isEmpty);
    prefs.values[NotificationRepositoryFirestore.readKey] = <String>[];
    expect(await repo.readReminderKeys(), isEmpty);
    prefs.values[NotificationRepositoryFirestore.readKey] = 123;
    expect(await repo.readReminderKeys(), isEmpty);
  });

  test('two calls of 300 keys keep the newest 400 of 600', () async {
    await repo.markRemindersRead([for (int i = 0; i < 300; i++) 'a$i']);
    await repo.markRemindersRead([for (int i = 0; i < 300; i++) 'b$i']);
    final Set<String> keys = await repo.readReminderKeys();
    expect(keys, hasLength(400));
    expect(keys, isNot(contains('a0')));
    expect(keys, isNot(contains('a199')));
    expect(keys, contains('a200'));
    expect(keys, contains('b299'));
  });
}
