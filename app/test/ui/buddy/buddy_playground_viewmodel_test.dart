import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/ui/buddy/buddy_playground_viewmodel.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/care_status.dart';

import '../../helpers/fake_session.dart';

const Pet _kaido = Pet(id: 'p1', name: 'Kaido', species: Species.dog);
const Pet _luna = Pet(id: 'p2', name: 'Luna', species: Species.cat);
const Pet _old = Pet(
  id: 'p3',
  name: 'Bantay',
  species: Species.dog,
  passedAway: true,
);

/// Sat, Dec 12 2026, noon (outside the default quiet hours).
final DateTime _noon = DateTime(2026, 12, 12, 12);

PetRecord _rec(
  String id,
  String petId,
  String title,
  DateTime? nextDue, {
  RecordType type = RecordType.deworming,
  bool suggested = false,
}) => PetRecord(
  id: id,
  petId: petId,
  type: type,
  title: title,
  dateGiven: DateTime(2026, 6, 1),
  nextDue: nextDue,
  suggested: suggested,
);

PetRecord _rabies(String id, String petId, DateTime next) =>
    _rec(id, petId, 'Anti-rabies', next, type: RecordType.vaccine);

/// Dogs and cats always have an anti-rabies record unless a test says not.
List<PetRecord> _rabiesFor(List<Pet> pets) => [
  for (final Pet p in pets) _rabies('rab-${p.id}', p.id, DateTime(2027, 6, 1)),
];

Future<BuddyPlaygroundViewModel> _vm({
  List<Pet> pets = const [_kaido],
  List<PetRecord>? records,
  String buddy = BuddyChoice.kiki,
  DateTime? now,
  PetsState? petsState,
  UserSettings? settings,
}) async {
  final BuddyPlaygroundViewModel vm = BuddyPlaygroundViewModel(
    pets: PetRepositoryFake(pets: pets, state: petsState),
    records: RecordRepositoryFake(records: records ?? _rabiesFor(pets)),
    session: FakeSession(
      hasProfile: true,
      settings: settings ?? UserSettings(buddy: buddy),
    ),
    clock: () => now ?? _noon,
  );
  // Let the fake streams deliver pets, then records.
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
  return vm;
}

final RegExp _doseWords = RegExp(r'\b(mg|ml|dose|doses|tablet|tablets)\b');

void main() {
  group('selected Buddy', () {
    test('the user\'s choice: name and sound', () async {
      final BuddyPlaygroundViewModel vm = await _vm();
      expect(vm.name, 'Kiki');
      expect(vm.sound, 'Meow~');
      expect(vm.userChoseNone, isFalse);
    });

    test('"None" shows Mochi on the playground and says so', () async {
      final BuddyPlaygroundViewModel vm = await _vm(buddy: BuddyChoice.none);
      expect(vm.name, 'Mochi');
      expect(vm.userChoseNone, isTrue);
    });

    test('previewBuddy switches here only; unknown ids are ignored', () async {
      final FakeSession session = FakeSession(
        hasProfile: true,
        settings: const UserSettings(buddy: BuddyChoice.kiki),
      );
      final BuddyPlaygroundViewModel vm = BuddyPlaygroundViewModel(
        pets: PetRepositoryFake(),
        records: RecordRepositoryFake(),
        session: session,
        clock: () => _noon,
      );
      vm.previewBuddy(BuddyChoice.shelly);
      expect(vm.name, 'Shelly');
      vm.previewBuddy('dragon');
      expect(vm.name, 'Shelly');
      expect(session.settings!.buddy, BuddyChoice.kiki); // nothing saved
    });
  });

  group('BR-29: mood and due flags come from the real data', () {
    test('overdue → remind; hasOverdue and hasDue', () async {
      final BuddyPlaygroundViewModel vm = await _vm(
        records: [
          ..._rabiesFor([_kaido]),
          _rec('r1', 'p1', 'Deworming', DateTime(2026, 12, 1)),
        ],
      );
      expect(vm.mood, BuddyState.remind);
      expect(vm.hasOverdue, isTrue);
      expect(vm.hasDue, isTrue);
    });

    test('due today → remind, not overdue', () async {
      final BuddyPlaygroundViewModel vm = await _vm(
        records: [
          ..._rabiesFor([_kaido]),
          _rec('r1', 'p1', 'Deworming', DateTime(2026, 12, 12)),
        ],
      );
      expect(vm.mood, BuddyState.remind);
      expect(vm.hasOverdue, isFalse);
      expect(vm.hasDue, isTrue);
    });

    test('nothing due → idle; quiet hours → sleep', () async {
      expect((await _vm()).mood, BuddyState.idle);
      final BuddyPlaygroundViewModel night = await _vm(
        now: DateTime(2026, 12, 12, 23),
      );
      expect(night.mood, BuddyState.sleep);
    });

    test(
      'a dog with no anti-rabies record counts as overdue (BR-15)',
      () async {
        final BuddyPlaygroundViewModel vm = await _vm(records: const []);
        expect(vm.hasOverdue, isTrue);
        expect(vm.mood, BuddyState.remind);
      },
    );
  });

  group('BR-29: words never say "all done" while something is due', () {
    final List<PetRecord> overdue = [
      ..._rabiesFor([_kaido]),
      _rec('r1', 'p1', 'Deworming', DateTime(2026, 12, 1)),
    ];

    test('Celebrate and Walk show the reminder words instead', () async {
      final BuddyPlaygroundViewModel vm = await _vm(records: overdue);
      for (final BuddyAction a in [BuddyAction.party, BuddyAction.walk]) {
        vm.selectAction(a);
        expect(vm.bubbleText, vm.reminderText, reason: a.name);
        expect(vm.bubbleText, isNot(contains('All done')));
        expect(vm.bubbleText, isNot(contains('nothing due')));
      }
    });

    test('with nothing due they use the Buddy\'s own words', () async {
      final BuddyPlaygroundViewModel vm = await _vm();
      vm.selectAction(BuddyAction.party);
      expect(vm.bubbleText, 'All done! Kiki is boxing the feather toy.');
      vm.selectAction(BuddyAction.walk);
      expect(vm.bubbleText, BuddyPlaygroundViewModel.walkTexts['kiki']);
    });

    test('reminder words name the real pet and date, no sample data', () async {
      final BuddyPlaygroundViewModel vm = await _vm(records: overdue);
      vm.selectAction(BuddyAction.remind);
      expect(
        vm.bubbleText,
        "Meow~ Checking Kaido's list… Deworming, overdue since Dec 1.",
      );
      expect(vm.bubbleText, isNot(contains('Bantay')));
      expect(vm.bubbleText, isNot(contains('Oct 30')));
    });

    test('"All caught up" never while overdue', () async {
      final BuddyPlaygroundViewModel vm = await _vm(records: overdue);
      expect(vm.allCaughtUp, isFalse);
      expect(
        vm.quickAnswers.map((a) => a.kind),
        isNot(contains(QuickAnswerKind.allCaughtUp)),
      );
    });

    test('"All caught up" never while something is due this week', () async {
      final BuddyPlaygroundViewModel vm = await _vm(
        records: [
          ..._rabiesFor([_kaido]),
          _rec('r1', 'p1', 'Deworming', DateTime(2026, 12, 15)),
        ],
      );
      expect(vm.allCaughtUp, isFalse);
    });

    test('"All caught up" first when nothing is due this week', () async {
      final BuddyPlaygroundViewModel vm = await _vm();
      expect(vm.allCaughtUp, isTrue);
      expect(vm.quickAnswers.first.kind, QuickAnswerKind.allCaughtUp);
      expect(vm.quickAnswers.first.title, 'All caught up');
    });
  });

  group('Quick answers (?)', () {
    test('each living pet: next due item and next anti-rabies', () async {
      final BuddyPlaygroundViewModel vm = await _vm(
        pets: const [_kaido, _luna],
        records: [
          _rabies('rk', 'p1', DateTime(2027, 6, 1)),
          _rabies('rl', 'p2', DateTime(2027, 3, 4)),
          _rec('d1', 'p1', 'Deworming', DateTime(2027, 1, 20)),
        ],
      );
      final List<QuickAnswer> pet = vm.quickAnswers
          .where((a) => a.petId != null)
          .toList();
      expect(pet.map((a) => '${a.kind.name}|${a.title}|${a.subtitle}'), [
        'nextDue|Kaido · Deworming|Next Jan 20, 2027',
        'nextRabies|Kaido · Anti-rabies|Next Jun 1, 2027',
        'nextDue|Luna · Anti-rabies|Next Mar 4, 2027',
        'nextRabies|Luna · Anti-rabies|Next Mar 4, 2027',
      ]);
    });

    test('memorial pets are left out', () async {
      final BuddyPlaygroundViewModel vm = await _vm(
        pets: const [_kaido, _old],
        records: [
          ..._rabiesFor([_kaido]),
          _rec('o1', 'p3', 'Deworming', DateTime(2026, 12, 1)),
        ],
      );
      expect(vm.quickAnswers.where((a) => a.petId == 'p3'), isEmpty);
      expect(vm.livingPets, [_kaido]);
      expect(vm.hasOverdue, isFalse);
    });

    test('a guide suggestion keeps "Suggested · ask your vet"', () async {
      final BuddyPlaygroundViewModel vm = await _vm(
        records: [
          _rabies('rk', 'p1', DateTime(2027, 6, 1)),
          _rec('s1', 'p1', 'Deworming', DateTime(2027, 2, 1), suggested: true),
        ],
      );
      final QuickAnswer due = vm.quickAnswers.firstWhere(
        (a) => a.kind == QuickAnswerKind.nextDue,
      );
      expect(due.suggested, isTrue);
      expect(due.subtitle, endsWith(suggestedText));
    });

    test('no anti-rabies record → the BR-15 prompt', () async {
      final BuddyPlaygroundViewModel vm = await _vm(records: const []);
      final QuickAnswer rabies = vm.quickAnswers.firstWhere(
        (a) => a.kind == QuickAnswerKind.nextRabies,
      );
      expect(rabies.subtitle, 'Add anti-rabies record · required by law');
      expect(rabies.lawRequired, isTrue);
    });

    test('ends with the guide and vet map links', () async {
      final List<QuickAnswer> answers = (await _vm()).quickAnswers;
      expect(answers[answers.length - 2].routeName, AppRouteNames.guide);
      expect(answers.last.routeName, AppRouteNames.vets);
    });

    test('BR-42: no dose words in any answer or bubble', () async {
      final BuddyPlaygroundViewModel vm = await _vm(
        records: [
          ..._rabiesFor([_kaido]),
          _rec('r1', 'p1', 'Deworming', DateTime(2026, 12, 1)),
        ],
      );
      for (final QuickAnswer a in vm.quickAnswers) {
        expect('${a.title} ${a.subtitle}', isNot(matches(_doseWords)));
      }
      for (final String b in BuddyChoice.buddies) {
        vm.previewBuddy(b);
        for (final BuddyAction a in BuddyAction.values) {
          vm.selectAction(a);
          for (int i = 0; i < 3; i++) {
            expect(vm.bubbleText, isNot(matches(_doseWords)), reason: '$b $a');
            if (a == BuddyAction.pet) vm.petBuddy();
          }
        }
      }
    });
  });

  group('actions, Pet me and the tour', () {
    test('prototype order and labels', () {
      expect(BuddyPlaygroundViewModel.actionLabels.values, [
        'Say hi',
        'Walk',
        'Reminder',
        'Celebrate',
        'Error',
        'Sleep',
        'Pet me',
        'Help',
      ]);
    });

    test('tapping the Buddy cycles 3 reactions', () async {
      final BuddyPlaygroundViewModel vm = await _vm();
      vm.petBuddy();
      expect(vm.action, BuddyAction.pet);
      expect(vm.petIndex, 0);
      expect(vm.sfx, 'prrrr…');
      vm.petBuddy();
      vm.petBuddy();
      expect(vm.petIndex, 2);
      vm.petBuddy();
      expect(vm.petIndex, 0);
    });

    test('Help: 4 steps, step 2 names quick answers, Got it ends', () async {
      final BuddyPlaygroundViewModel vm = await _vm();
      vm.startTour();
      expect(vm.action, BuddyAction.help);
      expect(vm.ctaLabel, 'Next');
      vm.ctaMain();
      expect(
        vm.bubbleText,
        'Tap ? for quick answers, like your next anti-rabies date. (2/4)',
      );
      vm
        ..ctaMain()
        ..ctaMain();
      expect(vm.tourStep, 3);
      expect(vm.ctaLabel, 'Got it');
      expect(vm.face, BuddyFace.happy);
      vm.ctaMain();
      expect(vm.action, BuddyAction.hello);
      expect(vm.tourStep, 0);
    });

    test(
      'Reminder "Mark as done" is a demo: party + notice, no data change',
      () async {
        final RecordRepositoryFake records = RecordRepositoryFake(
          records: [
            ..._rabiesFor([_kaido]),
            _rec('r1', 'p1', 'Deworming', DateTime(2026, 12, 1)),
          ],
        );
        final BuddyPlaygroundViewModel vm = BuddyPlaygroundViewModel(
          pets: PetRepositoryFake(pets: const [_kaido]),
          records: records,
          session: FakeSession(hasProfile: true),
          clock: () => _noon,
        );
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        vm.selectAction(BuddyAction.remind);
        expect(vm.ctaLabel, 'Mark as done');
        vm.ctaMain();
        expect(vm.action, BuddyAction.party);
        expect(vm.showDemoNotice, isTrue);
        expect(
          BuddyPlaygroundViewModel.demoNotice,
          "Practice: your records don't change",
        );
        expect(records.calls['markDone'], isNull);
        expect(vm.hasOverdue, isTrue); // still overdue: nothing changed
        expect(vm.bubbleText, vm.reminderText); // BR-29
      },
    );

    test('Remind me later → Walk; Error: Try again / OK → Say hi', () async {
      final BuddyPlaygroundViewModel vm = await _vm();
      vm
        ..selectAction(BuddyAction.remind)
        ..ctaLater();
      expect(vm.action, BuddyAction.walk);
      vm.selectAction(BuddyAction.error);
      expect(vm.bubbleText, BuddyPlaygroundViewModel.errorText);
      expect((vm.ctaLabel, vm.ctaLaterLabel), ('Try again', 'OK'));
      vm.ctaMain();
      expect(vm.action, BuddyAction.hello);
      vm
        ..selectAction(BuddyAction.error)
        ..ctaLater();
      expect(vm.action, BuddyAction.hello);
    });

    test('faces follow the prototype', () async {
      final BuddyPlaygroundViewModel vm = await _vm();
      const Map<BuddyAction, BuddyFace> faces = {
        BuddyAction.hello: BuddyFace.happy,
        BuddyAction.walk: BuddyFace.normal,
        BuddyAction.remind: BuddyFace.normal,
        BuddyAction.party: BuddyFace.happy,
        BuddyAction.error: BuddyFace.worried,
        BuddyAction.sleep: BuddyFace.sleepy,
      };
      for (final MapEntry<BuddyAction, BuddyFace> e in faces.entries) {
        vm.selectAction(e.key);
        expect(vm.face, e.value, reason: e.key.name);
      }
      vm.petBuddy(); // Kiki's first reaction: slow blink, normal face
      expect(vm.face, BuddyFace.normal);
    });

    test('Sleep names the end of the user\'s quiet hours', () async {
      final BuddyPlaygroundViewModel vm = await _vm(
        settings: const UserSettings(buddy: BuddyChoice.pip, quietTo: '06:00'),
      );
      vm.selectAction(BuddyAction.sleep);
      expect(
        vm.bubbleText,
        'Yawn… Pip flutters up to the nest. Reminders wait until 6:00 AM.',
      );
    });
  });

  group('error, retry and motion', () {
    test('a read error shows; quick answers keep only the links', () async {
      final BuddyPlaygroundViewModel vm = await _vm(
        petsState: const PetsFailed(PetException(PetError.unknown)),
      );
      expect(vm.error, isNotNull);
      expect(vm.allCaughtUp, isFalse);
      expect(vm.quickAnswers.map((a) => a.kind), [
        QuickAnswerKind.guide,
        QuickAnswerKind.vetMap,
      ]);
      await vm.retry.execute();
      expect(vm.retry.result, isNotNull);
    });

    test('retry reads again and recovers', () async {
      final PetRepositoryFake pets = PetRepositoryFake(pets: const [_kaido]);
      final BuddyPlaygroundViewModel vm = BuddyPlaygroundViewModel(
        pets: pets,
        records: RecordRepositoryFake(records: _rabiesFor([_kaido])),
        session: FakeSession(hasProfile: true),
        clock: () => _noon,
      );
      await vm.retry.execute();
      expect(vm.loading, isTrue);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(vm.loading, isFalse);
      expect(vm.error, isNull);
      expect(vm.livingPets, [_kaido]);
    });

    test('reduceMotion is set by the screen and notifies once', () async {
      final BuddyPlaygroundViewModel vm = await _vm();
      int n = 0;
      vm.addListener(() => n++);
      vm.reduceMotion = true;
      vm.reduceMotion = true;
      expect(vm.reduceMotion, isTrue);
      expect(n, 1);
    });
  });
}
