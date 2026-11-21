import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';

/// A suggested next due date. Only a hint: the owner's vet decides. Never a
/// dose or amount (BR-42).
sealed class ScheduleSuggestion {
  const ScheduleSuggestion();

  /// The next due date for a dose given on [given] (a date only).
  DateTime nextDue(DateTime given);

  /// "every 3 weeks", "every month", "every year", "booster at 6 months
  /// old".
  String get rule;

  /// The line under "Next due" on Add record.
  String get text => 'Suggested: $rule · ask your vet';
}

/// Every [weeks] weeks.
class EveryWeeks extends ScheduleSuggestion {
  const EveryWeeks(this.weeks);

  final int weeks;

  @override
  DateTime nextDue(DateTime given) =>
      DateTime(given.year, given.month, given.day + 7 * weeks);

  @override
  String get rule => 'every $weeks weeks';
}

/// Every [months] months (kept inside the month: Jan 31 + 1 = Feb 28/29).
class EveryMonths extends ScheduleSuggestion {
  const EveryMonths(this.months);

  final int months;

  @override
  DateTime nextDue(DateTime given) => CareSchedule.addMonths(given, months);

  @override
  String get rule => switch (months) {
    1 => 'every month',
    12 => 'every year',
    _ => 'every $months months',
  };
}

/// Core shots between 16 weeks and 6 months: one booster at 6 months old,
/// at least 3 weeks after the date given.
class BoosterAtSixMonths extends ScheduleSuggestion {
  const BoosterAtSixMonths(this.birthday);

  final DateTime birthday;

  @override
  DateTime nextDue(DateTime given) {
    final DateTime sixMonths = CareSchedule.addMonths(birthday, 6);
    final DateTime minimum = const EveryWeeks(3).nextDue(given);
    return sixMonths.isBefore(minimum) ? minimum : sixMonths;
  }

  @override
  String get rule => 'booster at 6 months old';
}

/// Suggested schedules for dogs and cats by age on the date given (Master
/// Plan 8.1). Other species get none; no birthday = adult gaps.
abstract final class CareSchedule {
  /// True for an anti-rabies vaccine record (BR-15).
  static bool isRabies(PetRecord record) =>
      record.type == RecordType.vaccine && isRabiesTitle(record.title);

  static bool isRabiesTitle(String title) =>
      title.toLowerCase().contains('rabies');

  /// Core shots: 5-in-1, 4-in-1 (any "N-in-1"), FVRCP, DHPP.
  static bool isCoreShotTitle(String title) {
    final String t = title.toLowerCase();
    return RegExp(r'\d\s*-?\s*in\s*-?\s*1').hasMatch(t) ||
        t.contains('fvrcp') ||
        t.contains('dhpp');
  }

  /// BR-15 applies to dogs and cats.
  static bool needsRabies(Species species) =>
      species == Species.dog || species == Species.cat;

  /// The suggestion for a record of [type] and [title] given on
  /// [dateGiven], or null:
  /// - core shots: under 16 weeks every 3 weeks; 16 weeks to 6 months a
  ///   booster at 6 months old; then yearly
  /// - anti-rabies and other vaccines: yearly
  /// - deworming: under 3 months every 2 weeks; under 6 months monthly;
  ///   then every 3 months
  /// - flea and tick, heartworm: monthly
  /// - medication, vet visit, weight: none
  static ScheduleSuggestion? suggest({
    required RecordType type,
    required Species species,
    DateTime? birthday,
    required DateTime dateGiven,
    String title = '',
  }) {
    if (species != Species.dog && species != Species.cat) return null;
    final DateTime given = dateOnly(dateGiven);
    final DateTime? born = birthday == null ? null : dateOnly(birthday);
    bool youngerThanMonths(int months) =>
        born != null && given.isBefore(addMonths(born, months));
    bool youngerThanWeeks(int weeks) =>
        born != null &&
        given.isBefore(DateTime(born.year, born.month, born.day + 7 * weeks));

    switch (type) {
      case RecordType.vaccine:
        if (isCoreShotTitle(title) && !isRabiesTitle(title)) {
          if (youngerThanWeeks(16)) return const EveryWeeks(3);
          if (youngerThanMonths(6)) return BoosterAtSixMonths(born!);
        }
        return const EveryMonths(12);
      case RecordType.deworming:
        if (youngerThanMonths(3)) return const EveryWeeks(2);
        if (youngerThanMonths(6)) return const EveryMonths(1);
        return const EveryMonths(3);
      case RecordType.fleaTick || RecordType.heartworm:
        return const EveryMonths(1);
      case RecordType.medication || RecordType.vetVisit || RecordType.weight:
        return null;
    }
  }

  /// [date] + [months], kept inside the month (Jan 31 + 1 = Feb 28/29).
  static DateTime addMonths(DateTime date, int months) {
    final int total = date.year * 12 + (date.month - 1) + months;
    final int year = total ~/ 12;
    final int month = total % 12 + 1;
    final int lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, date.day > lastDay ? lastDay : date.day);
  }

  /// BR-15: the "Add anti-rabies record" prompt shows from 3 months old
  /// (no birthday = always).
  static bool rabiesPromptAge(Pet pet, DateTime today) {
    final DateTime? born = pet.birthday;
    if (born == null) return true;
    return !addMonths(dateOnly(born), 3).isAfter(dateOnly(today));
  }

  /// BR-14: the record added when [record] is marked done on [today]:
  /// same type, title, product and reminders; given today; next due by the
  /// suggestion for the pet's age today, else the old gap (at least 1
  /// day). Null when [record] has no next due date (nothing to repeat).
  static RecordDraft? nextAfterDone(Pet pet, PetRecord record, DateTime today) {
    final DateTime? due = record.nextDue;
    if (due == null) return null;
    final DateTime given = dateOnly(today);
    final ScheduleSuggestion? suggestion = suggest(
      type: record.type,
      title: record.title,
      species: pet.species,
      birthday: pet.birthday,
      dateGiven: given,
    );
    final DateTime nextDue;
    if (suggestion != null) {
      nextDue = suggestion.nextDue(given);
    } else {
      final int gap = _days(record.dateGiven, due);
      nextDue = DateTime(
        given.year,
        given.month,
        given.day + (gap < 1 ? 1 : gap),
      );
    }
    return RecordDraft(
      type: record.type,
      title: record.title,
      dateGiven: given,
      nextDue: nextDue,
      product: record.product,
      remindD3: record.remindD3,
      remindD1: record.remindD1,
      remindD0: record.remindD0,
    );
  }

  /// Whole days from [a] to [b] (dates only; DST-safe).
  static int _days(DateTime a, DateTime b) => DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}
