import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/care_guide.dart';

final DateTime _today = DateTime(2026, 11, 27);

Pet _pet(Species s, {DateTime? birthday, bool passedAway = false}) => Pet(
  id: 'p1',
  name: s == Species.cat ? 'Mingming' : 'Bantay',
  species: s,
  birthday: birthday,
  passedAway: passedAway,
);

void main() {
  group('Master Plan 8.1 stages', () {
    test(
      'weeks → stage: 3 wks, 6 wks, 12 wks, 5 months, adult, no birthday',
      () {
        int stage(int days) => CareGuide.stageOf(
          _pet(Species.cat, birthday: _today.subtract(Duration(days: days))),
          _today,
        );
        expect(stage(21), 0);
        expect(stage(42), 1);
        expect(stage(84), 2);
        expect(stage(150), 3);
        expect(stage(800), 4);
        expect(CareGuide.stageOf(_pet(Species.dog), _today), 4);
      },
    );

    test('a 12-week kitten: kitten food 3–4 meals, FVRCP every 2–4 weeks', () {
      final Pet kitten = _pet(
        Species.cat,
        birthday: _today.subtract(const Duration(days: 84)),
      );
      expect(CareGuide.stageWord(kitten, _today), 'kitten');
      final List<GuideRow> rows = CareGuide.rows(kitten, _today);
      expect(rows.map((r) => r.icon), ['food', 'vaccine', 'deworming', 'care']);
      expect(rows[0].title, contains('kitten food, 3 to 4 meals'));
      expect(rows[1].title, contains('FVRCP'));
      expect(rows[1].text, contains('16 weeks or older'));
      final month = CareGuide.thisMonth(kitten, _today);
      expect(month.headline, 'Mingming is 12 weeks old');
      expect(month.text, startsWith('Kitten food, 3 to 4 meals a day.'));
    });

    test('an adult dog: yearly anti-rabies, heartworm and flea/tick', () {
      final Pet dog = _pet(Species.dog, birthday: DateTime(2023, 3, 14));
      expect(CareGuide.stageWord(dog, _today), 'adult');
      final List<GuideRow> rows = CareGuide.rows(dog, _today);
      expect(rows[1].title, contains('anti-rabies every year'));
      expect(rows[2].text, contains('heartworm'));
      expect(
        CareGuide.thisMonth(dog, _today).headline,
        'Bantay is 3 years 8 months old',
      );
    });

    test('BR-42: no stage text ever has a dose or amount', () {
      final RegExp dose = RegExp(
        r'\b\d+(\.\d+)?\s*(mg|mcg|ml|cc|g|tablets?|tabs?|drops?|units?)\b|per\s*kg',
        caseSensitive: false,
      );
      for (final Species s in [Species.dog, Species.cat]) {
        for (final int days in [7, 42, 84, 150, 800]) {
          final Pet p = _pet(
            s,
            birthday: _today.subtract(Duration(days: days)),
          );
          for (final GuideRow r in CareGuide.rows(p, _today)) {
            expect(
              dose.hasMatch('${r.title} ${r.text}'),
              isFalse,
              reason: r.title,
            );
          }
        }
      }
    });

    test('BR-44: only dogs and cats; the footer words', () {
      expect(CareGuide.covers(Species.dog), isTrue);
      expect(CareGuide.covers(Species.rabbit), isFalse);
      expect(
        guideFooter,
        'General guide only. Your vet decides the exact schedule for your pet.',
      );
    });
  });

  group('BR-43: Add to reminders → suggested records', () {
    test('a 10-week puppy: core shot in a week, anti-rabies at 12 weeks', () {
      final Pet puppy = _pet(
        Species.dog,
        birthday: _today.subtract(const Duration(days: 70)),
      );
      final List<RecordDraft> s = CareGuide.suggestions(
        puppy,
        'vaccines',
        const [],
        _today,
      );
      expect(s.map((d) => d.title), ['5-in-1', 'Anti-rabies']);
      expect(s.every((d) => d.suggested && d.dateGiven == _today), isTrue);
      expect(
        s[0].nextDue,
        DateTime(2026, 12, 4),
      ); // already past 6 weeks → in a week
      expect(s[1].nextDue, DateTime(2026, 12, 11)); // 12 weeks old
    });

    test('an item already open (real or suggested) is not added again', () {
      final Pet cat = _pet(Species.cat, birthday: DateTime(2024, 1, 1));
      final PetRecord rabies = PetRecord(
        id: 'r',
        petId: 'p1',
        type: RecordType.vaccine,
        title: 'Anti-rabies',
        dateGiven: DateTime(2026, 6, 1),
        nextDue: DateTime(2027, 6, 1),
      );
      expect(
        CareGuide.suggestions(cat, 'vaccines', [
          rabies,
        ], _today).map((d) => d.title),
        ['4-in-1'],
      );
    });

    test(
      'deworming; no birthday = in a week; memorial or rabbit = nothing',
      () {
        final List<RecordDraft> s = CareGuide.suggestions(
          _pet(Species.dog),
          'deworming',
          const [],
          _today,
        );
        expect(s.single.title, 'Deworming');
        expect(s.single.nextDue, DateTime(2026, 12, 4));
        expect(
          CareGuide.suggestions(
            _pet(Species.dog, passedAway: true),
            'vaccines',
            const [],
            _today,
          ),
          isEmpty,
        );
        expect(
          CareGuide.suggestions(
            _pet(Species.rabbit),
            'vaccines',
            const [],
            _today,
          ),
          isEmpty,
        );
        expect(
          CareGuide.suggestions(
            _pet(Species.dog),
            'never-feed',
            const [],
            _today,
          ),
          isEmpty,
        );
      },
    );
  });
}
