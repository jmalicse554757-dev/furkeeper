import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/date_text.dart';

/// D8: pet birthday milestones. Only pets with a birth date saved and not in
/// the memorial count. Dates are the phone's local dates; a Feb 29 birthday
/// falls on Feb 28 in years without one.

/// The day [birthday] falls on in [year] (Feb 29 → Feb 28 in a non-leap
/// year), at local midnight.
DateTime birthdayIn(DateTime birthday, int year) {
  final bool leapDay = birthday.month == 2 && birthday.day == 29;
  final bool leapYear = DateTime(year, 2, 29).month == 2;
  return DateTime(
    year,
    birthday.month,
    leapDay && !leapYear ? 28 : birthday.day,
  );
}

/// The pet's next birthday on or after [now]'s date, or null when there is
/// none to celebrate (no birthday saved, in the memorial, or born after
/// [now]). Turning 0 never counts: the first one is the 1st birthday.
DateTime? nextBirthday(Pet pet, DateTime now) {
  final DateTime? born = pet.birthday;
  if (born == null || pet.passedAway) return null;
  final DateTime today = dateOnly(now);
  if (dateOnly(born).isAfter(today)) return null;
  final DateTime thisYear = birthdayIn(born, today.year);
  final DateTime next = thisYear.isBefore(today)
      ? birthdayIn(born, today.year + 1)
      : thisYear;
  return next.year > born.year ? next : birthdayIn(born, born.year + 1);
}

/// Whole days from [now]'s date to the next birthday (0 = today).
int? daysToBirthday(Pet pet, DateTime now) {
  final DateTime? next = nextBirthday(pet, now);
  if (next == null) return null;
  final DateTime today = dateOnly(now);
  // UTC dates: no daylight-saving gaps in the count.
  return DateTime.utc(
    next.year,
    next.month,
    next.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
}

/// True when [now]'s date is the pet's birthday.
bool isBirthdayToday(Pet pet, DateTime now) => daysToBirthday(pet, now) == 0;

/// The age the pet turns on its birthday in [year].
int turnsAge(Pet pet, int year) => year - pet.birthday!.year;

/// Pet details, under the age: "Birthday today 🎉" or "Birthday in N days";
/// null (hidden) for memorial pets and unknown birthdays.
String? birthdayLine(Pet pet, DateTime now) {
  final int? days = daysToBirthday(pet, now);
  if (days == null) return null;
  if (days == 0) return 'Birthday today 🎉';
  return days == 1 ? 'Birthday in 1 day' : 'Birthday in $days days';
}

/// Living pets whose birthday is [now]'s date.
List<Pet> birthdayPets(Iterable<Pet> pets, DateTime now) => [
  for (final Pet pet in pets)
    if (isBirthdayToday(pet, now)) pet,
];

/// How close a weight record must be to a birthday to count (either side).
const int weightNearDays = 30;

/// The celebration card's rows for a pet on its birthday [today].
class BirthdayStats {
  const BirthdayStats({
    required this.age,
    required this.vaccines,
    this.weightChangeKg,
    this.nextVaccine,
  });

  /// Works the rows out from the pet's records.
  factory BirthdayStats.of(Pet pet, List<PetRecord> records, DateTime now) {
    final DateTime today = dateOnly(now);
    final DateTime lastBirthday = birthdayIn(pet.birthday!, today.year - 1);
    final List<PetRecord> weights = [
      for (final PetRecord r in records)
        if (r.type == RecordType.weight && r.weightKg != null) r,
    ];
    final PetRecord? before = _nearest(weights, lastBirthday);
    final PetRecord? after = _nearest(weights, today);
    return BirthdayStats(
      age: turnsAge(pet, today.year),
      vaccines: records
          .where(
            (r) =>
                r.type == RecordType.vaccine &&
                !r.suggested &&
                !dateOnly(r.dateGiven).isAfter(today),
          )
          .length,
      weightChangeKg: before == null || after == null || before.id == after.id
          ? null
          : after.weightKg! - before.weightKg!,
      nextVaccine: _nextVaccine(records),
    );
  }

  final int age;

  /// Vaccine records given so far (Buddy suggestions not counted).
  final int vaccines;

  /// Null hides the row: no weight record near both birthdays.
  final double? weightChangeKg;

  /// The open vaccine due first (overdue ones included).
  final PetRecord? nextVaccine;

  /// "+1.2 kg", "-0.5 kg" or "No change" (neutral: no breed ranges).
  String? get weightText {
    final double? change = weightChangeKg;
    if (change == null) return null;
    final String kg = change.abs().toStringAsFixed(1);
    if (kg == '0.0') return 'No change';
    return '${change > 0 ? '+' : '-'}$kg kg';
  }

  /// "Anti-rabies, Mar 4, 2027" or null (the card says "No vaccine due
  /// yet").
  String? get nextVaccineText {
    final PetRecord? r = nextVaccine;
    if (r == null) return null;
    return '${r.title}, ${shortDate(r.nextDue!)}';
  }

  static PetRecord? _nearest(List<PetRecord> weights, DateTime day) {
    PetRecord? best;
    int bestGap = weightNearDays + 1;
    for (final PetRecord r in weights) {
      final int gap = _gapDays(dateOnly(r.dateGiven), day);
      if (gap < bestGap) {
        best = r;
        bestGap = gap;
      }
    }
    return best;
  }

  static int _gapDays(DateTime a, DateTime b) => DateTime.utc(
    a.year,
    a.month,
    a.day,
  ).difference(DateTime.utc(b.year, b.month, b.day)).inDays.abs();

  static PetRecord? _nextVaccine(List<PetRecord> records) {
    final Set<String> latest = latestIds(records);
    PetRecord? first;
    for (final PetRecord r in records) {
      if (r.type != RecordType.vaccine ||
          r.doneAt != null ||
          r.nextDue == null ||
          !latest.contains(r.id)) {
        continue;
      }
      if (first == null || r.nextDue!.isBefore(first.nextDue!)) first = r;
    }
    return first;
  }
}
