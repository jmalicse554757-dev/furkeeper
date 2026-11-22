import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/notification_firestore_service.dart';
import 'package:furkeeper/data/services/pet_firestore_service.dart';
import 'package:furkeeper/data/services/service_exception.dart';

import '../../../helpers/fake_local_prefs.dart';

const AppUser _alice = AppUser(uid: 'alice', email: 'alice@example.com');

class _FakeService implements NotificationFirestoreService {
  final Map<String, StreamController<List<PetDoc>>> streams = {};
  final List<String> reads = [];

  StreamController<List<PetDoc>> of(String uid) =>
      streams.putIfAbsent(uid, StreamController<List<PetDoc>>.broadcast);

  @override
  Stream<List<PetDoc>> watch(String uid) => of(uid).stream;

  @override
  Future<void> setRead({
    required String uid,
    required String id,
    required bool read,
  }) async => reads.add('$uid/$id/$read');
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  late _FakeService service;
  late FakeLocalPrefsService prefs;
  late AuthRepositoryFake auth;
  late NotificationRepositoryFirestore repo;
  late List<String> logs;

  setUp(() {
    service = _FakeService();
    prefs = FakeLocalPrefsService();
    logs = [];
    auth = AuthRepositoryFake(users: UserRepositoryFake(), signedIn: _alice);
    repo = NotificationRepositoryFirestore(
      service: service,
      auth: auth,
      prefs: prefs,
      log: logs.add,
    );
  });

  test('updates follow the user; bad docs skipped; errors → empty', () async {
    final List<List<AppUpdate>> seen = [];
    final StreamSubscription<List<AppUpdate>> sub = repo.watchUpdates().listen(
      seen.add,
    );
    addTearDown(sub.cancel);
    await _settle();
    service.of('alice').add([
      PetDoc(
        id: 'u1',
        data: {
          'title': 'In review',
          'body': 'Thanks',
          'createdAt': DateTime(2026, 11, 21),
          'read': false,
          'link': '/my-reports',
        },
        hasPendingWrites: false,
      ),
      const PetDoc(id: 'bad', data: {'title': 1}, hasPendingWrites: false),
    ]);
    await _settle();
    expect(seen.last.single.link, '/my-reports');

    service
        .of('alice')
        .addError(
          ServiceException(ServiceSource.firestore, 'permission-denied'),
        );
    await _settle();
    expect(seen.last, isEmpty);
    expect(logs.single, startsWith('Updates read failed'));
  });

  test('signed out → empty', () async {
    await auth.signOut();
    expect(await repo.watchUpdates().first, isEmpty);
  });

  test('mark an update read writes only read: true', () async {
    await repo.markUpdateRead('u1');
    expect(service.reads, ['alice/u1/true']);
  });

  test('reminder read keys: saved, streamed, capped at 400', () async {
    final List<Set<String>> seen = [];
    final StreamSubscription<Set<String>> sub = repo
        .watchReadReminderKeys()
        .listen(seen.add);
    addTearDown(sub.cancel);
    await _settle();
    await repo.markRemindersRead(['a', 'b']);
    await _settle();
    expect(seen.last, {'a', 'b'});

    await repo.markRemindersRead([for (int i = 0; i < 500; i++) 'k$i']);
    final Set<String> keys = await repo.readReminderKeys();
    expect(keys.length, NotificationRepositoryFirestore.maxReadKeys);
    expect(keys.contains('k499'), isTrue);
    expect(keys.contains('a'), isFalse);
  });
}
