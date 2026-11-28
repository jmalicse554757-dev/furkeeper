import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/care_guide.dart';

/// Fixed "today" for every test (never `DateTime.now()`).
final DateTime _today = DateTime(2026, 11, 27);

Pet _pet(
  Species s, {
  String? name,
  DateTime? birthday,
  bool passedAway = false,
}) => Pet(
  id: 'p1',
  name: name ?? (s == Species.cat ? 'Mingming' : 'Bantay'),
  species: s,
  birthday: birthday,
  passedAway: passedAway,
);

/// The first row's title, the one thing that changes at every stage.
String _firstTitle(Species s, int stage) => switch (stage) {
  0 => "Food: mother's milk",
  1 => 'Food: weaning, 4 meals a day',
  2 => 'Food: ${CareGuide.young(s)} food, 3 to 4 meals a day',
  3 => 'Food: ${CareGuide.young(s)} food, 2 to 3 meals a day',
  _ => 'Food: adult food, 2 meals a day',
};

/// BR-42: a dose or amount must never reach the screen.
final RegExp _dose = RegExp(
  r'\b\d+(\.\d+)?\s*(mg|mcg|ml|cc|g|tablets?|tabs?|drops?|units?)\b|per\s*kg',
  caseSensitive: false,
);

void main() {
  // Already covered in care_guide_test.dart, so not repeated here:
  // - the stage for 3/6/12 weeks, 5 months, 800 days, and no birthday → adult:
  //   "weeks → stage: 3 wks, 6 wks, 12 wks, 5 months, adult, no birthday";
  // - a 12-week kitten's rows and this-month line:
  //   "a 12-week kitten: kitten food 3–4 meals, FVRCP every 2–4 weeks";
  // - an adult dog's rows: "an adult dog: yearly anti-rabies, heartworm and
  //   flea/tick";
  // - no dose in the rows of both species at 1/6/12/21 weeks and 800 days,
  //   plus `covers` and the exact footer words:
  //   "BR-42: no stage text ever has a dose or amount" and
  //   "BR-44: only dogs and cats; the footer words".
  // These tests are the boundaries in between, and the wording edges.

  group('age-stage boundaries (day before, day of, day after)', () {
    // (day before the boundary, day of the boundary, stage before, stage at).
    const List<(int, int, int, int)> edges = [
      (27, 28, 0, 1), // 4 weeks
      (55, 56, 1, 2), // 8 weeks
      (111, 112, 2, 3), // 16 weeks
      (363, 364, 3, 4), // 52 weeks
    ];

    test('dogs and cats change stage exactly on the week boundaries', () {
      for (final Species s in [Species.dog, Species.cat]) {
        for (final (int before, int on, int stageBefore, int stageOn)
            in edges) {
          Pet at(int days) => _pet(
            s,
            birthday: _today.subtract(Duration(days: days)),
          );

          for (final (int days, int stage) in [
            (before, stageBefore),
            (on, stageOn),
            (on + 1, stageOn),
          ]) {
            expect(
              CareGuide.stageOf(at(days), _today),
              stage,
              reason: '${s.wire}: $days days old',
            );
            expect(
              CareGuide.rows(at(days), _today).first.title,
              _firstTitle(s, stage),
              reason: '${s.wire}: $days days old',
            );
            expect(
              CareGuide.stageWord(at(days), _today),
              stage >= 4 ? 'adult' : CareGuide.young(s),
              reason: '${s.wire}: $days days old',
            );
          }
        }
      }
    });

    test('born today is the youngest stage, both species', () {
      for (final Species s in [Species.dog, Species.cat]) {
        final Pet newborn = _pet(s, birthday: _today);
        expect(CareGuide.weeksOld(newborn, _today), 0);
        expect(CareGuide.stageOf(newborn, _today), 0);
        expect(CareGuide.stageWord(newborn, _today), CareGuide.young(s));
        expect(
          CareGuide.rows(newborn, _today).first.title,
          "Food: mother's milk",
        );
        // A newborn is "0 weeks old", not "Under 1 wk".
        expect(
          CareGuide.thisMonth(newborn, _today).headline,
          '${newborn.name} is 0 weeks old',
        );
      }
    });

    test('no birthday → adult guide, same for both species', () {
      for (final Species s in [Species.dog, Species.cat]) {
        final Pet unknown = _pet(s);
        expect(CareGuide.weeksOld(unknown, _today), isNull);
        expect(CareGuide.stageOf(unknown, _today), 4);
        expect(CareGuide.stageWord(unknown, _today), 'adult');
        final List<GuideRow> rows = CareGuide.rows(unknown, _today);
        expect(rows.first.title, 'Food: adult food, 2 meals a day');
        expect(rows[1].title, 'Vaccine: anti-rabies every year');
        expect(
          CareGuide.thisMonth(unknown, _today).headline,
          '${unknown.name}: add a birthday for the right stage',
        );
      }
    });

    test('a future birthday → newborn rows, but the headline asks for one', () {
      final Pet early = _pet(Species.dog, birthday: DateTime(2026, 12, 25));
      // weeksOld clamps a negative age to 0, so the rows are stage 0…
      expect(CareGuide.weeksOld(early, _today), 0);
      expect(CareGuide.stageOf(early, _today), 0);
      expect(
        CareGuide.rows(early, _today).first.title,
        "Food: mother's milk",
      );
      // …while ageText hides a future age, so the month card asks for a date.
      expect(
        CareGuide.thisMonth(early, _today).headline,
        'Bantay: add a birthday for the right stage',
      );
    });

    test('a rabbit gets dog-worded rows; covers() still says no guide', () {
      final Pet rabbit = _pet(
        Species.rabbit,
        name: 'Bunny',
        birthday: _today.subtract(const Duration(days: 56)),
      );
      expect(CareGuide.covers(Species.rabbit), isFalse);
      expect(CareGuide.stageOf(rabbit, _today), 2);
      expect(CareGuide.stageWord(rabbit, _today), 'puppy');
      expect(CareGuide.coreTitle(Species.rabbit), '5-in-1');
      expect(
        CareGuide.rows(rabbit, _today).first.title,
        'Food: puppy food, 3 to 4 meals a day',
      );
    });

    test('no pets: the young dog/cat sample (10 weeks) is stage 2', () {
      // Same shape as guide_viewmodel's no-pets sample: born 70 days ago.
      for (final (Species s, String name) in [
        (Species.dog, 'Your puppy'),
        (Species.cat, 'Your kitten'),
      ]) {
        final Pet sample = _pet(
          s,
          name: name,
          birthday: _today.subtract(const Duration(days: 70)),
        );
        expect(CareGuide.weeksOld(sample, _today), 10);
        expect(CareGuide.stageOf(sample, _today), 2);
        expect(CareGuide.stageWord(sample, _today), CareGuide.young(s));
        final List<GuideRow> rows = CareGuide.rows(sample, _today);
        expect(rows, hasLength(4));
        expect(rows.first.title, _firstTitle(s, 2));
        expect(
          CareGuide.thisMonth(sample, _today).headline,
          '$name is 10 weeks old',
        );
      }
    });
  });

  group('BR-42 footer and no doses', () {
    test('every stage page carries the footer and never a dose', () {
      for (final Species s in [Species.dog, Species.cat]) {
        for (final int days in [0, 27, 28, 56, 112, 364, 800]) {
          final Pet p = _pet(
            s,
            birthday: _today.subtract(Duration(days: days)),
          );
          final List<GuideRow> rows = CareGuide.rows(p, _today);
          expect(rows, hasLength(4));
          expect(
            rows.map((r) => r.icon),
            ['food', 'vaccine', 'deworming', 'care'],
          );
          final ({String headline, String text}) month = CareGuide.thisMonth(
            p,
            _today,
          );
          // What the page shows: the rows, the month card, then the footer.
          final String page = [
            for (final GuideRow r in rows) '${r.title} ${r.text}',
            '${month.headline} ${month.text}',
            guideFooter,
          ].join('\n');
          expect(page, contains('General guide only.'));
          expect(page, contains(guideFooter));
          for (final GuideRow r in rows) {
            expect(
              _dose.hasMatch('${r.title} ${r.text}'),
              isFalse,
              reason: '${s.wire}, $days days: ${r.title}',
            );
          }
          expect(
            _dose.hasMatch('${month.headline} ${month.text}'),
            isFalse,
            reason: '${s.wire}, $days days: this month',
          );
        }
      }
    });
  });

  group('This month for: month edges', () {
    test('a 31st birthday waits for the 31st: Jan 31 born, Feb 28 today', () {
      final Pet p = _pet(Species.dog, birthday: DateTime(2026, 1, 31));
      final DateTime feb28 = DateTime(2026, 2, 28);
      expect(CareGuide.weeksOld(p, feb28), 4);
      expect(
        CareGuide.thisMonth(p, feb28).headline,
        'Bantay is 4 weeks old',
      );
      expect(
        CareGuide.thisMonth(p, feb28).text,
        'Weaning, 4 meals a day. Vaccines: first puppy shot (5-in-1).',
      );
    });

    test('the last day of a month: a year older on the same day next year', () {
      final Pet p = _pet(Species.cat, birthday: DateTime(2025, 5, 31));
      final DateTime may31 = DateTime(2026, 5, 31);
      expect(CareGuide.stageOf(p, may31), 4);
      expect(
        CareGuide.thisMonth(p, may31).headline,
        'Mingming is 1 year old',
      );
      // One day earlier it is still 11 months, though the stage is adult.
      expect(
        CareGuide.thisMonth(p, DateTime(2026, 5, 30)).headline,
        'Mingming is 11 months old',
      );
    });

    test('a Feb 28 birthday turns over on Feb 28', () {
      final Pet p = _pet(Species.dog, birthday: DateTime(2024, 2, 28));
      expect(
        CareGuide.thisMonth(p, DateTime(2025, 2, 27)).headline,
        'Bantay is 11 months old',
      );
      expect(
        CareGuide.thisMonth(p, DateTime(2025, 2, 28)).headline,
        'Bantay is 1 year old',
      );
    });

    test('a Feb 29 birthday turns over on Mar 1 in a non-leap year', () {
      final Pet p = _pet(Species.cat, birthday: DateTime(2024, 2, 29));
      expect(
        CareGuide.thisMonth(p, DateTime(2026, 2, 28)).headline,
        'Mingming is 1 year 11 months old',
      );
      expect(
        CareGuide.thisMonth(p, DateTime(2026, 3, 1)).headline,
        'Mingming is 2 years old',
      );
    });

    test('Dec 31 → Jan 1 crosses the year, and a newborn says 0 weeks', () {
      final Pet oneYear = _pet(Species.dog, birthday: DateTime(2024, 12, 31));
      expect(
        CareGuide.thisMonth(oneYear, DateTime(2026, 1, 1)).headline,
        'Bantay is 1 year old',
      );
      final Pet newborn = _pet(Species.dog, birthday: DateTime(2025, 12, 31));
      final DateTime jan1 = DateTime(2026, 1, 1);
      expect(CareGuide.stageOf(newborn, jan1), 0);
      expect(
        CareGuide.thisMonth(newborn, jan1).headline,
        'Bantay is 0 weeks old',
      );
    });
  });
}
