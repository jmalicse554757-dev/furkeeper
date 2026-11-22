import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

const Pet _bantay = Pet(id: 'p1', name: 'Bantay', species: Species.dog);

PetRecord _rec(
  String id, {
  DateTime? due,
  DateTime? given,
  bool d3 = true,
  bool d1 = true,
  bool d0 = true,
  bool done = false,
  DateTime? created,
  String petId = 'p1',
}) => PetRecord(
  id: id,
  petId: petId,
  type: RecordType.deworming,
  title: 'Deworming',
  dateGiven: given ?? DateTime(2026, 8, 1),
  nextDue: due,
  remindD3: d3,
  remindD1: d1,
  remindD0: d0,
  doneAt: done ? DateTime(2026, 11, 1) : null,
  createdAt: created ?? DateTime(2026, 8, 1),
);

List<PlannedReminder> _plan(
  List<PetRecord> records, {
  DateTime? now,
  ReminderTimes times = const ReminderTimes(),
  List<Pet> pets = const [_bantay],
}) => ReminderPlanner.plan(
  pets,
  {'p1': records},
  times,
  now ?? DateTime(2026, 11, 21, 9),
);

void main() {
  group('BR-17: 3 days, 1 day, on the day at the reminder time', () {
    test('default 8:00 AM', () {
      final List<PlannedReminder> p = _plan([
        _rec('r', due: DateTime(2026, 11, 30)),
      ]);
      expect(p.take(3).map((r) => (r.kind, r.at)), [
        (ReminderKind.d3, DateTime(2026, 11, 27, 8)),
        (ReminderKind.d1, DateTime(2026, 11, 29, 8)),
        (ReminderKind.d0, DateTime(2026, 11, 30, 8)),
      ]);
    });

    test('a chip turned off is skipped; all off = nothing, no overdue', () {
      final List<PlannedReminder> p = _plan([
        _rec('r', due: DateTime(2026, 11, 30), d1: false),
      ]);
      expect(
        p.where((r) => r.kind != ReminderKind.overdue).map((r) => r.kind),
        [ReminderKind.d3, ReminderKind.d0],
      );
      expect(
        _plan([
          _rec(
            'r',
            due: DateTime(2026, 11, 30),
            d3: false,
            d1: false,
            d0: false,
          ),
        ]),
        isEmpty,
      );
    });

    test('the user time from settings (e.g. 6:30 PM)', () {
      final ReminderTimes t = ReminderTimes.from(
        const UserSettings(remindAt: '18:30'),
      );
      final PlannedReminder d0 = _plan([
        _rec('r', due: DateTime(2026, 11, 30)),
      ], times: t).firstWhere((r) => r.kind == ReminderKind.d0);
      expect(d0.at, DateTime(2026, 11, 30, 18, 30));
    });

    test('past times are not scheduled', () {
      final List<PlannedReminder> p = _plan([
        _rec('r', due: DateTime(2026, 11, 23)),
      ], now: DateTime(2026, 11, 21, 9));
      // d3 (Nov 20) is past; d1 Nov 22, d0 Nov 23 remain.
      expect(p.first.kind, ReminderKind.d1);
    });
  });

  group('BR-18: quiet hours 10 PM–7 AM', () {
    test('a time inside quiet hours moves to 7:00 AM', () {
      final ReminderTimes late = ReminderTimes.from(
        const UserSettings(remindAt: '23:15'),
      );
      expect(late.at(DateTime(2026, 11, 30)), DateTime(2026, 12, 1, 7));
      final ReminderTimes early = ReminderTimes.from(
        const UserSettings(remindAt: '05:00'),
      );
      expect(early.at(DateTime(2026, 11, 30)), DateTime(2026, 11, 30, 7));
    });

    test('nothing is ever planned between 10 PM and 7 AM', () {
      for (final String time in ['21:59', '22:00', '03:00', '06:59', '07:00']) {
        final ReminderTimes t = ReminderTimes.from(
          UserSettings(remindAt: time),
        );
        for (final PlannedReminder r in _plan([
          _rec('r', due: DateTime(2026, 12, 10)),
        ], times: t)) {
          final int m = r.at.hour * 60 + r.at.minute;
          expect(
            m >= 22 * 60 || m < 7 * 60,
            isFalse,
            reason: '$time → ${r.at}',
          );
        }
      }
    });

    test('a bad settings value falls back to the defaults', () {
      final ReminderTimes t = ReminderTimes.from(
        const UserSettings(remindAt: '8am', quietFrom: '25:00'),
      );
      expect((t.remindAt, t.quietFrom, t.quietTo), (480, 1320, 420));
    });
  });

  group('BR-20: overdue daily ×3, then weekly', () {
    test('due Nov 10, now Nov 11 morning', () {
      final List<PlannedReminder> p = _plan([
        _rec('r', due: DateTime(2026, 11, 10)),
      ], now: DateTime(2026, 11, 11, 6));
      final List<DateTime> days = [
        for (final PlannedReminder r in p.take(6)) r.at,
      ];
      expect(days, [
        DateTime(2026, 11, 11, 8),
        DateTime(2026, 11, 12, 8),
        DateTime(2026, 11, 13, 8),
        DateTime(2026, 11, 20, 8),
        DateTime(2026, 11, 27, 8),
        DateTime(2026, 12, 4, 8),
      ]);
      expect(p.every((r) => r.kind == ReminderKind.overdue), isTrue);
    });

    test('long overdue: only the weekly ones ahead, within 60 days', () {
      final List<PlannedReminder> p = _plan([
        _rec('r', due: DateTime(2026, 6, 1)),
      ]);
      expect(p, isNotEmpty);
      expect(p.length, lessThanOrEqualTo(9));
      for (int i = 1; i < p.length; i++) {
        expect(p[i].at.difference(p[i - 1].at).inDays, 7);
      }
    });
  });

  group('what is never planned', () {
    test('done, one-off, replaced records; memorial pets (BR-10)', () {
      expect(
        _plan([_rec('r', due: DateTime(2026, 12, 1), done: true)]),
        isEmpty,
      );
      expect(_plan([_rec('r')]), isEmpty);
      expect(
        _plan([
          _rec(
            'new',
            given: DateTime(2026, 11, 20),
            due: DateTime(2027, 2, 20),
          ),
          _rec('old', given: DateTime(2026, 8, 1), due: DateTime(2026, 11, 1)),
        ]).every((r) => r.recordId == 'new'),
        isTrue,
      );
      expect(
        _plan(
          [_rec('r', due: DateTime(2026, 12, 1))],
          pets: [_bantay.copyWith(passedAway: true)],
        ),
        isEmpty,
      );
    });

    test('at most 120, earliest first', () {
      final List<PetRecord> many = [
        for (int i = 0; i < 60; i++)
          _rec(
            'r$i',
            due: DateTime(2026, 12, 1 + i % 28),
          ).copyWith(title: 'Item $i'),
      ];
      final List<PlannedReminder> p = _plan(many);
      expect(p.length, ReminderPlanner.maxScheduled);
      for (int i = 1; i < p.length; i++) {
        expect(p[i].at.isBefore(p[i - 1].at), isFalse);
      }
    });
  });

  test('stable positive ids, different per record/kind/day', () {
    final int a = ReminderPlanner.idFor('r1|d3|2026-11-27');
    expect(a, ReminderPlanner.idFor('r1|d3|2026-11-27'));
    expect(a, isNot(ReminderPlanner.idFor('r1|d1|2026-11-27')));
    expect(a, greaterThan(0));
    expect(a, lessThan(1 << 31));
  });

  test('texts (prototype pages 17 and 24), never doses', () {
    final PetRecord r = _rec('r', due: DateTime(2026, 10, 30));
    expect(ReminderPlanner.texts(_bantay, r, ReminderKind.d3), (
      'Deworming in 3 days',
      'Bantay · Fri, Oct 30. Mochi will remind you again 1 day before.',
    ));
    expect(ReminderPlanner.texts(_bantay, r, ReminderKind.overdue), (
      'Deworming is overdue',
      'Bantay was due Oct 30. Give it today or mark it done.',
    ));
    expect(
      ReminderPlanner.texts(
        _bantay,
        r.copyWith(remindD1: false),
        ReminderKind.d3,
      ).$2,
      'Bantay · Fri, Oct 30.',
    );
  });

  test('history: gone out in the last 30 days, after the record was added', () {
    final List<PlannedReminder> h = ReminderPlanner.history(
      const [_bantay],
      {
        'p1': [
          _rec(
            'r',
            due: DateTime(2026, 11, 18),
            created: DateTime(2026, 11, 16),
          ),
        ],
      },
      const ReminderTimes(),
      DateTime(2026, 11, 21, 9),
    );
    // d3 Nov 15 was before the record existed → left out.
    expect(h.map((r) => (r.kind, r.at.day)), [
      (ReminderKind.overdue, 21),
      (ReminderKind.overdue, 20),
      (ReminderKind.overdue, 19),
      (ReminderKind.d0, 18),
      (ReminderKind.d1, 17),
    ]);
  });
}
