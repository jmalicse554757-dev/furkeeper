import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';
import 'package:furkeeper/utils/care_schedule.dart';
import 'package:furkeeper/utils/date_text.dart';

/// BR-13 status of a record with a next due date.
enum CareStatus { overdue, dueSoon, upcoming, done }

/// BR-13: "due soon" = due in 0 to 7 days (today counts, and so does
/// the same weekday next week). Same window as "needs care this week".
const int dueSoonDays = 7;

/// Whole days from [today] to [date] (negative = past). Dates only.
int daysUntil(DateTime date, DateTime today) => DateTime.utc(
  date.year,
  date.month,
  date.day,
).difference(DateTime.utc(today.year, today.month, today.day)).inDays;

/// Records of the same care item: same type and title (any case/spaces).
String careKey(PetRecord record) =>
    '${record.type.wire}|${record.title.trim().toLowerCase()}';

/// The newest record of each care item (records newest first, as the
/// repository sends them).
///
/// M12 (BR-43): a guide suggestion is the current one only while no real
/// record of the same item was added after it; a real record entered later
/// replaces it even when its date given is older.
Set<String> latestIds(Iterable<PetRecord> records) {
  final Map<String, PetRecord> real = {};
  final Map<String, PetRecord> suggestion = {};
  for (final PetRecord r in records) {
    (r.suggested ? suggestion : real).putIfAbsent(careKey(r), () => r);
  }
  final Set<String> ids = {};
  for (final String key in {...real.keys, ...suggestion.keys}) {
    final PetRecord? r = real[key];
    final PetRecord? s = suggestion[key];
    if (r == null) {
      ids.add(s!.id);
    } else if (s == null || _addedAfter(r, s)) {
      ids.add(r.id);
    } else {
      ids.add(s.id);
    }
  }
  return ids;
}

/// True when [a] was added after [b] (no createdAt yet = just written).
bool _addedAfter(PetRecord a, PetRecord b) {
  final DateTime? ac = a.createdAt;
  final DateTime? bc = b.createdAt;
  if (ac == null) return true;
  if (bc == null) return false;
  return ac.isAfter(bc);
}

/// BR-13 status of [record]: Done when marked done or when a newer record
/// of the same item exists ([latest] false); none for a one-off (no next
/// due); else by days left.
CareStatus? statusOf(
  PetRecord record, {
  required bool latest,
  required DateTime today,
}) {
  if (record.isDone) return CareStatus.done;
  final DateTime? due = record.nextDue;
  if (due == null) return null;
  if (!latest) return CareStatus.done;
  final int days = daysUntil(due, today);
  if (days < 0) return CareStatus.overdue;
  if (days <= dueSoonDays) return CareStatus.dueSoon;
  return CareStatus.upcoming;
}

/// One thing a pet needs: an open record, or (BR-15) the missing
/// anti-rabies record ([record] null).
class CareItem {
  const CareItem({
    required this.pet,
    required this.record,
    required this.status,
  });

  final Pet pet;
  final PetRecord? record;
  final CareStatus status;

  /// BR-15: "Add anti-rabies record · required by law" (no anti-rabies
  /// record, or an old one with no next due date).
  bool get isRabiesPrompt => record == null;

  /// BR-15 flag: the prompt, or an overdue anti-rabies record. Shown first
  /// on Home Today and with "required by law".
  bool get lawRequired {
    final PetRecord? r = record;
    return r == null ||
        (status == CareStatus.overdue && CareSchedule.isRabies(r));
  }

  DateTime? get due => record?.nextDue;

  /// A record overdue or due within 7 days: the My pets chip and the
  /// "needs care this week" count. The BR-15 prompt isn't counted (it shows
  /// on Home Today and the Care tab; prototype v2 pages 6–7).
  bool get needsCare =>
      !isRabiesPrompt &&
      (status == CareStatus.overdue || status == CareStatus.dueSoon);

  /// The item's name: the record title, or "Anti-rabies".
  String get title => record?.title ?? 'Anti-rabies';
}

/// Home Today order (prototype v2 page 6): BR-15 items (prompt or overdue
/// anti-rabies), then overdue (oldest first), then by due date; ties by pet
/// then title.
int compareCare(CareItem a, CareItem b) {
  int rank(CareItem i) => i.lawRequired
      ? 0
      : i.status == CareStatus.overdue
      ? 1
      : 2;
  final int byRank = rank(a).compareTo(rank(b));
  if (byRank != 0) return byRank;
  final DateTime? da = a.due;
  final DateTime? db = b.due;
  if (da != null && db != null) {
    final int byDue = da.compareTo(db);
    if (byDue != 0) return byDue;
  }
  final int byPet = a.pet.id.compareTo(b.pet.id);
  if (byPet != 0) return byPet;
  return a.title.compareTo(b.title);
}

/// The open care items of [pet], most urgent first. A pet in the memorial
/// has none (no reminders, BR-10).
///
/// M12 (BR-43): guide suggestions are only planned reminders, never care
/// items: they don't count for Home, "Up to date", "needs care" or BR-15.
List<CareItem> careItemsOf(Pet pet, List<PetRecord> records, DateTime today) {
  if (pet.passedAway) return const [];
  final Set<String> latest = latestIds(records);
  final List<CareItem> items = [];
  for (final PetRecord r in records) {
    if (r.suggested) continue;
    final CareStatus? status = statusOf(
      r,
      latest: latest.contains(r.id),
      today: today,
    );
    if (status == null || status == CareStatus.done) continue;
    items.add(CareItem(pet: pet, record: r, status: status));
  }
  // BR-15 (dogs and cats from 3 months old; no birthday = always): no
  // anti-rabies record, or the newest one has no next due date and is over
  // a year old → the prompt. An overdue one is already an item above (its
  // lawRequired flag is set).
  if (CareSchedule.needsRabies(pet.species)) {
    // Only a real record counts: a guide suggestion is not a shot given.
    final PetRecord? rabies = records
        .where((r) => CareSchedule.isRabies(r) && !r.suggested)
        .firstOrNull;
    final bool stale =
        rabies != null &&
        rabies.nextDue == null &&
        !CareSchedule.addMonths(rabies.dateGiven, 12).isAfter(today);
    if ((rabies == null || stale) && CareSchedule.rabiesPromptAge(pet, today)) {
      items.add(CareItem(pet: pet, record: null, status: CareStatus.overdue));
    }
  }
  items.sort(compareCare);
  return items;
}

/// Pet details "Up to date": open records not overdue ÷ all open records,
/// in whole percent; null with none ("—"). The BR-15 prompt isn't a record
/// and isn't counted (M4 plan).
int? upToDatePercent(List<CareItem> items) {
  final List<CareItem> real = [
    for (final CareItem i in items)
      if (!i.isRabiesPrompt) i,
  ];
  if (real.isEmpty) return null;
  final int ok = real.where((i) => i.status != CareStatus.overdue).length;
  return (ok * 100 / real.length).round();
}

/// Home progress: care tasks due this month, and how many are done.
({int done, int total}) monthProgress(
  Map<String, List<PetRecord>> byPet,
  Iterable<Pet> livingPets,
  DateTime today,
) {
  int done = 0;
  int total = 0;
  for (final Pet pet in livingPets) {
    final List<PetRecord> records = byPet[pet.id] ?? const [];
    final Set<String> latest = latestIds(records);
    for (final PetRecord r in records) {
      final DateTime? due = r.nextDue;
      if (due == null || due.year != today.year || due.month != today.month) {
        continue;
      }
      total++;
      final CareStatus? status = statusOf(
        r,
        latest: latest.contains(r.id),
        today: today,
      );
      if (status == CareStatus.done) done++;
    }
  }
  return (done: done, total: total);
}

/// "overdue", "due today", "due tomorrow", "due Fri" (within a week), else
/// "due Dec 5". The BR-15 prompt says "required by law".
String dueText(CareItem item, DateTime today) {
  final DateTime? due = item.due;
  if (due == null) return 'required by law';
  final int days = daysUntil(due, today);
  if (days < 0) return 'overdue';
  if (days == 0) return 'due today';
  if (days == 1) return 'due tomorrow';
  // A weekday is clear up to 6 days ahead; at 7 it would be today's.
  if (days < 7) return 'due ${weekdayName(due)}';
  return 'due ${monthDay(due)}';
}

/// Today as a date only.
DateTime todayDate([DateTime? now]) => dateOnly(now ?? DateTime.now());

/// Pet details row status order: overdue, due soon, upcoming, one-off,
/// done.
int statusRank(CareStatus? status) => switch (status) {
  CareStatus.overdue => 0,
  CareStatus.dueSoon => 1,
  CareStatus.upcoming => 2,
  null => 3,
  CareStatus.done => 4,
};

/// The second line of a Pet details row (prototype v2 page 8):
/// "Overdue since Oct 24", "Due Fri, Oct 30", "Due today", "Next Aug 20,
/// 2027", "Done Nov 3, 2026" or "Given Oct 21, 2026".
String rowSubtitle(PetRecord record, CareStatus? status, DateTime today) {
  final String line = _rowSubtitle(record, status, today);
  if (!record.suggested || record.isDone) return line;
  // M12 (BR-43): a guide suggestion, not a date from the vet booklet.
  return status == CareStatus.done
      ? "Suggested · replaced by your vet's record"
      : '$line · $suggestedText';
}

/// BR-43 words for a guide suggestion.
const String suggestedText = 'Suggested · ask your vet';

String _rowSubtitle(PetRecord record, CareStatus? status, DateTime today) {
  final DateTime? due = record.nextDue;
  final DateTime? doneAt = record.doneAt;
  switch (status) {
    case CareStatus.overdue:
      final String since = 'Overdue since ${monthDay(due!)}';
      return CareSchedule.isRabies(record) ? '$since · required by law' : since;
    case CareStatus.dueSoon:
      final int days = daysUntil(due!, today);
      if (days == 0) return 'Due today';
      if (days == 1) return 'Due tomorrow';
      return 'Due ${weekdayName(due)}, ${monthDay(due)}';
    case CareStatus.upcoming:
      return 'Next ${shortDate(due!)}';
    case CareStatus.done when doneAt != null:
      return 'Done ${shortDate(doneAt)}';
    case CareStatus.done || null:
      return 'Given ${shortDate(record.dateGiven)}';
  }
}

/// Home's second line after the pet name (prototype v2 page 6):
/// "overdue since Oct 24", "due Fri, Oct 30", "due today", "Nov 15" or
/// "required by law".
String homeDueText(CareItem item, DateTime today) {
  final DateTime? due = item.due;
  if (due == null) return 'required by law';
  return switch (item.status) {
    CareStatus.overdue when item.lawRequired =>
      'overdue since ${monthDay(due)} · required by law',
    CareStatus.overdue => 'overdue since ${monthDay(due)}',
    CareStatus.dueSoon => switch (daysUntil(due, today)) {
      0 => 'due today',
      1 => 'due tomorrow',
      _ => 'due ${weekdayName(due)}, ${monthDay(due)}',
    },
    _ => due.year == today.year ? monthDay(due) : shortDate(due),
  };
}

/// My pets status chip (prototype v2 page 7): the most urgent record that
/// needs care this week ("Deworming due Fri", "Heartworm overdue"), else
/// null ("All up to date").
String? chipText(List<CareItem> items, DateTime today) {
  for (final CareItem item in items) {
    if (item.needsCare) return '${item.title} ${dueText(item, today)}';
  }
  return null;
}
