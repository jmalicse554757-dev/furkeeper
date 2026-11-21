import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/care_schedule.dart';

final DateTime given = DateTime(2026, 11, 21);

/// Next due for a record given on [given], or null without a suggestion.
DateTime? next(
  RecordType type, {
  String title = '',
  Species species = Species.dog,
  DateTime? birthday,
}) => CareSchedule.suggest(
  type: type,
  title: title,
  species: species,
  birthday: birthday,
  dateGiven: given,
)?.nextDue(given);

String? text(
  RecordType type, {
  String title = '',
  Species species = Species.dog,
  DateTime? birthday,
}) => CareSchedule.suggest(
  type: type,
  title: title,
  species: species,
  birthday: birthday,
  dateGiven: given,
)?.text;

void main() {
  group('8-week-old puppy (born Sep 26)', () {
    final DateTime born = DateTime(2026, 9, 26);

    test('5-in-1: every 3 weeks', () {
      expect(
        next(RecordType.vaccine, title: '5-in-1', birthday: born),
        DateTime(2026, 12, 12),
      );
      expect(
        text(RecordType.vaccine, title: '5-in-1', birthday: born),
        'Suggested: every 3 weeks · ask your vet',
      );
    });

    test('deworming: every 2 weeks (under 3 months)', () {
      expect(next(RecordType.deworming, birthday: born), DateTime(2026, 12, 5));
    });

    test('anti-rabies: yearly; flea/tick and heartworm: monthly', () {
      expect(
        next(RecordType.vaccine, title: 'Anti-rabies', birthday: born),
        DateTime(2027, 11, 21),
      );
      expect(next(RecordType.fleaTick, birthday: born), DateTime(2026, 12, 21));
      expect(
        next(RecordType.heartworm, birthday: born),
        DateTime(2026, 12, 21),
      );
    });
  });

  group('5-month-old kitten (born Jun 21)', () {
    final DateTime born = DateTime(2026, 6, 21);

    test('FVRCP / 4-in-1: booster at 6 months old', () {
      expect(
        next(
          RecordType.vaccine,
          title: 'FVRCP',
          species: Species.cat,
          birthday: born,
        ),
        DateTime(2026, 12, 21),
      );
      expect(
        text(
          RecordType.vaccine,
          title: '4-in-1',
          species: Species.cat,
          birthday: born,
        ),
        'Suggested: booster at 6 months old · ask your vet',
      );
    });

    test('booster is at least 3 weeks after the date given', () {
      // Born May 30: 6 months old on Nov 30, only 9 days after Nov 21.
      expect(
        next(
          RecordType.vaccine,
          title: '4-in-1',
          species: Species.cat,
          birthday: DateTime(2026, 5, 30),
        ),
        DateTime(2026, 12, 12),
      );
    });

    test('deworming: monthly (3 to 6 months)', () {
      expect(
        next(RecordType.deworming, species: Species.cat, birthday: born),
        DateTime(2026, 12, 21),
      );
    });
  });

  group('adult dog (born 2023)', () {
    final DateTime born = DateTime(2023, 3, 14);

    test('core shot and other vaccines yearly; deworming every 3 months', () {
      expect(
        next(RecordType.vaccine, title: '5-in-1', birthday: born),
        DateTime(2027, 11, 21),
      );
      expect(
        next(RecordType.vaccine, title: 'Kennel cough', birthday: born),
        DateTime(2027, 11, 21),
      );
      expect(next(RecordType.deworming, birthday: born), DateTime(2027, 2, 21));
      expect(
        text(RecordType.deworming, birthday: born),
        'Suggested: every 3 months · ask your vet',
      );
    });

    test('medication, vet visit, weight: none', () {
      for (final RecordType t in [
        RecordType.medication,
        RecordType.vetVisit,
        RecordType.weight,
      ]) {
        expect(next(t, birthday: born), isNull);
      }
    });
  });

  test('no birthday = adult gaps', () {
    expect(next(RecordType.vaccine, title: '5-in-1'), DateTime(2027, 11, 21));
    expect(next(RecordType.deworming), DateTime(2027, 2, 21));
    expect(text(RecordType.vaccine), 'Suggested: every year · ask your vet');
  });

  test('other species: no suggestion', () {
    expect(next(RecordType.vaccine, species: Species.rabbit), isNull);
  });

  test('core shot titles', () {
    for (final String t in [
      '5-in-1',
      '4 in 1',
      'DHPP',
      'FVRCP vaccine',
      '8in1',
    ]) {
      expect(CareSchedule.isCoreShotTitle(t), isTrue, reason: t);
    }
    expect(CareSchedule.isCoreShotTitle('Anti-rabies'), isFalse);
  });

  test('BR-15 prompt age: from 3 months old; no birthday = yes', () {
    const Pet noBirthday = Pet(id: 'p', name: 'A', species: Species.dog);
    expect(CareSchedule.rabiesPromptAge(noBirthday, given), isTrue);
    expect(
      CareSchedule.rabiesPromptAge(
        noBirthday.copyWith(birthday: DateTime(2026, 8, 22)),
        given,
      ),
      isFalse,
    );
    expect(
      CareSchedule.rabiesPromptAge(
        noBirthday.copyWith(birthday: DateTime(2026, 8, 21)),
        given,
      ),
      isTrue,
    );
  });

  test('addMonths keeps the day inside the month', () {
    expect(
      CareSchedule.addMonths(DateTime(2026, 1, 31), 1),
      DateTime(2026, 2, 28),
    );
    expect(
      CareSchedule.addMonths(DateTime(2027, 11, 30), 3),
      DateTime(2028, 2, 29),
    );
  });

  test('isRabies: vaccine with "rabies" in the title, any case', () {
    PetRecord r(RecordType type, String title) => PetRecord(
      id: 'r',
      petId: 'p',
      type: type,
      title: title,
      dateGiven: given,
    );
    expect(CareSchedule.isRabies(r(RecordType.vaccine, 'Anti-Rabies')), isTrue);
    expect(CareSchedule.isRabies(r(RecordType.vaccine, '5-in-1')), isFalse);
    expect(CareSchedule.isRabies(r(RecordType.medication, 'rabies')), isFalse);
  });

  group('nextAfterDone (BR-14)', () {
    const Pet dog = Pet(id: 'p', name: 'Kaido', species: Species.dog);
    const Pet bird = Pet(id: 'p', name: 'Kiwi', species: Species.bird);
    final PetRecord record = PetRecord(
      id: 'r',
      petId: 'p',
      type: RecordType.deworming,
      title: 'Deworming',
      dateGiven: DateTime(2026, 8, 1),
      nextDue: DateTime(2026, 8, 15),
      product: 'Drontal',
      notes: 'Private',
      remindD1: false,
    );

    test('given today, next due by age today; copies the basics', () {
      final RecordDraft n = CareSchedule.nextAfterDone(
        dog,
        record,
        DateTime(2026, 11, 21, 18),
      )!;
      expect(n.dateGiven, DateTime(2026, 11, 21));
      expect(n.nextDue, DateTime(2027, 2, 21));
      expect(n.product, 'Drontal');
      expect(n.notes, isNull);
      expect(n.remindD1, isFalse);
      expect(n.title, 'Deworming');
    });

    test('a young puppy\'s core shot repeats in 3 weeks', () {
      final RecordDraft n = CareSchedule.nextAfterDone(
        dog.copyWith(birthday: DateTime(2026, 9, 26)),
        record.copyWith(type: RecordType.vaccine, title: '5-in-1'),
        given,
      )!;
      expect(n.nextDue, DateTime(2026, 12, 12));
    });

    test('no suggestion: the old gap', () {
      expect(
        CareSchedule.nextAfterDone(bird, record, given)!.nextDue,
        DateTime(2026, 12, 5),
      );
    });

    test('a one-off record has nothing to repeat', () {
      expect(
        CareSchedule.nextAfterDone(dog, record.copyWith(nextDue: null), given),
        isNull,
      );
    });
  });
}
