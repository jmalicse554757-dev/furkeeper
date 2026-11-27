import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/utils/care_status.dart';

PetRecord _r(
  String id, {
  required DateTime given,
  required DateTime created,
  bool suggested = false,
}) => PetRecord(
  id: id,
  petId: 'p1',
  type: RecordType.vaccine,
  title: 'Anti-rabies',
  dateGiven: given,
  nextDue: DateTime(given.year + 1, given.month, given.day),
  suggested: suggested,
  createdAt: created,
);

/// Newest first by date given, like the repository.
List<PetRecord> _byGiven(List<PetRecord> list) =>
    [...list]..sort((a, b) => b.dateGiven.compareTo(a.dateGiven));

void main() {
  group('BR-43: a real record replaces a guide suggestion', () {
    final PetRecord oldReal = _r(
      'old',
      given: DateTime(2025, 11, 1),
      created: DateTime(2025, 11, 1),
    );
    final PetRecord suggestion = _r(
      'sug',
      given: DateTime(2026, 11, 27),
      created: DateTime(2026, 11, 27, 10),
      suggested: true,
    );

    test(
      'a suggestion added after an older real record is the current one',
      () {
        expect(latestIds(_byGiven([oldReal, suggestion])), {'sug'});
      },
    );

    test('a real record entered later wins, even with an older date given', () {
      final PetRecord realLater = _r(
        'real',
        given: DateTime(2026, 11, 20), // before the suggestion's date
        created: DateTime(2026, 11, 28), // but added after it
      );
      expect(latestIds(_byGiven([oldReal, suggestion, realLater])), {'real'});
    });

    test('a real record still syncing (no createdAt yet) wins', () {
      final PetRecord pending = PetRecord(
        id: 'pending',
        petId: 'p1',
        type: RecordType.vaccine,
        title: 'Anti-rabies',
        dateGiven: DateTime(2026, 11, 20),
      );
      expect(latestIds(_byGiven([suggestion, pending])), {'pending'});
    });

    test(
      'only a suggestion → it is the current one; other items unchanged',
      () {
        final PetRecord dw = PetRecord(
          id: 'dw',
          petId: 'p1',
          type: RecordType.deworming,
          title: 'Deworming',
          dateGiven: DateTime(2026, 10, 1),
        );
        expect(latestIds(_byGiven([suggestion, dw])), {'sug', 'dw'});
      },
    );
  });

  test('BR-43 words: an open suggestion says so; a replaced one too', () {
    final PetRecord s = _r(
      'sug',
      given: DateTime(2026, 11, 27),
      created: DateTime(2026, 11, 27),
      suggested: true,
    );
    expect(
      rowSubtitle(s, CareStatus.upcoming, DateTime(2026, 11, 27)),
      'Next Nov 27, 2027 · $suggestedText',
    );
    expect(
      rowSubtitle(s, CareStatus.done, DateTime(2026, 11, 27)),
      "Suggested · replaced by your vet's record",
    );
  });

  group('suggestions are only planned reminders (not care items)', () {
    final DateTime today = DateTime(2026, 11, 27);
    final Pet dog = Pet(
      id: 'p1',
      name: 'Bantay',
      species: Species.dog,
      birthday: DateTime(2023, 3, 14),
    );
    final PetRecord sugRabies = _r(
      'sug',
      given: today,
      created: today,
      suggested: true,
    );

    test(
      'BR-15: a suggested anti-rabies keeps the "required by law" prompt',
      () {
        final List<CareItem> items = careItemsOf(dog, [sugRabies], today);
        expect(items.single.isRabiesPrompt, isTrue);
      },
    );

    test('a suggestion never counts for Home, needs care or Up to date', () {
      final PetRecord overdueSuggestion = PetRecord(
        id: 'dw',
        petId: 'p1',
        type: RecordType.deworming,
        title: 'Deworming',
        dateGiven: DateTime(2026, 10, 1),
        nextDue: DateTime(2026, 11, 1),
        suggested: true,
      );
      final PetRecord realRabies = _r(
        'real',
        given: DateTime(2026, 6, 1),
        created: DateTime(2026, 6, 1),
      );
      final List<CareItem> items = careItemsOf(dog, [
        overdueSuggestion,
        realRabies,
      ], today);
      expect(items.map((i) => i.record?.id), ['real']);
      expect(items.any((i) => i.needsCare), isFalse);
      expect(upToDatePercent(items), 100);
    });
  });
}
