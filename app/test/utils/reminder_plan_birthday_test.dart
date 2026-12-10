import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/reminder_plan.dart';

Pet _pet(String id, {DateTime? birthday, bool passedAway = false}) => Pet(
  id: id,
  name: 'Mochi',
  species: Species.cat,
  birthday: birthday,
  passedAway: passedAway,
  createdAt: DateTime(2028, 1, 1),
);

void main() {
  test('D8: the morning of the next birthday, at the reminder time', () {
    final List<PlannedBirthday> plan = ReminderPlanner.birthdays(
      [_pet('a', birthday: DateTime(2030, 6, 15))],
      const ReminderTimes(),
      DateTime(2033, 6, 1, 9),
    );
    expect(plan.single.at, DateTime(2033, 6, 15, 8));
    expect(plan.single.petId, 'a');
    expect(plan.single.id, ReminderPlanner.idFor('birthday|a|2033'));
  });

  test('BR-18: a reminder time in quiet hours moves to their end', () {
    final List<PlannedBirthday> plan = ReminderPlanner.birthdays(
      [_pet('a', birthday: DateTime(2030, 6, 15))],
      const ReminderTimes(
        remindAt: 6 * 60,
        quietFrom: 22 * 60,
        quietTo: 7 * 60,
      ),
      DateTime(2033, 6, 1, 9),
    );
    expect(plan.single.at, DateTime(2033, 6, 15, 7));
  });

  test('today after the reminder time: none (the card covers today)', () {
    expect(
      ReminderPlanner.birthdays(
        [_pet('a', birthday: DateTime(2030, 6, 15))],
        const ReminderTimes(),
        DateTime(2033, 6, 15, 9),
      ),
      isEmpty,
    );
    // Before 8:00 on the day: still today's.
    expect(
      ReminderPlanner.birthdays(
        [_pet('a', birthday: DateTime(2030, 6, 15))],
        const ReminderTimes(),
        DateTime(2033, 6, 15, 6),
      ).single.at,
      DateTime(2033, 6, 15, 8),
    );
  });

  test('Feb 29 birthday in a non-leap year: Feb 28', () {
    expect(
      ReminderPlanner.birthdays(
        [_pet('a', birthday: DateTime(2028, 2, 29))],
        const ReminderTimes(),
        DateTime(2031, 1, 10),
      ).single.at,
      DateTime(2031, 2, 28, 8),
    );
  });

  test('monthly milestone day: no reminder for it, only the next birthday', () {
    // Jun 15 2033: 5 months old.
    expect(
      ReminderPlanner.birthdays(
        [_pet('a', birthday: DateTime(2033, 1, 15))],
        const ReminderTimes(),
        DateTime(2033, 6, 15, 6),
      ).single.at,
      DateTime(2034, 1, 15, 8),
    );
  });

  test('memorial and no-birthday pets: none', () {
    expect(
      ReminderPlanner.birthdays(
        [
          _pet('a', birthday: DateTime(2030, 6, 15), passedAway: true),
          _pet('b'),
        ],
        const ReminderTimes(),
        DateTime(2033, 6, 1),
      ),
      isEmpty,
    );
  });

  test('lock screen text names no pet', () {
    const String text = '$birthdayNoticeTitle $birthdayNoticeBody';
    expect(text, 'A pet milestone today 🎉 Open FurKeeper to celebrate.');
    expect(text, isNot(contains('Mochi')));
  });
}
