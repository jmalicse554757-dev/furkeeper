import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_local.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/local_notification_service.dart';
import 'package:furkeeper/utils/care_schedule.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

import '../../../helpers/fake_local_notifications.dart';
import '../../../helpers/fake_local_prefs.dart';

const AppUser _alice = AppUser(uid: 'alice', email: 'alice@example.com');
final DateTime _now = DateTime(2026, 11, 21, 9);

final Pet _bantay = Pet(
  id: 'p1',
  name: 'Bantay',
  species: Species.dog,
  createdAt: DateTime(2026, 1, 1),
);

PetRecord _deworming({DateTime? due, String id = 'r1'}) => PetRecord(
  id: id,
  petId: 'p1',
  type: RecordType.deworming,
  title: 'Deworming',
  dateGiven: DateTime(2026, 9, 1),
  nextDue: due ?? DateTime(2026, 11, 30),
  createdAt: DateTime(2026, 9, 1),
);

Future<void> _settle() async {
  for (int i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _Setup {
  _Setup({List<PetRecord>? records, AppUser? user = _alice}) {
    users = UserRepositoryFake(
      profiles: {
        'alice': const UserProfile(
          name: 'Alice',
          email: 'alice@example.com',
          policyVersion: 'v1.0',
        ),
      },
    );
    auth = AuthRepositoryFake(users: users, signedIn: user);
    pets = PetRepositoryFake(pets: [_bantay]);
    this.records = RecordRepositoryFake(records: records ?? [_deworming()]);
    repo = ReminderRepositoryLocal(
      auth: auth,
      pets: pets,
      records: this.records,
      users: users,
      notifications: notifications,
      prefs: prefs,
      now: () => _now,
      debounce: Duration.zero,
      log: logs.add,
    );
    addTearDown(repo.dispose);
  }

  late final UserRepositoryFake users;
  late final AuthRepositoryFake auth;
  late final PetRepositoryFake pets;
  late final RecordRepositoryFake records;
  final FakeLocalNotificationService notifications =
      FakeLocalNotificationService();
  final FakeLocalPrefsService prefs = FakeLocalPrefsService();
  final List<String> logs = [];
  late final ReminderRepositoryLocal repo;

  List<DateTime> get times => [
    for (final ScheduledNotice n in notifications.sorted) n.at,
  ];

  Future<void> start() async {
    await repo.start();
    await _settle();
  }
}

void main() {
  test('start: schedules d3/d1/d0 + overdue for the open record', () async {
    final _Setup s = _Setup();
    await s.start();
    expect(s.times.take(3), [
      DateTime(2026, 11, 27, 8),
      DateTime(2026, 11, 29, 8),
      DateTime(2026, 11, 30, 8),
    ]);
    final ScheduledNotice first = s.notifications.sorted.first;
    expect(first.payload, 'record|p1|r1');
    expect(s.logs.last, startsWith('Reminders scheduled: '));
    expect(s.logs.join(), isNot(contains('Bantay')));
  });

  test('F11: the lock screen never shows the pet or the record', () async {
    final _Setup s = _Setup();
    await s.start();
    expect(s.notifications.scheduled, isNotEmpty);
    for (final ScheduledNotice n in s.notifications.scheduled.values) {
      expect(n.title, reminderNoticeTitle);
      expect(n.body, reminderNoticeBody);
      expect('${n.title} ${n.body}', isNot(contains('Bantay')));
      expect('${n.title} ${n.body}', isNot(contains('Deworming')));
    }
  });

  test('BR-17: a Remind me chip turned off cancels that one at once', () async {
    final _Setup s = _Setup();
    await s.start();
    final PetRecord r = s.records.records.single;
    await s.records.updateRecord(
      _bantay,
      r,
      RecordDraft.fromRecord(r).copyWith(remindD3: false),
    );
    await _settle();
    expect(s.times.first, DateTime(2026, 11, 29, 8));
  });

  test(
    'BR-19: edit due date, delete record → re-planned / cancelled',
    () async {
      final _Setup s = _Setup();
      await s.start();
      PetRecord r = s.records.records.single;
      await s.records.updateRecord(
        _bantay,
        r,
        RecordDraft.fromRecord(r).copyWith(nextDue: DateTime(2026, 12, 10)),
      );
      await _settle();
      expect(s.times.first, DateTime(2026, 12, 7, 8));

      r = s.records.records.single;
      await s.records.deleteRecord(_bantay, r);
      await _settle();
      expect(s.notifications.scheduled, isEmpty);
    },
  );

  test(
    'BR-14: Mark done moves reminders to the next record; Undo back',
    () async {
      final _Setup s = _Setup(
        records: [_deworming(due: DateTime(2026, 11, 20))],
      );
      await s.start();
      expect(s.notifications.sorted.first.payload, 'record|p1|r1');

      final PetRecord old = s.records.records.single;
      await s.records.markDone(
        _bantay,
        old,
        CareSchedule.nextAfterDone(_bantay, old, _now)!,
      );
      await _settle();
      // The next one is due Feb 21 (3 months): its 3-day, 1-day and
      // on-the-day reminders are planned at once (400-day window, Decisions
      // Log Nov 23); the done record's overdue ones are gone.
      expect(s.records.records.last.nextDue, DateTime(2027, 2, 21));
      final String nextId = s.records.records.last.id;
      expect(s.times, [
        DateTime(2027, 2, 18, 8),
        DateTime(2027, 2, 20, 8),
        DateTime(2027, 2, 21, 8),
      ]);
      expect(
        s.notifications.scheduled.values.map((n) => n.payload).toSet(),
        {'record|p1|$nextId'},
      );

      await s.records.undoMarkDone(_bantay, old, nextId);
      await _settle();
      expect(s.notifications.sorted.first.payload, 'record|p1|r1');
    },
  );

  test(
    'BR-10: memorial cancels the pet\'s reminders; removing it restores',
    () async {
      final _Setup s = _Setup();
      await s.start();
      await s.pets.markPassedAway(_bantay);
      await _settle();
      expect(s.notifications.scheduled, isEmpty);
      await s.pets.undoPassedAway(s.pets.pets.single);
      await _settle();
      expect(s.notifications.scheduled, isNotEmpty);
    },
  );

  test('BR-19: delete pet cancels its reminders', () async {
    final _Setup s = _Setup();
    await s.start();
    await s.pets.deletePet(_bantay);
    await _settle();
    expect(s.notifications.scheduled, isEmpty);
  });

  test('settings: a new reminder time re-plans', () async {
    final _Setup s = _Setup();
    await s.start();
    s.users.setProfile(
      'alice',
      const UserProfile(
        name: 'Alice',
        email: 'alice@example.com',
        policyVersion: 'v1.0',
        settings: UserSettings(remindAt: '18:30'),
      ),
    );
    await _settle();
    expect(s.times.first, DateTime(2026, 11, 27, 18, 30));
  });

  test('sign-out cancels all; signed out at start schedules nothing', () async {
    final _Setup s = _Setup();
    await s.start();
    expect(s.notifications.scheduled, isNotEmpty);
    await s.auth.signOut();
    await _settle();
    expect(s.notifications.scheduled, isEmpty);
    expect(s.notifications.calls['cancelAll'], 1);

    final _Setup out = _Setup(user: null);
    await out.start();
    expect(out.notifications.scheduled, isEmpty);
  });

  test(
    'the same plan is not sent twice; a time-zone change forces it',
    () async {
      final _Setup s = _Setup();
      await s.start();
      final int before = s.notifications.calls['replaceAll']!;
      await s.repo.onResume();
      expect(s.notifications.calls['replaceAll'], before);
      s.notifications.zoneChanges = true;
      await s.repo.onResume();
      expect(s.notifications.calls['replaceAll'], before + 1);
    },
  );

  test('taps: a reminder tap and the launch tap become ReminderTaps', () async {
    final _Setup s = _Setup();
    s.notifications.launch = 'record|p1|r1';
    final List<ReminderTap> taps = [];
    final StreamSubscription<ReminderTap> sub = s.repo.taps.listen(taps.add);
    addTearDown(sub.cancel);
    await s.start();
    s.notifications.onTap!('record|p2|r9');
    s.notifications.onTap!('garbage');
    await _settle();
    expect(taps.map((t) => '${t.petId}/${t.recordId}'), ['p1/r1', 'p2/r9']);
  });

  test('permission: request marks the explainer shown and re-plans', () async {
    final _Setup s = _Setup();
    await s.start();
    expect(await s.repo.explainerShown(), isFalse);
    expect(await s.repo.allowed(), isFalse);
    expect(await s.repo.requestPermission(), isTrue);
    expect(await s.repo.explainerShown(), isTrue);
    expect(await s.repo.allowed(), isTrue);
  });

  test('test reminder: id 1 in a minute, plan kept', () async {
    final _Setup s = _Setup();
    await s.start();
    final int planned = s.notifications.scheduled.length;
    await s.repo.sendTestReminder(const Duration(minutes: 1));
    expect(
      s.notifications.scheduled[1]!.at,
      _now.add(const Duration(minutes: 1)),
    );
    expect(s.notifications.scheduled.length, planned + 1);
  });

  test('smoke fix: a re-plan (any stream event) never cancels the test '
      'reminder', () async {
    final _Setup s = _Setup();
    await s.start();
    s.notifications.isEnabled = true;
    await s.repo.sendTestReminder(const Duration(minutes: 1));
    expect(s.notifications.scheduled.containsKey(1), isTrue);

    // A record change, a settings change and a resume all re-plan.
    final PetRecord r = s.records.records.single;
    await s.records.updateRecord(
      _bantay,
      r,
      RecordDraft.fromRecord(r).copyWith(nextDue: DateTime(2026, 12, 10)),
    );
    s.users.setProfile(
      'alice',
      const UserProfile(
        name: 'Alice',
        email: 'alice@example.com',
        policyVersion: 'v1.0',
        settings: UserSettings(remindAt: '09:00'),
      ),
    );
    s.notifications.zoneChanges = true;
    await s.repo.onResume();
    await _settle();
    expect(s.notifications.scheduled.containsKey(1), isTrue);
    expect(s.times.first.hour, 9);
  });

  test('smoke fix: test buttons ask for permission when it is off', () async {
    final _Setup s = _Setup();
    await s.start();
    expect(await s.repo.allowed(), isFalse);
    final TestNotice later = await s.repo.sendTestReminder(
      const Duration(minutes: 1),
    );
    expect(s.notifications.calls['requestPermission'], 1);
    expect(later.allowed, isTrue);
    expect(later.waiting, greaterThan(1));

    final TestNotice now = await s.repo.showTestNow();
    expect(now.allowed, isTrue);
    expect(s.notifications.shown[2], 'Test notification');
    expect(s.notifications.calls['requestPermission'], 1); // not again
  });

  test('smoke fix: permission denied → reported, nothing shown', () async {
    final _Setup s = _Setup();
    s.notifications.grant = false;
    await s.start();
    final TestNotice now = await s.repo.showTestNow();
    expect(now.allowed, isFalse);
    expect(s.notifications.shown, isEmpty);
  });

  test('planned ids never use the test ids 1 and 2', () {
    for (int i = 0; i < 2000; i++) {
      expect(ReminderPlanner.idFor('k$i'), greaterThan(2));
    }
  });

  test('ReminderTap.parse', () {
    expect(ReminderTap.parse('record|a|b')!.recordId, 'b');
    expect(ReminderTap.parse('record||b'), isNull);
    expect(ReminderTap.parse('test'), isNull);
  });
}
