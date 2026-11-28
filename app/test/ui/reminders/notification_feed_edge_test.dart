import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/ui/reminders/notification_feed.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

const Pet _bantay = Pet(id: 'p1', name: 'Bantay', species: Species.dog);
const Pet _muning = Pet(id: 'p2', name: 'Muning', species: Species.cat);

// M5 edge cases for the Notifications list (buildFeed + ReminderPlanner
// history): the 30-day window, quiet hours, chips, done records and updates.
//
// Already covered by notification_feed_test.dart, not repeated here: the
// newest-first order, the read flag from phone keys, "X done" with the next
// due month, updates mixed in by time, a memorial pet giving nothing, and
// AppUpdate.fromMap.
//
// Already covered by reminder_plan_edge_test.dart / reminder_plan_test.dart:
// ReminderTimes.at for 21:59/22:00/06:59/07:00 and the daily-then-weekly
// overdue days for plan(); the feed cases below check what the LIST shows.

PetRecord _record(
  String id, {
  DateTime? due,
  DateTime? given,
  String title = 'Deworming',
  RecordType type = RecordType.deworming,
  bool d3 = true,
  bool d1 = true,
  bool d0 = true,
  DateTime? done,
  DateTime? created,
  String petId = 'p1',
}) => PetRecord(
  id: id,
  petId: petId,
  type: type,
  title: title,
  dateGiven: given ?? DateTime(2026, 10, 1),
  nextDue: due,
  remindD3: d3,
  remindD1: d1,
  remindD0: d0,
  doneAt: done,
  createdAt: created ?? given ?? DateTime(2026, 10, 1),
);

List<FeedEntry> _feed(
  List<PetRecord> records, {
  required DateTime now,
  ReminderTimes times = const ReminderTimes(),
  List<AppUpdate> updates = const [],
  Set<String> read = const {},
  List<Pet> pets = const [_bantay],
  Map<String, List<PetRecord>>? byPet,
}) => buildFeed(
  pets: pets,
  byPet: byPet ?? {'p1': records},
  times: times,
  now: now,
  updates: updates,
  readKeys: read,
);

/// (kind name, time) of each reminder entry, newest first. "X done" rows
/// read as 'done'.
List<(String, DateTime)> _rows(List<FeedEntry> f) => [
  for (final FeedEntry e in f)
    if (e.kind == FeedKind.reminder)
      (e.key.startsWith('done|') ? 'done' : e.key.split('|')[1], e.at),
];

AppUpdate _update(String id, DateTime at, {bool read = false}) => AppUpdate(
  id: id,
  title: 'Your report $id is in review',
  body: 'Thanks!',
  read: read,
  createdAt: at,
);

void main() {
  group('the last 30 days', () {
    test('an overdue day exactly 30 days ago is left out, 29 days is not', () {
      // Due Oct 21: overdue +1 Oct 22 (exactly 30 days before Nov 21 08:00),
      // +2 Oct 23, +3 Oct 24, +10 Oct 31, +17 Nov 7, +24 Nov 14, +31 Nov 21.
      final List<FeedEntry> f = _feed(
        [_record('r', due: DateTime(2026, 10, 21))],
        now: DateTime(2026, 11, 21, 8),
      );
      expect(_rows(f), [
        // Due +31 is today 08:00: not after now, so it is already out.
        ('overdue', DateTime(2026, 11, 21, 8)),
        ('overdue', DateTime(2026, 11, 14, 8)),
        ('overdue', DateTime(2026, 11, 7, 8)),
        ('overdue', DateTime(2026, 10, 31, 8)),
        ('overdue', DateTime(2026, 10, 24, 8)),
        ('overdue', DateTime(2026, 10, 23, 8)),
      ]);
      expect(f.every((FeedEntry e) => e.overdue), isTrue);
    });

    test('"X done" exactly 30 days ago shows; 30 days + 1 min does not', () {
      final DateTime now = DateTime(2026, 11, 21, 9);
      List<FeedEntry> feed(DateTime done) =>
          _feed([_record('r', due: DateTime(2027, 2, 1), done: done)], now: now);
      expect(feed(DateTime(2026, 10, 22, 9)), hasLength(1));
      expect(feed(DateTime(2026, 10, 22, 8, 59)), isEmpty);
    });

    test('a done time after now (the phone clock is behind) shows nothing', () {
      final List<FeedEntry> f = _feed(
        [_record('r', due: DateTime(2027, 2, 1), done: DateTime(2026, 11, 22))],
        now: DateTime(2026, 11, 21, 9),
      );
      expect(f, isEmpty);
    });

    test('"X done" and reminders use the same 30-day cut-off in one list', () {
      final List<FeedEntry> f = _feed(
        [
          _record('done', due: DateTime(2027, 2, 1), done: DateTime(2026, 11, 1)),
          _record(
            'open',
            due: DateTime(2026, 11, 10),
            type: RecordType.vaccine,
            title: 'Anti-rabies',
          ),
        ],
        now: DateTime(2026, 11, 21, 9),
      );
      expect(_rows(f).map((r) => r.$1), [
        'overdue',
        'overdue',
        'overdue',
        'overdue',
        'd0',
        'd1',
        'd3',
        'done',
      ]);
      expect(f.last.key, 'done|done');
    });
  });

  group('never before the record was added', () {
    test('added today 07:00, due in 3 days: today 08:00 d3 shows', () {
      final List<FeedEntry> f = _feed(
        [
          _record(
            'r',
            due: DateTime(2026, 11, 24),
            created: DateTime(2026, 11, 21, 7),
          ),
        ],
        now: DateTime(2026, 11, 21, 9),
      );
      // Only d3 has gone out; d1 and d0 are still ahead.
      expect(_rows(f), [('d3', DateTime(2026, 11, 21, 8))]);
    });

    test('added at exactly the reminder time: that d3 is left out', () {
      final List<FeedEntry> f = _feed(
        [
          _record(
            'r',
            due: DateTime(2026, 11, 24),
            created: DateTime(2026, 11, 21, 8),
          ),
        ],
        now: DateTime(2026, 11, 21, 9),
      );
      expect(_rows(f), isEmpty, reason: 'strict isAfter');
    });

    test('added after 08:00 today: only d1 and d0', () {
      final List<FeedEntry> f = _feed(
        [
          _record(
            'r',
            due: DateTime(2026, 11, 24),
            created: DateTime(2026, 11, 21, 8, 30),
          ),
        ],
        now: DateTime(2026, 11, 21, 9),
      );
      expect(_rows(f), isEmpty);
    });
  });

  test('a due time of 00:00 or 23:59 gives the same reminder days', () {
    final DateTime now = DateTime(2026, 11, 21, 9);
    final List<(String, DateTime)> early = _rows(
      _feed([_record('r', due: DateTime(2026, 11, 21))], now: now),
    );
    final List<(String, DateTime)> late = _rows(
      _feed([_record('r', due: DateTime(2026, 11, 21, 23, 59))], now: now),
    );
    expect(late, early);
    expect(early.first, ('d0', DateTime(2026, 11, 21, 8)));
  });

  group('quiet hours (BR-18) as the list shows them', () {
    final DateTime now = DateTime(2026, 11, 21, 9);
    final PetRecord dueToday = _record('r', due: DateTime(2026, 11, 21));

    test('a 22:00 reminder time moves to 07:00 next morning', () {
      final List<FeedEntry> f = _feed(
        [dueToday],
        now: now,
        times: ReminderTimes.from(const UserSettings(remindAt: '22:00')),
      );
      // Today's d0 would be Nov 22 07:00 (still ahead) → not in the list yet.
      expect(_rows(f), [
        ('d1', DateTime(2026, 11, 21, 7)),
        ('d3', DateTime(2026, 11, 19, 7)),
      ]);
    });

    test('06:59 and 07:00 both show 07:00 the same day', () {
      List<FeedEntry> feed(String time) => _feed(
        [dueToday],
        now: now,
        times: ReminderTimes.from(UserSettings(remindAt: time)),
      );
      expect(_rows(feed('06:59')).first, ('d0', DateTime(2026, 11, 21, 7)));
      expect(_rows(feed('07:00')), _rows(feed('06:59')));
    });

    test('a 21:59 reminder stays at 21:59, so today\'s d0 is not out yet', () {
      final List<FeedEntry> f = _feed(
        [dueToday],
        now: now,
        times: ReminderTimes.from(const UserSettings(remindAt: '21:59')),
      );
      expect(_rows(f).map((r) => r.$1), ['d1', 'd3']);
      expect(_rows(f).first.$2, DateTime(2026, 11, 20, 21, 59));
    });
  });

  group('chips and done records', () {
    test('all three chips off: no d3/d1/d0 and no overdue at all', () {
      final List<FeedEntry> f = _feed(
        [
          _record(
            'r',
            due: DateTime(2026, 10, 21),
            d3: false,
            d1: false,
            d0: false,
          ),
        ],
        now: DateTime(2026, 11, 21, 9),
      );
      expect(f, isEmpty);
      // Its "done" entry still shows once it's marked done.
      expect(
        _feed(
          [
            _record(
              'r',
              due: DateTime(2026, 10, 21),
              d3: false,
              d1: false,
              d0: false,
              done: DateTime(2026, 11, 20, 10),
            ),
          ],
          now: DateTime(2026, 11, 21, 9),
        ).single.key,
        'done|r',
      );
    });

    test('one chip off keeps the other two', () {
      final List<FeedEntry> f = _feed(
        [_record('r', due: DateTime(2026, 11, 21), d1: false)],
        now: DateTime(2026, 11, 21, 9),
      );
      expect(_rows(f).map((r) => r.$1), ['d0', 'd3']);
    });

    test('a record marked done drops all its overdue items', () {
      final List<FeedEntry> f = _feed(
        [
          _record(
            'r',
            due: DateTime(2026, 11, 10),
            done: DateTime(2026, 11, 18, 10),
          ),
        ],
        now: DateTime(2026, 11, 21, 9),
      );
      expect(_rows(f).map((r) => r.$1), ['done']);
      expect(f.single.title, 'Deworming done');
      expect(f.single.body, "Bantay's record was saved.");
      expect(f.single.recordId, 'r');
    });

    test('a done record with a newer open one points at the newer one', () {
      final List<FeedEntry> f = _feed(
        [
          _record('next', due: DateTime(2027, 2, 18), given: DateTime(2026, 11, 18)),
          _record(
            'old',
            due: DateTime(2026, 11, 20),
            done: DateTime(2026, 11, 18, 10),
          ),
        ],
        now: DateTime(2026, 11, 21, 9),
      );
      final FeedEntry done = f.firstWhere((e) => e.key == 'done|old');
      expect(done.recordId, 'next');
      expect(_rows(f).where((r) => r.$1 == 'overdue'), isEmpty);
    });

    test('a deleted record leaves nothing behind, even with its read key', () {
      final List<FeedEntry> f = _feed(
        const [],
        now: DateTime(2026, 11, 21, 9),
        read: {'r|d0|2026-11-21'},
        byPet: const {'p1': []},
      );
      expect(f, isEmpty);
    });
  });

  test('two pets: a memorial pet adds nothing, the living one still does', () {
    final List<FeedEntry> f = _feed(
      const [],
      now: DateTime(2026, 11, 21, 9),
      pets: [
        _bantay,
        _muning.copyWith(passedAway: true),
      ],
      byPet: {
        'p1': [_record('r', due: DateTime(2026, 11, 21))],
        'p2': [_record('m', due: DateTime(2026, 11, 21), petId: 'p2')],
      },
    );
    expect(f.every((FeedEntry e) => e.petId == 'p1'), isTrue);
    expect(f.map((e) => e.key), isNot(contains('m|d0|2026-11-21')));
  });

  test('overdue flag and record type are set per entry', () {
    final List<FeedEntry> f = _feed(
      [
        _record(
          'v',
          due: DateTime(2026, 11, 21),
          type: RecordType.vaccine,
          title: 'Anti-rabies',
        ),
      ],
      now: DateTime(2026, 11, 21, 9),
    );
    expect(f.map((e) => (e.key.split('|')[1], e.overdue)), [
      ('d0', false),
      ('d1', false),
      ('d3', false),
    ]);
    expect(f.every((FeedEntry e) => e.recordType == RecordType.vaccine), isTrue);
    expect(f.every((FeedEntry e) => e.petId == 'p1'), isTrue);
  });

  group('read state and updates', () {
    final DateTime now = DateTime(2026, 11, 21, 9);

    test('a key for another day does not mark today\'s entry read', () {
      final List<FeedEntry> f = _feed(
        [_record('r', due: DateTime(2026, 11, 21))],
        now: now,
        read: {'r|d0|2026-11-20', 'r|d1|2026-11-21'},
      );
      expect(f, isNotEmpty);
      expect(f.every((FeedEntry e) => !e.read), isTrue);
    });

    test('an update is read only when its own `read` is true', () {
      final List<FeedEntry> f = _feed(
        const [],
        now: now,
        updates: [_update('u1', DateTime(2026, 11, 21, 7)), _update('u2', DateTime(2026, 11, 21, 6), read: true)],
        read: {'update|u1'},
      );
      expect(f.firstWhere((e) => e.updateId == 'u1').read, isFalse);
      expect(f.firstWhere((e) => e.updateId == 'u2').read, isTrue);
      expect(f.every((e) => e.kind == FeedKind.update), isTrue);
    });

    test('marking an update read does not use a reminder key', () {
      final List<FeedEntry> f = _feed(
        [_record('r', due: DateTime(2026, 11, 21))],
        now: now,
        updates: [_update('u1', DateTime(2026, 11, 21, 7))],
        read: {'r|d0|2026-11-21'},
      );
      final FeedEntry update = f.firstWhere((e) => e.kind == FeedKind.update);
      expect(update.read, isFalse);
      expect(
        f.firstWhere((e) => e.key == 'r|d0|2026-11-21').read,
        isTrue,
      );
      expect(update.updateId, 'u1');
      expect(update.recordId, isNull);
    });
  });
}
