import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';
import 'package:furkeeper/utils/birthday.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/date_text.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// Which reminder of a record (BR-17, BR-20).
enum ReminderKind { d3, d1, d0, overdue }

/// The reminder time and quiet hours, in minutes after midnight.
class ReminderTimes {
  const ReminderTimes({
    this.remindAt = 8 * 60,
    this.quietFrom = 22 * 60,
    this.quietTo = 7 * 60,
    this.buddy,
  });

  /// From `users.settings` ("HH:MM"); a bad value falls back to the
  /// default (8:00 AM, quiet 10 PM–7 AM).
  factory ReminderTimes.from(UserSettings? settings) {
    const ReminderTimes d = ReminderTimes();
    if (settings == null) return d;
    return ReminderTimes(
      remindAt: _minutes(settings.remindAt) ?? d.remindAt,
      quietFrom: _minutes(settings.quietFrom) ?? d.quietFrom,
      quietTo: _minutes(settings.quietTo) ?? d.quietTo,
      buddy: settings.buddy,
    );
  }

  final int remindAt;
  final int quietFrom;
  final int quietTo;

  /// `settings.buddy`, for the words of in-app reminders (P1).
  final String? buddy;

  static int? _minutes(String hhmm) {
    final Match? m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(hhmm);
    if (m == null) return null;
    return int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
  }

  bool _inQuiet(int m) {
    if (quietFrom == quietTo) return false;
    if (quietFrom < quietTo) return m >= quietFrom && m < quietTo;
    return m >= quietFrom || m < quietTo; // wraps midnight (22:00–07:00)
  }

  /// BR-18: [day] at [remindAt], moved to the end of quiet hours when it
  /// lands inside them (the same morning, or the next one after 22:00).
  DateTime at(DateTime day) {
    final int m = remindAt;
    if (!_inQuiet(m)) {
      return DateTime(day.year, day.month, day.day, m ~/ 60, m % 60);
    }
    final bool nextMorning = quietFrom > quietTo && m >= quietFrom;
    return DateTime(
      day.year,
      day.month,
      day.day + (nextMorning ? 1 : 0),
      quietTo ~/ 60,
      quietTo % 60,
    );
  }
}

/// One reminder of one record at one time.
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.key,
    required this.at,
    required this.kind,
    required this.petId,
    required this.recordId,
    required this.title,
    required this.body,
  });

  /// The OS notification id (stable for the same record, kind and day).
  final int id;

  /// "recordId|kind|yyyy-mm-dd": also the read-state key in the list.
  final String key;
  final DateTime at;
  final ReminderKind kind;
  final String petId;
  final String recordId;
  final String title;
  final String body;
}

/// D8: the morning reminder on a living pet's birthday. The phone text never
/// names the pet ([birthdayNoticeTitle], [birthdayNoticeBody]).
class PlannedBirthday {
  const PlannedBirthday({
    required this.id,
    required this.at,
    required this.petId,
  });

  /// The OS notification id, from "birthday|petId|year".
  final int id;
  final DateTime at;
  final String petId;
}

/// D8 lock screen text (F11: no pet name, no record).
const String birthdayNoticeTitle = 'A pet milestone today 🎉';
const String birthdayNoticeBody = 'Open FurKeeper to celebrate.';

/// BR-17–20 as a pure plan: what to schedule, and which reminders have
/// already gone out (for the Notifications list). Never doses (BR-42).
abstract final class ReminderPlanner {
  /// How far ahead the 3-day / 1-day / on-the-day reminders are scheduled
  /// (Decisions Log Nov 23): a yearly shot is still reminded even if the app
  /// isn't opened for months.
  static const int upcomingDays = 400;

  /// How far ahead overdue repeats (BR-20) are scheduled. Opening the app
  /// re-plans and tops them up.
  static const int overdueDays = 60;

  /// The most reminders scheduled at once (Android alarm safety). Upcoming
  /// reminders come first; overdue repeats only fill what is left.
  static const int maxScheduled = 120;

  /// BR-20: overdue reminders on these days after the due date, then every
  /// [weeklyEvery] days.
  static const List<int> dailyOverdue = [1, 2, 3];
  static const int weeklyFrom = 10;
  static const int weeklyEvery = 7;

  /// 31-bit FNV-1a of [key] (a positive Android notification id).
  static int idFor(String key) {
    int hash = 0x811c9dc5;
    for (final int unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    final int id = hash & 0x7fffffff;
    // 1 and 2 are the debug test ids; the plan never uses them.
    return id <= 2 ? id + 3 : id;
  }

  static String _day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// The reminder days of an open [record] (date only, in order). Overdue
  /// days go on until [until].
  static Iterable<(ReminderKind, DateTime)> _days(
    PetRecord record,
    DateTime until,
  ) sync* {
    final DateTime? dueAt = record.nextDue;
    if (dueAt == null) return;
    final DateTime due = dateOnly(dueAt);
    DateTime plus(int days) => DateTime(due.year, due.month, due.day + days);
    if (record.remindD3) yield (ReminderKind.d3, plus(-3));
    if (record.remindD1) yield (ReminderKind.d1, plus(-1));
    if (record.remindD0) yield (ReminderKind.d0, due);
    if (!record.remindD3 && !record.remindD1 && !record.remindD0) return;
    for (final int n in dailyOverdue) {
      yield (ReminderKind.overdue, plus(n));
    }
    for (int n = weeklyFrom; !plus(n).isAfter(until); n += weeklyEvery) {
      yield (ReminderKind.overdue, plus(n));
    }
  }

  static PlannedReminder _make(
    Pet pet,
    PetRecord record,
    ReminderKind kind,
    DateTime day,
    ReminderTimes times,
  ) {
    final String key = '${record.id}|${kind.name}|${_day(day)}';
    final (String title, String body) = texts(
      pet,
      record,
      kind,
      buddy: times.buddy,
    );
    return PlannedReminder(
      id: idFor(key),
      key: key,
      at: times.at(day),
      kind: kind,
      petId: pet.id,
      recordId: record.id,
      title: title,
      body: body,
    );
  }

  /// The words of a reminder (prototype v2 pages 17 and 24).
  /// P1: the chosen Buddy's name, or neutral words with "None".
  static String _remindAgain(String? buddy) => BuddyChoice.words(
    buddy,
    (n) => '$n will remind you again 1 day before.',
    none: "You'll get another reminder 1 day before.",
  );

  static (String, String) texts(
    Pet pet,
    PetRecord record,
    ReminderKind kind, {
    String? buddy,
  }) {
    final DateTime due = record.nextDue!;
    final String when = '${weekdayName(due)}, ${monthDay(due)}';
    return switch (kind) {
      ReminderKind.d3 => (
        '${record.title} in 3 days',
        record.remindD1
            ? '${pet.name} · $when. ${_remindAgain(buddy)}'
            : '${pet.name} · $when.',
      ),
      ReminderKind.d1 => ('${record.title} tomorrow', '${pet.name} · $when.'),
      ReminderKind.d0 => (
        '${record.title} is due today',
        '${pet.name} · tap to open it and mark it done.',
      ),
      ReminderKind.overdue => (
        '${record.title} is overdue',
        '${pet.name} was due ${monthDay(due)}. Give it today or mark it done.',
      ),
    };
  }

  /// The open, live records of living pets (BR-10, BR-13).
  static Iterable<(Pet, PetRecord)> _open(
    Iterable<Pet> pets,
    Map<String, List<PetRecord>> byPet,
  ) sync* {
    for (final Pet pet in pets) {
      if (pet.passedAway) continue;
      final List<PetRecord> records = byPet[pet.id] ?? const [];
      final Set<String> latest = latestIds(records);
      for (final PetRecord r in records) {
        if (r.isDone || r.nextDue == null || !latest.contains(r.id)) continue;
        yield (pet, r);
      }
    }
  }

  /// What to schedule now, earliest first, at most [maxScheduled]:
  /// 1. the 3-day / 1-day / on-the-day reminders within [upcomingDays],
  ///    soonest first;
  /// 2. then, only in the slots left, overdue repeats within [overdueDays].
  /// An overdue repeat never pushes out an upcoming reminder.
  static List<PlannedReminder> plan(
    Iterable<Pet> pets,
    Map<String, List<PetRecord>> byPet,
    ReminderTimes times,
    DateTime now,
  ) {
    DateTime daysAhead(int n) => DateTime(now.year, now.month, now.day + n);
    final DateTime upcomingUntil = daysAhead(upcomingDays);
    final DateTime overdueUntil = daysAhead(overdueDays);
    final List<PlannedReminder> upcoming = [];
    final List<PlannedReminder> overdue = [];
    for (final (Pet pet, PetRecord r) in _open(pets, byPet)) {
      for (final (ReminderKind kind, DateTime day) in _days(r, overdueUntil)) {
        final PlannedReminder p = _make(pet, r, kind, day, times);
        if (!p.at.isAfter(now)) continue;
        if (kind == ReminderKind.overdue) {
          if (p.at.isBefore(overdueUntil)) overdue.add(p);
        } else if (p.at.isBefore(upcomingUntil)) {
          upcoming.add(p);
        }
      }
    }
    int byTime(PlannedReminder a, PlannedReminder b) => a.at.compareTo(b.at);
    upcoming.sort(byTime);
    overdue.sort(byTime);
    final List<PlannedReminder> out = [
      ...upcoming.take(maxScheduled),
      ...overdue.take(maxScheduled - upcoming.length.clamp(0, maxScheduled)),
    ]..sort(byTime);
    return out;
  }

  /// D8: each living pet's next birthday at the reminder time (BR-18 quiet
  /// hours), when that time is still ahead. Memorial pets and unknown
  /// birthdays get none. At most one per pet (20 pets, BR-07), on top of
  /// [maxScheduled].
  static List<PlannedBirthday> birthdays(
    Iterable<Pet> pets,
    ReminderTimes times,
    DateTime now,
  ) {
    final List<PlannedBirthday> out = [];
    for (final Pet pet in pets) {
      final DateTime? day = nextBirthday(pet, now);
      if (day == null) continue;
      final DateTime at = times.at(day);
      if (!at.isAfter(now)) continue;
      out.add(
        PlannedBirthday(
          id: idFor('birthday|${pet.id}|${day.year}'),
          at: at,
          petId: pet.id,
        ),
      );
    }
    out.sort((a, b) => a.at.compareTo(b.at));
    return out;
  }

  /// Reminders that have gone out in the last [days] days (newest first),
  /// for the Notifications list. Only times after the record was added,
  /// and only for records still open now.
  static List<PlannedReminder> history(
    Iterable<Pet> pets,
    Map<String, List<PetRecord>> byPet,
    ReminderTimes times,
    DateTime now, {
    int days = 30,
  }) {
    final DateTime since = now.subtract(Duration(days: days));
    final List<PlannedReminder> out = [];
    for (final (Pet pet, PetRecord r) in _open(pets, byPet)) {
      final DateTime added = r.createdAt ?? r.dateGiven;
      for (final (ReminderKind kind, DateTime day) in _days(r, now)) {
        final PlannedReminder p = _make(pet, r, kind, day, times);
        if (!p.at.isAfter(now) && p.at.isAfter(since) && p.at.isAfter(added)) {
          out.add(p);
        }
      }
    }
    out.sort((a, b) => b.at.compareTo(a.at));
    return out;
  }
}
