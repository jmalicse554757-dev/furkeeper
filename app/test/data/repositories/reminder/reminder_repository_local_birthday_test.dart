import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_local.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/local_notification_service.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

import '../../../helpers/fake_local_notifications.dart';
import '../../../helpers/fake_local_prefs.dart';

const AppUser _alice = AppUser(uid: 'alice', email: 'alice@example.com');

Future<void> _settle() async {
  for (int i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<FakeLocalNotificationService> _start(List<Pet> pets) async {
  final UserRepositoryFake users = UserRepositoryFake(
    profiles: {
      'alice': const UserProfile(
        name: 'Alice',
        email: 'alice@example.com',
        policyVersion: 'v1.0',
      ),
    },
  );
  final FakeLocalNotificationService notifications =
      FakeLocalNotificationService();
  final ReminderRepositoryLocal repo = ReminderRepositoryLocal(
    auth: AuthRepositoryFake(users: users, signedIn: _alice),
    pets: PetRepositoryFake(pets: pets),
    records: RecordRepositoryFake(),
    users: users,
    notifications: notifications,
    prefs: FakeLocalPrefsService(),
    now: () => DateTime(2033, 6, 1, 9),
    debounce: Duration.zero,
  );
  addTearDown(repo.dispose);
  await repo.start();
  await _settle();
  return notifications;
}

Pet _pet(String id, String name, {DateTime? birthday, bool passed = false}) =>
    Pet(
      id: id,
      name: name,
      species: Species.dog,
      birthday: birthday,
      passedAway: passed,
      createdAt: DateTime(2028, 1, 1),
    );

void main() {
  test('D8: birthday reminder is scheduled with neutral text (no pet name) '
      'and a birthday payload', () async {
    final FakeLocalNotificationService n = await _start([
      _pet('p1', 'Mochi', birthday: DateTime(2030, 6, 15)),
    ]);
    final ScheduledNotice notice = n.scheduled.values.single;
    expect(notice.at, DateTime(2033, 6, 15, 8));
    expect(notice.title, birthdayNoticeTitle);
    expect(notice.body, birthdayNoticeBody);
    expect('${notice.title} ${notice.body}', isNot(contains('Mochi')));
    expect(notice.payload, 'birthday|p1');
    final ReminderTap? tap = ReminderTap.parse(notice.payload);
    expect(tap!.birthday, isTrue);
    expect(tap.petId, 'p1');
  });

  test(
    'monthly milestones get no notification: only the 1st birthday',
    () async {
      // 4 months old on Jun 1; months 5-11 fall on Jun 15 … Dec 15.
      final FakeLocalNotificationService n = await _start([
        _pet('p1', 'Mochi', birthday: DateTime(2033, 1, 15)),
      ]);
      final ScheduledNotice notice = n.scheduled.values.single;
      expect(notice.at, DateTime(2034, 1, 15, 8));
      expect(notice.payload, 'birthday|p1');
    },
  );

  test('memorial and no-birthday pets: no reminder', () async {
    final FakeLocalNotificationService n = await _start([
      _pet('p1', 'Mochi', birthday: DateTime(2030, 6, 15), passed: true),
      _pet('p2', 'Bantay'),
    ]);
    expect(n.scheduled, isEmpty);
  });

  test('record taps still parse; bad birthday payloads are ignored', () {
    final ReminderTap? record = ReminderTap.parse('record|p1|r1');
    expect(record!.birthday, isFalse);
    expect(record.recordId, 'r1');
    expect(ReminderTap.parse('birthday|'), isNull);
    expect(ReminderTap.parse('birthday|p1|x'), isNull);
    expect(const ReminderTap.birthday('p1').payload, 'birthday|p1');
  });
}
