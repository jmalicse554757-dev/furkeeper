import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

const Pet _bantay = Pet(id: 'p1', name: 'Bantay', species: Species.dog);

PetRecord _record(String id, {DateTime? due, String title = 'Deworming'}) =>
    PetRecord(
      id: id,
      petId: 'p1',
      type: RecordType.deworming,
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

  test('the 120 reminder cap keeps the soonest reminders', () {
    final DateTime now = DateTime(2026, 11, 21, 9);
    final List<PetRecord> records = [
      for (int i = 0; i < 60; i++)
        _record('r$i', due: DateTime(2026, 12, 1 + i), title: 'Record $i'),
    ];
    final DateTime until = DateTime(
      now.year,
      now.month,
      now.day + ReminderPlanner.horizonDays,
    );
    final List<DateTime> expected = [];
    for (int i = 0; i < 60; i++) {
      final DateTime due = DateTime(2026, 12, 1 + i);
      for (final int offset in [
        -3,
        -1,
        0,
        1,
        2,
        3,
        10,
        17,
        24,
        31,
        38,
        45,
        52,
        59,
      ]) {
        final DateTime at = DateTime(due.year, due.month, due.day + offset, 8);
        if (at.isAfter(now) && at.isBefore(until)) expected.add(at);
      }
    }
    expected.sort();

    final List<PlannedReminder> actual = _plan(records, now: now);
    expect(actual, hasLength(ReminderPlanner.maxScheduled));
    expect(
      actual.map((r) => r.at),
      expected.take(ReminderPlanner.maxScheduled),
    );
  });

  // "All chips off → nothing" and "memorial pet → nothing" are already in
  // reminder_plan_test.dart ("a chip turned off…", "what is never planned").
}
