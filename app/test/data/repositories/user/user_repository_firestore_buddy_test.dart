import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/user/user_repository_firestore.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_services.dart';

void main() {
  late FakeUserFirestoreService service;
  late UserRepositoryFirestore repository;

  setUp(() {
    service = FakeUserFirestoreService();
    repository = UserRepositoryFirestore(service: service);
    service.users['u1'] = {
      'name': 'Ana',
      'settings': {'buddy': 'mochi', 'tips': false},
    };
  });

  test('M8: writes only settings.buddy (BR-27); other settings stay', () async {
    final Result<void> r = await repository.setBuddy(
      uid: 'u1',
      buddy: BuddyChoice.none,
    );
    expect(r, isA<Ok<void>>());
    expect(service.writes.single.kind, 'update');
    expect(service.writes.single.userUpdate, {'settings.buddy': 'none'});
    expect(service.users['u1']!['settings'], {'buddy': 'none', 'tips': false});
  });

  test(
    'offline: no server answer in time → ok (queued, already shown)',
    () async {
      service.hangWrites = true;
      final UserRepositoryFirestore quick = UserRepositoryFirestore(
        service: service,
        buddyWait: const Duration(milliseconds: 10),
      );
      expect(
        await quick.setBuddy(uid: 'u1', buddy: BuddyChoice.mochi),
        isA<Ok<void>>(),
      );
      expect(UserRepositoryFirestore(service: service).buddyWait.inSeconds, 5);
    },
  );

  test('a write error is an error; a name not in Phase 1 is refused', () async {
    service.failNextWrite = 'permission-denied';
    expect(
      await repository.setBuddy(uid: 'u1', buddy: BuddyChoice.mochi),
      isA<Error<void>>(),
    );
    expect(
      await repository.setBuddy(uid: 'u1', buddy: 'kiki'),
      isA<Error<void>>(),
    );
    expect(service.writes, hasLength(1)); // kiki never reached Firestore
  });
}
