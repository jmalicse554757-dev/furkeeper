import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/home/home_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

import '../../helpers/fake_session.dart';

// M7 edge cases for Home.
//
// Already covered by home_viewmodel_test.dart, home_viewmodel_care_test.dart
// and home_viewmodel_buddy_test.dart, not repeated here: greeting at 0/11/12/
// 17/18/23 and 11:59, first name fallbacks, the loading / no pets / cached
// states, the pet row order and the undo window, Next up texts, Next up = the
// overdue record with the prompt first in Today, Done and Undo, progress,
// a prompt can't be done, the records error, and BR-29 states.

final DateTime _today = DateTime(2026, 11, 21);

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
  DateTime? given,
  DateTime? due,
}) => PetRecord(
  id: id,
  petId: pet.id,
  type: type,
  title: type.label,
  dateGiven: given ?? DateTime(2026, 8, 1),
  nextDue: due,
);

/// A rabies record far in the future: no BR-15 prompt for [pet].
PetRecord _rabies(Pet pet) => PetRecord(
  id: 'rab-${pet.id}',
  petId: pet.id,
  type: RecordType.vaccine,
  title: 'Anti-rabies',
  dateGiven: DateTime(2026, 6, 1),
  nextDue: DateTime(2027, 6, 1),
);

class _Setup {
  _Setup({
    List<Pet> pets = const [],
    List<PetRecord> records = const [],
    FakeSession? session,
    ReminderRepositoryFake? reminders,
    DateTime Function()? clock,
  }) {
    repo = PetRepositoryFake(pets: pets);
    this.session = session ?? FakeSession(hasProfile: true);
    queue = PetDeleteQueue(
      repository: repo,
      auth: AuthRepositoryFake(
        users: UserRepositoryFake(),
        signedIn: const AppUser(uid: 'u1'),
      ),
    );
    vm = HomeViewModel(
      petRepository: repo,
      recordRepository: RecordRepositoryFake(records: records),
      deleteQueue: queue,
      session: this.session,
      reminders: reminders,
      clock: clock ?? () => DateTime(2026, 11, 21, 9),
    );
    addTearDown(close);
  }

  late final PetRepositoryFake repo;
  late final FakeSession session;
  late final PetDeleteQueue queue;
  late final HomeViewModel vm;
  bool _closed = false;

  /// The timers must be gone before a widget test body ends.
  void close() {
    if (_closed) return;
    _closed = true;
    vm.dispose();
    queue.dispose();
  }

  Future<HomeViewModel> ready() async {
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    return vm;
  }
}

void main() {
  group('greeting minute boundaries', () {
    test('there is no 05:00 boundary: 04:59 and 05:00 are both morning', () {
      expect(HomeViewModel.greetingFor(DateTime(2026, 11, 21, 4, 59)),
          'Good morning,');
      expect(HomeViewModel.greetingFor(DateTime(2026, 11, 21, 5)),
          'Good morning,');
    });

    test('17:59 is afternoon, 18:00 is evening', () {
      expect(HomeViewModel.greetingFor(DateTime(2026, 11, 21, 17, 59)),
          'Good afternoon,');
      expect(HomeViewModel.greetingFor(DateTime(2026, 11, 21, 18)),
          'Good evening,');
    });

    test('midnight and 23:59', () {
      expect(HomeViewModel.greetingFor(DateTime(2026, 11, 21)),
          'Good morning,');
      expect(HomeViewModel.greetingFor(DateTime(2026, 11, 21, 23, 59)),
          'Good evening,');
    });
  });

  group('Next up and Today', () {
    test('a real item wins over the BR-15 prompt, even a future one',
        () async {
      final _Setup s = _Setup(
        pets: [_bantay, _mingming],
        records: [
          _rabies(_bantay),
          _r('dw', _bantay, due: _today.add(const Duration(days: 4))),
        ],
      );
      final HomeViewModel vm = await s.ready();
      expect(vm.nextUp!.record!.id, 'dw');
      expect(vm.todayItems.first.isRabiesPrompt, isTrue);
      expect(vm.todayItems.first.pet.name, 'Mingming');
      expect(vm.todayItems[1].record!.id, 'dw');
    });

    test('Today stops at 5 open items, soonest first', () async {
      final _Setup s = _Setup(
        pets: [_bantay, _mingming],
        records: [
          _rabies(_bantay),
          _rabies(_mingming),
          _r('b-dw', _bantay, due: _today.add(const Duration(days: 1))),
          _r('m-dw', _mingming, due: _today.add(const Duration(days: 2))),
          _r('b-flea', _bantay, type: RecordType.fleaTick,
              due: _today.add(const Duration(days: 3))),
          _r('m-flea', _mingming, type: RecordType.fleaTick,
              due: _today.add(const Duration(days: 4))),
          _r('b-hw', _bantay, type: RecordType.heartworm,
              due: _today.add(const Duration(days: 5))),
          _r('m-hw', _mingming, type: RecordType.heartworm,
              due: _today.add(const Duration(days: 6))),
        ],
      );
      final HomeViewModel vm = await s.ready();
      expect(vm.todayItems.map((i) => i.record!.id), [
        'b-dw',
        'm-dw',
        'b-flea',
        'm-flea',
        'b-hw',
      ]);
    });

    test('the prompts count as items of the 5', () async {
      final _Setup s = _Setup(
        pets: [_bantay, _mingming],
        records: [
          _r('b-dw', _bantay, due: _today.add(const Duration(days: 1))),
          _r('m-dw', _mingming, due: _today.add(const Duration(days: 2))),
          _r('b-flea', _bantay, type: RecordType.fleaTick,
              due: _today.add(const Duration(days: 3))),
          _r('m-flea', _mingming, type: RecordType.fleaTick,
              due: _today.add(const Duration(days: 4))),
        ],
      );
      final HomeViewModel vm = await s.ready();
      expect(vm.todayItems, hasLength(5));
      expect(vm.todayItems.where((i) => i.isRabiesPrompt), hasLength(2));
      expect(vm.todayItems.where((i) => i.record != null), hasLength(3));
    });

    test('only a memorial pet: no tasks and an empty progress', () async {
      final _Setup s = _Setup(
        pets: [_muning],
        records: [
          _r('old', _muning, due: _today.subtract(const Duration(days: 30))),
        ],
      );
      final HomeViewModel vm = await s.ready();
      expect(vm.pets.map((p) => p.name), ['Muning']);
      expect(vm.nextUp, isNull);
      expect(vm.todayItems, isEmpty);
      expect(vm.progress, (done: 0, total: 0));
      expect(vm.recordsLoading, isFalse);
    });
  });

  test('memorial pets still count toward the 20 pet limit', () async {
    final List<Pet> pets = [
      for (int i = 0; i < 19; i++)
        Pet(id: 'l$i', name: 'L$i', species: Species.dog,
            createdAt: DateTime(2026, 1, 1)),
      _muning,
    ];
    final _Setup s = _Setup(pets: pets);
    final HomeViewModel vm = await s.ready();
    expect(vm.pets, hasLength(20));
    expect(vm.canAdd, isFalse);
  });

  group('Allow notifications (15)', () {
    test('asked once, then never again', () async {
      final _Setup s = _Setup(
        pets: [_bantay],
        reminders: ReminderRepositoryFake(shown: false),
      );
      final HomeViewModel vm = await s.ready();
      expect(vm.takeReminderPrompt(), isTrue);
      expect(vm.takeReminderPrompt(), isFalse);
    });

    test('not asked when the explainer was shown before', () async {
      final _Setup s = _Setup(
        pets: [_bantay],
        reminders: ReminderRepositoryFake(shown: true),
      );
      expect((await s.ready()).takeReminderPrompt(), isFalse);
    });

    test('not asked without a living pet', () async {
      final _Setup s = _Setup(
        pets: [_muning],
        reminders: ReminderRepositoryFake(shown: false),
      );
      final HomeViewModel vm = await s.ready();
      expect(vm.takeReminderPrompt(), isFalse);
    });

    test('not asked without a ReminderRepository', () async {
      final _Setup s = _Setup(pets: [_bantay]);
      expect((await s.ready()).takeReminderPrompt(), isFalse);
    });
  });

  testWidgets('Mochi is re-checked once a minute, and only notifies on a '
      'change', (WidgetTester tester) async {
    DateTime now = DateTime(2026, 11, 27, 7, 59);
    final _Setup s = _Setup(
      pets: [_bantay],
      session: FakeSession(
        hasProfile: true,
        settings: const UserSettings(quietFrom: '08:00', quietTo: '10:00'),
      ),
      clock: () => now,
    );
    await tester.pump();
    await tester.pump();
    final HomeViewModel vm = s.vm;
    expect(vm.buddyState, isNot(BuddyState.sleep));

    int notifies = 0;
    void count() => notifies++;
    vm.addListener(count);
    addTearDown(() => vm.removeListener(count));

    // 08:00: quiet hours start; the next minute check sees it.
    now = DateTime(2026, 11, 27, 8, 0, 30);
    await tester.pump(const Duration(minutes: 1));
    expect(vm.buddyState, BuddyState.sleep);
    expect(notifies, greaterThan(0));

    // 08:01: still asleep, so no rebuild from the mood check.
    final int before = notifies;
    now = DateTime(2026, 11, 27, 8, 1, 30);
    await tester.pump(const Duration(minutes: 1));
    expect(notifies, before);
    s.close();
  });

  testWidgets('the greeting rebuilds when the hour turns',
      (WidgetTester tester) async {
    DateTime now = DateTime(2026, 11, 27, 11, 59, 30);
    final _Setup s = _Setup(pets: [_bantay], clock: () => now);
    await tester.pump();
    await tester.pump();
    final HomeViewModel vm = s.vm;
    expect(vm.greeting, 'Good morning,');

    int notifies = 0;
    void count() => notifies++;
    vm.addListener(count);
    addTearDown(() => vm.removeListener(count));

    now = DateTime(2026, 11, 27, 12, 0, 31);
    await tester.pump(const Duration(seconds: 31));
    expect(vm.greeting, 'Good afternoon,');
    expect(notifies, greaterThan(0));
    s.close();
  });
}
