import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';

/// A suggested gap until the next dose. Only a hint: the owner's vet
/// decides. Never a dose or amount (BR-42).
class ScheduleSuggestion {
  const ScheduleSuggestion(this.months);

  final int months;

  String get every => switch (months) {
    1 => 'month',
    12 => 'year',
    _ => '$months months',
  };

  /// The line under "Next due" on Add record.
  String get text => 'Suggested: every $every · ask your vet';
}

/// Suggested schedules for dogs and cats (M4 plan; Master Plan care rules).
/// Other species get none.
abstract final class CareSchedule {
  /// True for an anti-rabies vaccine record (BR-15).
  static bool isRabies(PetRecord record) =>
      record.type == RecordType.vaccine && isRabiesTitle(record.title);

  static bool isRabiesTitle(String title) =>
      title.toLowerCase().contains('rabies');

  /// BR-15 applies to dogs and cats.
  static bool needsRabies(Species species) =>
      species == Species.dog || species == Species.cat;

  /// The suggestion for a record of [type] given on [dateGiven], or null.
  /// Deworming is monthly until 6 months old, then every 3 months.
  static ScheduleSuggestion? suggest({
    required RecordType type,
    required Species species,
    DateTime? birthday,
    required DateTime dateGiven,
  }) {
    if (species != Species.dog && species != Species.cat) return null;
    return switch (type) {
      RecordType.vaccine => const ScheduleSuggestion(12),
      RecordType.deworming =>
        birthday != null && dateGiven.isBefore(addMonths(dateOnly(birthday), 6))
            ? const ScheduleSuggestion(1)
            : const ScheduleSuggestion(3),
      RecordType.fleaTick => const ScheduleSuggestion(1),
      RecordType.heartworm => const ScheduleSuggestion(1),
      RecordType.medication || RecordType.vetVisit || RecordType.weight => null,
    };
  }

  /// [date] + [months], kept inside the month (Jan 31 + 1 = Feb 28/29).
  static DateTime addMonths(DateTime date, int months) {
    final int total = date.year * 12 + (date.month - 1) + months;
    final int year = total ~/ 12;
    final int month = total % 12 + 1;
    final int lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, date.day > lastDay ? lastDay : date.day);
  }

  /// BR-14: the record added when [record] is marked done on [today]:
  /// same type, title, product and reminders; given today; next due after
  /// the suggested gap, else the old gap (at least 1 day). Null when
  /// [record] has no next due date (nothing to repeat).
  static RecordDraft? nextAfterDone(Pet pet, PetRecord record, DateTime today) {
    final DateTime? due = record.nextDue;
    if (due == null) return null;
    final DateTime given = dateOnly(today);
    final ScheduleSuggestion? suggestion = suggest(
      type: record.type,
      species: pet.species,
      birthday: pet.birthday,
      dateGiven: given,
    );
    final DateTime nextDue;
    if (suggestion != null) {
      nextDue = addMonths(given, suggestion.months);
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
