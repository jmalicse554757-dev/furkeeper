import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

const Pet _bantay = Pet(id: 'p1', name: 'Bantay', species: Species.dog);

PetRecord _record(
  String id, {
  DateTime? due,
  String title = 'Deworming',
  RecordType type = RecordType.deworming,
}) => PetRecord(
  id: id,
  petId: 'p1',
  type: type,
  title: title,
  dateGiven: DateTime(2026, 8, 1),
  nextDue: due,
);

List<PlannedReminder> _plan(List<PetRecord> records, {required DateTime now}) =>
    ReminderPlanner.plan(
      [_bantay],
      {'p1': records},
      const ReminderTimes(),
      now,
    );

void main() {
  group('quiet hours edges', () {
    final DateTime day = DateTime(2026, 11, 30);

    test('9:59 PM stays; 10:00 PM moves to next morning', () {
      expect(
        ReminderTimes.from(const UserSettings(remindAt: '21:59')).at(day),
        DateTime(2026, 11, 30, 21, 59),
      );
      expect(
        ReminderTimes.from(const UserSettings(remindAt: '22:00')).at(day),
        DateTime(2026, 12, 1, 7),
      );
    });

    test('6:59 AM moves to 7:00 AM; 7:00 AM stays', () {
      expect(
        ReminderTimes.from(const UserSettings(remindAt: '06:59')).at(day),
        DateTime(2026, 11, 30, 7),
      );
      expect(
        ReminderTimes.from(const UserSettings(remindAt: '07:00')).at(day),
        DateTime(2026, 11, 30, 7),
      );
    });
  });

  test('overdue reminders are daily for days 1–3, then weekly', () {
    final List<PlannedReminder> reminders = _plan([
      _record('overdue', due: DateTime(2026, 11, 10)),
    ], now: DateTime(2026, 11, 11, 6));

    expect(
      reminders.where((r) => r.kind == ReminderKind.overdue).map((r) => r.at),
      [
        DateTime(2026, 11, 11, 8),
        DateTime(2026, 11, 12, 8),
        DateTime(2026, 11, 13, 8),
        DateTime(2026, 11, 20, 8),
        DateTime(2026, 11, 27, 8),
        DateTime(2026, 12, 4, 8),
        DateTime(2026, 12, 11, 8),
        DateTime(2026, 12, 18, 8),
        DateTime(2026, 12, 25, 8),
        DateTime(2027, 1, 1, 8),
        DateTime(2027, 1, 8, 8),
      ],
    );
  });

  group('400-day upcoming, 60-day overdue (Decisions Log Nov 23)', () {
    final DateTime now = DateTime(2026, 11, 21, 9);
    final DateTime overdueUntil = DateTime(2026, 11, 21 + 60);
    bool isOverdue(PlannedReminder r) => r.kind == ReminderKind.overdue;

    /// [n] deworming records that are already overdue (due Oct 1 + i).
    List<PetRecord> overdueRecords(int n) => [
      for (int i = 0; i < n; i++)
        _record('late$i', due: DateTime(2026, 10, 1 + i), title: 'Late $i'),
    ];

    final PetRecord rabies = _record(
      'rabies',
      type: RecordType.vaccine,
      title: 'Anti-rabies',
      due: DateTime(2026, 11, 21 + 362),
    );

    test('a record due in 300 days gets its 3 reminders without an app '
        'open', () {
      final DateTime due = DateTime(2026, 11, 21 + 300);
      final List<PlannedReminder> p = _plan([
        _record('far', due: due),
      ], now: now);
      expect(p.map((r) => (r.kind, r.at)), [
        (ReminderKind.d3, DateTime(due.year, due.month, due.day - 3, 8)),
        (ReminderKind.d1, DateTime(due.year, due.month, due.day - 1, 8)),
        (ReminderKind.d0, DateTime(due.year, due.month, due.day, 8)),
      ]);
    });

    test('3 overdue records + anti-rabies due in 362 days: rabies d3/d1/d0 '
        'are planned', () {
      final List<PlannedReminder> p = _plan([
        ...overdueRecords(3),
        rabies,
      ], now: now);
      expect(p.where((r) => r.recordId == 'rabies').map((r) => r.kind), [
        ReminderKind.d3,
        ReminderKind.d1,
        ReminderKind.d0,
      ]);
      expect(p.where(isOverdue), isNotEmpty);
    });

    test('overdue repeats never push out an upcoming reminder (cap full)', () {
      // 40 overdue records give far more than 120 overdue repeats.
      final List<PlannedReminder> p = _plan([
        ...overdueRecords(40),
        rabies,
      ], now: now);
      expect(p, hasLength(ReminderPlanner.maxScheduled));
      expect(p.where((r) => r.recordId == 'rabies').map((r) => r.kind), [
        ReminderKind.d3,
        ReminderKind.d1,
        ReminderKind.d0,
      ]);
      expect(p.where(isOverdue), hasLength(ReminderPlanner.maxScheduled - 3));
    });

    test('never more than 120; overdue repeats only within today + 60 days; '
        'earliest first', () {
      final List<PlannedReminder> p = _plan([
        ...overdueRecords(40),
        for (int i = 0; i < 20; i++)
          _record('soon$i', due: DateTime(2027, 1, 1 + 7 * i), title: 'S$i'),
      ], now: now);
      expect(p.length, lessThanOrEqualTo(ReminderPlanner.maxScheduled));
      expect(p.where((r) => !isOverdue(r)), hasLength(60));
      for (final PlannedReminder r in p.where(isOverdue)) {
        expect(r.at.isBefore(overdueUntil), isTrue, reason: '${r.at}');
      }
      for (int i = 1; i < p.length; i++) {
        expect(p[i].at.isBefore(p[i - 1].at), isFalse);
      }
    });

    test('the 120 cap keeps the soonest upcoming reminders', () {
      // 60 records due Dec 1 to Jan 29: 180 upcoming reminders.
      final List<PetRecord> records = [
        for (int i = 0; i < 60; i++)
          _record('r$i', due: DateTime(2026, 12, 1 + i), title: 'Record $i'),
      ];
      final List<DateTime> expected = [
        for (int i = 0; i < 60; i++)
          for (final int offset in [-3, -1, 0])
            DateTime(2026, 12, 1 + i + offset, 8),
      ]..sort();

      final List<PlannedReminder> actual = _plan(records, now: now);
      expect(actual, hasLength(ReminderPlanner.maxScheduled));
      expect(actual.where(isOverdue), isEmpty);
      expect(
        actual.map((r) => r.at),
        expected.take(ReminderPlanner.maxScheduled),
      );
    });
  });

  // "All chips off → nothing" and "memorial pet → nothing" are already in
  // reminder_plan_test.dart ("a chip turned off…", "what is never planned").
}
