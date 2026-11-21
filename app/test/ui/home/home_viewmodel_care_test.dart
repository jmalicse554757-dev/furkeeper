import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/home/home_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/result.dart';

import '../../helpers/fake_session.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  createdAt: DateTime(2026, 1, 1),
);
final Pet _mingming = Pet(
  id: 'Pet2bbbbbbbbbbbbbbbb',
  name: 'Mingming',
  species: Species.cat,
  createdAt: DateTime(2026, 2, 1),
);
final Pet _muning = Pet(
  id: 'Pet3cccccccccccccccc',
  name: 'Muning',
  species: Species.cat,
  passedAway: true,
  createdAt: DateTime(2025, 1, 1),
);

PetRecord _r(
  String id,
  Pet pet, {
  RecordType type = RecordType.deworming,
  String? title,
  required DateTime given,
  DateTime? due,
}) => PetRecord(
  id: id,
  petId: pet.id,
  type: type,
  title: title ?? type.label,
  dateGiven: given,
  nextDue: due,
);

/// Prototype v2 page 6, relative to [today].
List<PetRecord> _sample(DateTime today) {
  DateTime d(int days) => today.add(Duration(days: days));
  return [
    _r(
      'hw',
      _bantay,
      type: RecordType.heartworm,
      title: 'Heartworm prevention',
      given: d(-60),
      due: d(-28),
    ),
    _r('dw', _bantay, given: d(-80), due: d(4)),
    _r(
      'rab',
      _bantay,
      type: RecordType.vaccine,
      title: 'Anti-rabies',
      given: d(-90),
      due: d(270),
    ),
    _r('flea', _mingming, type: RecordType.fleaTick, given: d(-10), due: d(20)),
    // A memorial pet's overdue record never shows.
    _r('old', _muning, given: d(-400), due: d(-300)),
  ];
}

void main() {
  final DateTime today = DateTime(2026, 11, 21);

  group('HomeViewModel care', () {
    late RecordRepositoryFake records;

    Future<HomeViewModel> make() async {
      final PetRepositoryFake pets = PetRepositoryFake(
        pets: [_bantay, _mingming, _muning],
      );
      final PetDeleteQueue queue = PetDeleteQueue(
        repository: pets,
        auth: AuthRepositoryFake(
          users: UserRepositoryFake(),
          signedIn: const AppUser(uid: 'u'),
        ),
      );
      final HomeViewModel vm = HomeViewModel(
        petRepository: pets,
        recordRepository: records,
        deleteQueue: queue,
        session: FakeSession(hasProfile: true),
        clock: () => DateTime(2026, 11, 21, 9),
      );
      addTearDown(() {
        vm.dispose();
        queue.dispose();
      });
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      return vm;
    }

    setUp(() => records = RecordRepositoryFake(records: _sample(today)));

    test('Next up = the overdue record; Today: BR-15 prompt first', () async {
      final HomeViewModel vm = await make();
      expect(vm.recordsLoading, isFalse);
      expect(vm.nextUp!.record!.id, 'hw');
      expect(vm.todayItems.map((i) => i.record?.id ?? 'prompt:${i.pet.name}'), [
        'prompt:Mingming',
        'hw',
        'dw',
        'flea',
        'rab',
      ]);
      expect(homeDueText(vm.nextUp!, today), startsWith('overdue since'));
    });

    test('Done (BR-14): old record done, next one added', () async {
      final HomeViewModel vm = await make();
      await vm.markDone.execute(vm.nextUp!);
      await Future<void>.delayed(Duration.zero);
      final PetRecord old = records.records.firstWhere((r) => r.id == 'hw');
      expect(old.isDone, isTrue);
      final PetRecord next = records.records.last;
      expect(next.title, 'Heartworm prevention');
      expect(next.dateGiven, today);
      expect(next.nextDue, DateTime(2026, 12, 21)); // monthly
      expect(vm.nextUp!.record!.id, isNot('hw'));
    });

    test('progress: due this month, done ones counted', () async {
      records.replaceAll([
        _r(
          'a',
          _bantay,
          given: DateTime(2026, 8, 1),
          due: DateTime(2026, 11, 1),
        ),
        _r(
          'b',
          _bantay,
          given: DateTime(2026, 11, 1),
          due: DateTime(2027, 2, 1),
        ),
        _r(
          'c',
          _mingming,
          type: RecordType.fleaTick,
          given: DateTime(2026, 10, 25),
          due: DateTime(2026, 11, 25),
        ),
      ]);
      final HomeViewModel vm = await make();
      expect(vm.progress, (done: 1, total: 2));
    });

    test('Undo after Done reverses the batch', () async {
      final HomeViewModel vm = await make();
      final CareItem item = vm.nextUp!;
      await vm.markDone.execute(item);
      final DoneUndo undo = vm.undoFor(item)!;
      expect(records.records.length, 6);
      await vm.undoDone.execute(undo);
      await Future<void>.delayed(Duration.zero);
      expect(records.records.length, 5);
      expect(records.records.firstWhere((r) => r.id == 'hw').isDone, isFalse);
      expect(vm.nextUp!.record!.id, 'hw');
    });

    test('a prompt can\'t be marked done', () async {
      records.replaceAll(const []);
      final HomeViewModel vm = await make();
      expect(vm.nextUp!.isRabiesPrompt, isTrue);
      await vm.markDone.execute(vm.nextUp!);
      expect(vm.markDone.result, isA<Error<RecordWrite>>());
      expect(records.calls['markDone'], isNull);
    });

    test('records read error', () async {
      final HomeViewModel vm = await make();
      records.setState(const RecordsFailed(PetException(PetError.notAllowed)));
      await Future<void>.delayed(Duration.zero);
      expect(vm.recordsError!.error, PetError.notAllowed);
      expect(vm.nextUp, isNull);
    });
  });
}
