import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/utils/care_schedule.dart';

void main() {
  final DateTime given = DateTime(2026, 11, 21);

  ScheduleSuggestion? suggest(
    RecordType type, {
    Species species = Species.dog,
    DateTime? birthday,
  }) => CareSchedule.suggest(
    type: type,
    species: species,
    birthday: birthday,
    dateGiven: given,
  );

  group('suggest', () {
    test('vaccines every year; flea/tick and heartworm monthly', () {
      expect(suggest(RecordType.vaccine)!.months, 12);
      expect(suggest(RecordType.fleaTick)!.months, 1);
      expect(suggest(RecordType.heartworm, species: Species.cat)!.months, 1);
    });

    test('deworming: monthly under 6 months, else every 3 months', () {
      expect(
        suggest(RecordType.deworming, birthday: DateTime(2026, 8, 1))!.months,
        1,
      );
      expect(
        suggest(RecordType.deworming, birthday: DateTime(2026, 5, 21))!.months,
        3,
      );
      expect(suggest(RecordType.deworming)!.months, 3);
    });

    test('none for medication, vet visit, weight and other species', () {
      expect(suggest(RecordType.medication), isNull);
      expect(suggest(RecordType.vetVisit), isNull);
      expect(suggest(RecordType.weight), isNull);
      expect(suggest(RecordType.vaccine, species: Species.rabbit), isNull);
    });

    test('text says to ask the vet, never a dose (BR-42)', () {
      expect(
        const ScheduleSuggestion(3).text,
        'Suggested: every 3 months · ask your vet',
      );
      expect(const ScheduleSuggestion(12).every, 'year');
      expect(const ScheduleSuggestion(1).every, 'month');
    });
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
    expect(
      CareSchedule.addMonths(DateTime(2026, 11, 21), 12),
      DateTime(2027, 11, 21),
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

    test('given today, next due after the suggestion; copies the basics', () {
      final RecordDraft next = CareSchedule.nextAfterDone(
        dog,
        record,
        DateTime(2026, 11, 21, 18),
      )!;
      expect(next.dateGiven, DateTime(2026, 11, 21));
      expect(next.nextDue, DateTime(2027, 2, 21));
      expect(next.product, 'Drontal');
      expect(next.notes, isNull);
      expect(next.remindD1, isFalse);
      expect(next.title, 'Deworming');
    });

    test('no suggestion: the old gap', () {
      final RecordDraft next = CareSchedule.nextAfterDone(
        bird,
        record,
        DateTime(2026, 11, 21),
      )!;
      expect(next.nextDue, DateTime(2026, 12, 5));
    });

    test('a one-off record has nothing to repeat', () {
      expect(
        CareSchedule.nextAfterDone(dog, record.copyWith(nextDue: null), given),
        isNull,
      );
    });
  });
}
