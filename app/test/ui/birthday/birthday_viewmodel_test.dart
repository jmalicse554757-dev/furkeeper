import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/birthday/birthday_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/ui/birthday/birthday_viewmodel.dart';

// Pinned dates, far from the real today.
Pet _pet(DateTime birthday) => Pet(
  id: 'p1',
  name: 'Mochi',
  species: Species.dog,
  birthday: birthday,
  createdAt: DateTime(2030, 1, 1),
);

/// The first read is [before]; every later read is [after] (midnight
/// passed while the card was opening).
DateTime Function() _midnightClock(DateTime before, DateTime after) {
  bool first = true;
  return () {
    if (!first) return after;
    first = false;
    return before;
  };
}

Future<BirthdayRepositoryFake> _open(Pet pet, DateTime Function() clock) async {
  final BirthdayRepositoryFake seen = BirthdayRepositoryFake();
  final BirthdayViewModel vm = BirthdayViewModel(
    petId: pet.id,
    petRepository: PetRepositoryFake(pets: [pet]),
    recordRepository: RecordRepositoryFake(),
    birthdays: seen,
    clock: clock,
  );
  addTearDown(vm.dispose);
  await pumpEventQueue();
  return seen;
}

void main() {
  test('midnight between showing and marking: the monthly key is written, '
      'never the birthday key', () async {
    final BirthdayRepositoryFake seen = await _open(
      _pet(DateTime(2033, 1, 15)),
      _midnightClock(
        DateTime(2033, 6, 15, 23, 59, 59),
        DateTime(2033, 6, 16, 0, 0, 1),
      ),
    );
    expect(seen.marked, {'p1|2033|6'});
  });

  test(
    'midnight on New Year\'s Eve: the birthday key keeps its year',
    () async {
      final BirthdayRepositoryFake seen = await _open(
        _pet(DateTime(2030, 12, 31)),
        _midnightClock(
          DateTime(2033, 12, 31, 23, 59, 59),
          DateTime(2034, 1, 1, 0, 0, 1),
        ),
      );
      expect(seen.marked, {'p1|2033'});
    },
  );

  test('a monthly card on Dec 31 keeps its year and month', () async {
    final BirthdayRepositoryFake seen = await _open(
      _pet(DateTime(2033, 1, 31)),
      _midnightClock(
        DateTime(2033, 12, 31, 23, 59, 59),
        DateTime(2034, 1, 1, 0, 0, 1),
      ),
    );
    expect(seen.marked, {'p1|2033|12'});
  });
}
