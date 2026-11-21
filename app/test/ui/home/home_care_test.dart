import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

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
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/ui/home/home_viewmodel.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/ui/records/record_details_screen.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/result.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

import 'package:furkeeper/ui/pets/widgets/my_pet_card.dart';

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

  group('MyPetsViewModel care', () {
    test('chip and "n needs care this week"', () async {
      final PetRepositoryFake pets = PetRepositoryFake(
        pets: [_bantay, _mingming, _muning],
      );
      final RecordRepositoryFake records = RecordRepositoryFake(
        records: [
          ..._sample(today),
          _r(
            'mrab',
            _mingming,
            type: RecordType.vaccine,
            title: 'Anti-rabies',
            given: today.subtract(const Duration(days: 10)),
            due: today.add(const Duration(days: 355)),
          ),
        ],
      );
      final PetDeleteQueue queue = PetDeleteQueue(
        repository: pets,
        auth: AuthRepositoryFake(users: UserRepositoryFake()),
      );
      final MyPetsViewModel vm = MyPetsViewModel(
        petRepository: pets,
        recordRepository: records,
        deleteQueue: queue,
        session: FakeSession(hasProfile: true),
        now: () => today,
      );
      addTearDown(() {
        vm.dispose();
        queue.dispose();
      });
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(vm.countText, '3 pets · 1 needs care this week');
      expect(vm.chipFor(_bantay), 'Heartworm prevention overdue');
      expect(vm.chipStatus(_bantay), CareStatus.overdue);
      expect(vm.chipFor(_mingming), isNull); // All up to date
      expect(vm.showsChip(_muning), isFalse);
    });
  });

  group('screens', () {
    DateTime realToday() {
      final DateTime n = DateTime.now();
      return DateTime(n.year, n.month, n.day);
    }

    Future<GoRouter> open(WidgetTester tester, RecordRepositoryFake records) {
      tester.view
        ..physicalSize = const Size(1170, 2532)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      return pumpApp(
        tester,
        session: FakeSession(hasProfile: true, profileName: 'Joshua'),
        petRepository: PetRepositoryFake(pets: [_bantay, _mingming, _muning]),
        recordRepository: records,
      );
    }

    testWidgets('Home page 6: Next up + Done, Today, progress', (tester) async {
      final RecordRepositoryFake records = RecordRepositoryFake(
        records: _sample(realToday()),
      );
      await open(tester, records);
      expect(find.text('Heartworm prevention'), findsNWidgets(2));
      expect(find.text('Done'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Add anti-rabies record'), findsOneWidget);
      expect(find.text('Mingming · required by law'), findsOneWidget);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(
        find.text('Heartworm prevention done for Bantay.'),
        findsOneWidget,
      );
      expect(records.calls['markDone'], 1);
    });

    testWidgets('Done shows a 5 s Undo that reverses it', (tester) async {
      final RecordRepositoryFake records = RecordRepositoryFake(
        records: _sample(realToday()),
      );
      await open(tester, records);
      await tester.tap(find.text('Done'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('Undo'), findsOneWidget);
      await tester.tap(find.textContaining('Undo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(records.calls['undoMarkDone'], 1);
      expect(records.records.firstWhere((r) => r.id == 'hw').isDone, isFalse);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a Today circle marks done; a row opens details', (
      tester,
    ) async {
      final RecordRepositoryFake records = RecordRepositoryFake(
        records: _sample(realToday()),
      );
      await open(tester, records);
      final Finder circle = find.bySemanticsLabel(
        'Mark done: Deworming for Bantay',
      );
      await tester.ensureVisible(circle);
      await tester.pumpAndSettle();
      await tester.tap(circle);
      await tester.pumpAndSettle();
      expect(records.calls['markDone'], 1);

      await tester.ensureVisible(find.text('Flea and tick'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Flea and tick'));
      await tester.pumpAndSettle();
      expect(find.byType(RecordDetailsScreen), findsOneWidget);
    });

    testWidgets('My pets: chips and the needs-care count', (tester) async {
      final RecordRepositoryFake records = RecordRepositoryFake(
        records: _sample(realToday()),
      );
      final GoRouter router = await open(tester, records);
      router.go(AppPaths.pets);
      await tester.pumpAndSettle();
      expect(find.textContaining('needs care this week'), findsOneWidget);
      expect(find.text('Heartworm prevention overdue'), findsOneWidget);
      expect(find.text(PetCareChip.allGood), findsOneWidget); // Mingming
      expect(find.byType(PetCareChip), findsNWidgets(2)); // not Muning
    });
  });
}
