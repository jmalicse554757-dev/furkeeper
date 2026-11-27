import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_firestore_mapping.dart';
import 'package:furkeeper/utils/age_text.dart';
import 'package:furkeeper/utils/care_status.dart';

/// The last line of every guide page (Master Plan 8.1 safeguard 4).
const String guideFooter =
    'General guide only. Your vet decides the exact schedule for your pet.';

/// BR-44: other species.
const String guideComingSoon =
    'Guide coming soon. For now, ask an exotic-pet vet.';

/// One row of "What to do at this age".
typedef GuideRow = ({String icon, String title, String text});

/// The general schedule of Master Plan 8.1, bundled in the app (not a
/// reviewed article): what a dog or cat needs at its age. Never doses
/// (BR-42); the vet's actual dates always win (BR-43).
abstract final class CareGuide {
  /// Age stages in weeks: [from, to).
  static const List<(int, int)> stages = [
    (0, 4),
    (4, 8),
    (8, 16),
    (16, 52),
    (52, 100000),
  ];

  /// Only dogs and cats have a guide in Phase 1 (BR-44).
  static bool covers(Species s) => s == Species.dog || s == Species.cat;

  /// Whole weeks old, or null without a birthday (treated as an adult).
  static int? weeksOld(Pet pet, DateTime today) {
    final DateTime? b = pet.birthday;
    if (b == null) return null;
    final int days = dateOnly(today).difference(dateOnly(b)).inDays;
    return days < 0 ? 0 : days ~/ 7;
  }

  /// The stage index for [pet] (no birthday = adult).
  static int stageOf(Pet pet, DateTime today) {
    final int? w = weeksOld(pet, today);
    if (w == null) return stages.length - 1;
    for (int i = 0; i < stages.length; i++) {
      if (w < stages[i].$2) return i;
    }
    return stages.length - 1;
  }

  static String young(Species s) => s == Species.cat ? 'kitten' : 'puppy';

  /// "kitten", "puppy", "adult" (pet chips, page 31).
  static String stageWord(Pet pet, DateTime today) =>
      stageOf(pet, today) >= 4 ? 'adult' : young(pet.species);

  /// The core shot's record title (same words as Add record's chips).
  static String coreTitle(Species s) => s == Species.cat ? '4-in-1' : '5-in-1';

  static String _coreName(Species s) =>
      s == Species.cat ? 'kitten shot (FVRCP)' : 'puppy shot (5-in-1)';

  /// "What to do at this age" for [pet] (page 31).
  static List<GuideRow> rows(Pet pet, DateTime today) {
    final Species s = pet.species;
    final String kind = young(s);
    final String core = _coreName(s);
    return switch (stageOf(pet, today)) {
      0 => [
        (
          icon: 'food',
          title: "Food: mother's milk",
          text:
              'Or $kind milk replacer if there is no mother. Never cow’s milk.',
        ),
        (
          icon: 'vaccine',
          title: 'Vaccines: none yet',
          text: 'The first $core comes at 6 to 8 weeks.',
        ),
        (
          icon: 'deworming',
          title: 'Deworming: ask your vet',
          text: 'Your vet may start from 2 weeks old.',
        ),
        (
          icon: 'care',
          title: 'Care: keep warm',
          text: 'First vet check soon, especially if orphaned.',
        ),
      ],
      1 => [
        (
          icon: 'food',
          title: 'Food: weaning, 4 meals a day',
          text: 'Soft, soaked $kind food. Fresh water always.',
        ),
        (
          icon: 'vaccine',
          title: 'Vaccine: first $core',
          text: 'Usually at 6 to 8 weeks.',
        ),
        (
          icon: 'deworming',
          title: 'Deworming: every 2 weeks',
          text: 'Your vet gives the right dose.',
        ),
        (
          icon: 'care',
          title: 'Care: gentle handling',
          text: 'No outdoor walks yet.',
        ),
      ],
      2 => [
        (
          icon: 'food',
          title: 'Food: $kind food, 3 to 4 meals a day',
          text: 'Made for ${kind}s. Fresh water always. No cow’s milk.',
        ),
        (
          icon: 'vaccine',
          title: 'Vaccine: $core',
          text:
              'Every 2 to 4 weeks until 16 weeks or older. Anti-rabies around '
              '3 months.',
        ),
        (
          icon: 'deworming',
          title: 'Deworming: every 2 weeks until 3 months',
          text: 'Then monthly until 6 months. Your vet gives the right dose.',
        ),
        (
          icon: 'care',
          title: s == Species.cat
              ? 'Behavior: litter and play'
              : 'Behavior: potty training',
          text:
              'Short play sessions, lots of sleep. Stay away from unknown '
              'animals.',
        ),
      ],
      3 => [
        (
          icon: 'food',
          title: 'Food: $kind food, 2 to 3 meals a day',
          text: 'Fresh water always.',
        ),
        (
          icon: 'vaccine',
          title: 'Vaccine: booster at about 6 months',
          text: 'Then your vet sets the adult schedule.',
        ),
        (
          icon: 'deworming',
          title: 'Deworming: monthly until 6 months',
          text: 'Then every 3 months. Your vet gives the right dose.',
        ),
        (
          icon: 'care',
          title: 'Care: spay or neuter, teething',
          text: 'Ask your vet when is the right time.',
        ),
      ],
      _ => [
        (
          icon: 'food',
          title: 'Food: adult food, 2 meals a day',
          text: 'Portions by weight. Fresh water always.',
        ),
        (
          icon: 'vaccine',
          title: 'Vaccine: anti-rabies every year',
          text: 'Other boosters as your vet advises.',
        ),
        (
          icon: 'deworming',
          title: 'Deworming: every 3 months',
          text: s == Species.dog
              ? 'Plus monthly heartworm and flea and tick prevention.'
              : 'Your vet gives the right dose.',
        ),
        (
          icon: 'care',
          title: 'Care: monthly weight check',
          text: 'And a yearly vet check.',
        ),
      ],
    };
  }

  /// "This month for {pet}" card: headline and one line (page 31).
  static ({String headline, String text}) thisMonth(Pet pet, DateTime today) {
    final String? age = ageText(pet.birthday, today);
    final String headline = age == null
        ? '${pet.name}: add a birthday for the right stage'
        : '${pet.name} is ${_ageWords(pet, today, age)} old';
    final List<GuideRow> r = rows(pet, today);
    String after(String title) => title.substring(title.indexOf(':') + 2);
    final String food = after(r[0].title);
    final String vaccine = after(r[1].title);
    return (
      headline: headline,
      text:
          '${food[0].toUpperCase()}${food.substring(1)}. Vaccines: $vaccine. '
          'Tap Vaccines to plan it.',
    );
  }

  static String _ageWords(Pet pet, DateTime today, String age) {
    final int? w = weeksOld(pet, today);
    if (w != null && w < 16) return w == 1 ? '1 week' : '$w weeks';
    const Map<String, String> words = {
      'yr': 'year',
      'yrs': 'years',
      'mo': 'month',
      'mos': 'months',
      'wk': 'week',
      'wks': 'weeks',
    };
    return age.replaceAllMapped(
      RegExp(r'\b(yrs?|mos?|wks?)\b'),
      (m) => words[m[1]]!,
    );
  }

  /// BR-43 "Add to {pet}'s reminders": suggested records for [topic]
  /// ("vaccines" or "deworming") that [pet] doesn't already have open.
  /// dateGiven = today (the day it was added); nextDue = when the stage
  /// starts, but at least a week from today (time to ask the vet).
  static List<RecordDraft> suggestions(
    Pet pet,
    String topic,
    List<PetRecord> records,
    DateTime today,
  ) {
    if (!covers(pet.species) || pet.passedAway) return const [];
    final DateTime day = dateOnly(today);
    final Set<String> latest = latestIds(records);
    final Set<String> open = {
      for (final PetRecord r in records)
        if (latest.contains(r.id) && !r.isDone && r.nextDue != null) careKey(r),
    };
    DateTime dueFrom(int weeksAfterBirth) {
      final DateTime soon = DateTime(day.year, day.month, day.day + 7);
      final DateTime? b = pet.birthday;
      if (b == null) return soon;
      final DateTime start = DateTime(
        b.year,
        b.month,
        b.day + 7 * weeksAfterBirth,
      );
      return start.isAfter(soon) ? start : soon;
    }

    RecordDraft draft(RecordType type, String title, DateTime due) =>
        RecordDraft(
          type: type,
          title: title,
          dateGiven: day,
          nextDue: due,
          suggested: true,
        );

    final List<RecordDraft> out = switch (topic) {
      'vaccines' => [
        draft(RecordType.vaccine, coreTitle(pet.species), dueFrom(6)),
        draft(RecordType.vaccine, 'Anti-rabies', dueFrom(12)),
      ],
      'deworming' => [draft(RecordType.deworming, 'Deworming', dueFrom(2))],
      _ => const [],
    };
    return [
      for (final RecordDraft d in out)
        if (!open.contains(
          careKey(
            PetRecord(
              id: '',
              petId: pet.id,
              type: d.type,
              title: d.title,
              dateGiven: d.dateGiven,
            ),
          ),
        ))
          d,
    ];
  }
}
