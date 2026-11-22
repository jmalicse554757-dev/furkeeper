import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/ui/reminders/notification_feed.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

const Pet _bantay = Pet(id: 'p1', name: 'Bantay', species: Species.dog);
final DateTime _now = DateTime(2026, 11, 21, 9);

PetRecord _r(
  String id, {
  required DateTime due,
  DateTime? done,
  DateTime? given,
  String title = 'Deworming',
}) => PetRecord(
  id: id,
  petId: 'p1',
  type: RecordType.deworming,
  title: title,
  dateGiven: given ?? DateTime(2026, 9, 1),
  nextDue: due,
  doneAt: done,
  createdAt: given ?? DateTime(2026, 9, 1),
);

List<FeedEntry> _feed(
  List<PetRecord> records, {
  List<AppUpdate> updates = const [],
  Set<String> read = const {},
  List<Pet> pets = const [_bantay],
}) => buildFeed(
  pets: pets,
  byPet: {'p1': records},
  times: const ReminderTimes(),
  now: _now,
  updates: updates,
  readKeys: read,
);

void main() {
  test('reminders that went out, newest first, with overdue flag', () {
    final List<FeedEntry> f = _feed([_r('r', due: DateTime(2026, 11, 20))]);
    expect(f.map((e) => e.title).take(3), [
      'Deworming is overdue',
      'Deworming is due today',
      'Deworming tomorrow',
    ]);
    expect(f.first.overdue, isTrue);
    expect(f.first.at, DateTime(2026, 11, 21, 8));
    expect(f.first.recordId, 'r');
    expect(f.first.kind, FeedKind.reminder);
    expect(f.first.read, isFalse);
  });

  test('read keys come from the phone', () {
    final FeedEntry first = _feed([_r('r', due: DateTime(2026, 11, 20))]).first;
    expect(
      _feed(
        [_r('r', due: DateTime(2026, 11, 20))],
        read: {first.key},
      ).first.read,
      isTrue,
    );
  });

  test('"X done" with the next due month, opens the next record', () {
    final List<FeedEntry> f = _feed([
      _r('next', due: DateTime(2027, 2, 18), given: DateTime(2026, 11, 18)),
      _r('old', due: DateTime(2026, 11, 20), done: DateTime(2026, 11, 18, 10)),
    ]);
    final FeedEntry done = f.firstWhere((e) => e.key == 'done|old');
    expect(done.title, 'Deworming done');
    expect(done.body, "Bantay's record was saved. Next one is due Feb 2027.");
    expect(done.recordId, 'next');
  });

  test('updates mixed in by time; memorial pets have no entries', () {
    final List<FeedEntry> f = _feed(
      [_r('r', due: DateTime(2026, 11, 20))],
      updates: [
        AppUpdate(
          id: 'u1',
          title: 'Your report FK-0042 is in review',
          body: 'Thanks!',
          read: false,
          createdAt: DateTime(2026, 11, 21, 7, 12),
        ),
      ],
    );
    final int i = f.indexWhere((e) => e.kind == FeedKind.update);
    expect(f[i].title, 'Your report FK-0042 is in review');
    expect(f[i - 1].at, DateTime(2026, 11, 21, 8));
    expect(
      _feed(
        [_r('r', due: DateTime(2026, 11, 20))],
        pets: [_bantay.copyWith(passedAway: true)],
      ),
      isEmpty,
    );
  });

  test('AppUpdate.fromMap: only in-app links; bad docs skipped', () {
    final AppUpdate? u = AppUpdate.fromMap('u', {
      'title': 'T',
      'body': 'B',
      'createdAt': DateTime(2026, 11, 1),
      'link': 'https://evil.example',
      'read': true,
    });
    expect(u!.link, isNull);
    expect(u.read, isTrue);
    expect(AppUpdate.fromMap('u', {'title': 'T'}), isNull);
  });
}
