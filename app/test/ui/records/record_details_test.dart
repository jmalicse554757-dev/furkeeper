import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/ui/records/record_details_screen.dart';
import 'package:furkeeper/ui/records/record_details_viewmodel.dart';
import 'package:furkeeper/ui/records/record_form_screen.dart';
import 'package:furkeeper/utils/care_status.dart';

import '../../helpers/pump_app.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  createdAt: DateTime(2026, 1, 1),
);

final DateTime _today = DateTime(2026, 11, 21);

PetRecord _rabies({DateTime? due, String id = 'Rec1aaaaaaaaaaaaaaaa'}) =>
    PetRecord(
      id: id,
      petId: _bantay.id,
      type: RecordType.vaccine,
      title: 'Anti-rabies',
      dateGiven: DateTime(2026, 10, 21),
      nextDue: due ?? DateTime(2027, 10, 21),
      product: 'Rabisin',
      lotNo: 'L-2291',
      clinicName: 'Sample Animal Hospital',
      vetName: 'Dr. A. Santos',
      weightKg: 14.2,
      remindD1: false,
      updatedAt: DateTime(2026, 10, 21),
    );

void main() {
  group('RecordDetailsViewModel', () {
    late PetRepositoryFake pets;
    late RecordRepositoryFake records;

    RecordDetailsViewModel vm(String recordId) {
      final RecordDetailsViewModel m = RecordDetailsViewModel(
        petId: _bantay.id,
        recordId: recordId,
        pets: pets,
        records: records,
        now: () => _today,
      );
      addTearDown(m.dispose);
      return m;
    }

    setUp(() {
      pets = PetRepositoryFake(pets: [_bantay]);
      records = RecordRepositoryFake(records: [_rabies()]);
    });

    test('loading, then the record with its status and photos', () async {
      records.photoCount[_rabies().id] = 2;
      final RecordDetailsViewModel m = vm(_rabies().id);
      expect(m.loading, isTrue);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(m.loading, isFalse);
      expect(m.record!.title, 'Anti-rabies');
      expect(m.status, CareStatus.upcoming);
      expect(m.showsReminders, isTrue);
      expect(m.photos, hasLength(2));
      expect(m.remindOn(RemindWhen.d1), isFalse);
    });

    test('toggling a reminder updates the record', () async {
      final RecordDetailsViewModel m = vm(_rabies().id);
      await Future<void>.delayed(Duration.zero);
      await m.toggleRemind.execute(RemindWhen.d1);
      await Future<void>.delayed(Duration.zero);
      expect(records.records.single.remindD1, isTrue);
      expect(m.remindOn(RemindWhen.d1), isTrue);
    });

    test('a replaced record is done; no reminders', () async {
      records.replaceAll([
        _rabies(),
        _rabies(id: 'newer').copyWith(dateGiven: DateTime(2026, 11, 1)),
      ]);
      final RecordDetailsViewModel m = vm(_rabies().id);
      await Future<void>.delayed(Duration.zero);
      expect(m.status, CareStatus.done);
      expect(m.showsReminders, isFalse);
    });

    test('unknown record → gone; read error → error', () async {
      final RecordDetailsViewModel m = vm('nope');
      await Future<void>.delayed(Duration.zero);
      expect(m.gone, isTrue);
      records.setState(const RecordsFailed(PetException(PetError.notAllowed)));
      await Future<void>.delayed(Duration.zero);
      expect(m.error!.error, PetError.notAllowed);
      expect(m.gone, isFalse);
    });

    test('memorial pet: read-only, no reminders', () async {
      pets.setState(PetsReady([_bantay.copyWith(passedAway: true)]));
      final RecordDetailsViewModel m = vm(_rabies().id);
      await Future<void>.delayed(Duration.zero);
      expect(m.readOnly, isTrue);
      expect(m.showsReminders, isFalse);
    });

    test('a failed delete shows the error', () async {
      final RecordDetailsViewModel m = vm(_rabies().id);
      await Future<void>.delayed(Duration.zero);
      records.failNext = PetError.offline;
      await m.delete.execute();
      expect(m.actionError, PetError.offline.message);
    });
  });

  group('screen', () {
    Future<GoRouter> open(
      WidgetTester tester, {
      required PetRepositoryFake pets,
      required RecordRepositoryFake records,
      String? recordId,
    }) async {
      final GoRouter router = await pumpApp(
        tester,
        petRepository: pets,
        recordRepository: records,
      );
      router.pushNamed(
        AppRouteNames.recordDetails,
        pathParameters: {
          AppRouteParams.petId: _bantay.id,
          AppRouteParams.recordId: recordId ?? _rabies().id,
        },
      );
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets('page 25: title, status card, details, remind me', (
      tester,
    ) async {
      await open(
        tester,
        pets: PetRepositoryFake(pets: [_bantay]),
        records: RecordRepositoryFake(records: [_rabies()]),
      );
      expect(find.text('Anti-rabies'), findsOneWidget);
      expect(find.textContaining('Bantay · Aspin'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('UP TO DATE'), findsOneWidget);
      expect(find.text('Next due Oct 21, 2027'), findsOneWidget);
      expect(find.text(RecordDetailsScreen.rabiesLaw), findsOneWidget);
      expect(find.text('Oct 21, 2026'), findsOneWidget);
      expect(find.text('Sample Animal Hospital'), findsOneWidget);
      expect(find.text('Dr. A. Santos'), findsOneWidget);
      expect(find.text('Vaccine / lot no.'), findsOneWidget);
      expect(find.text('Rabisin · L-2291'), findsOneWidget);
      expect(find.text('14.2 kg'), findsOneWidget);
      expect(find.text('Notes'), findsNothing); // missing rows are hidden
      await tester.scrollUntilVisible(find.text('REMIND ME'), 200);
      expect(find.text('REMIND ME'), findsOneWidget);
      expect(find.text('Share with my vet'), findsNothing); // Dec 3–5
      await tester.scrollUntilVisible(
        find.text(RecordDetailsScreen.deleteLabel),
        200,
      );
      expect(find.text(RecordDetailsScreen.deleteLabel), findsOneWidget);
    });

    testWidgets('remind chips toggle', (tester) async {
      final RecordRepositoryFake records = RecordRepositoryFake(
        records: [_rabies()],
      );
      await open(
        tester,
        pets: PetRepositoryFake(pets: [_bantay]),
        records: records,
      );
      await tester.scrollUntilVisible(find.text('1 day before'), 200);
      await tester.tap(find.text('1 day before'));
      await tester.pumpAndSettle();
      expect(records.records.single.remindD1, isTrue);
    });

    testWidgets('delete asks first, then goes back', (tester) async {
      final RecordRepositoryFake records = RecordRepositoryFake(
        records: [_rabies()],
      );
      final GoRouter router = await open(
        tester,
        pets: PetRepositoryFake(pets: [_bantay]),
        records: records,
      );
      final Finder delete = find.text(RecordDetailsScreen.deleteLabel);
      await tester.scrollUntilVisible(delete, 200);
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(find.text('Delete this record?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(records.records, isEmpty);
      expect(find.text('Record deleted.'), findsOneWidget);
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        AppPaths.home,
      );
    });

    testWidgets('Edit opens the form for this record', (tester) async {
      await open(
        tester,
        pets: PetRepositoryFake(pets: [_bantay]),
        records: RecordRepositoryFake(records: [_rabies()]),
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.byType(RecordFormScreen), findsOneWidget);
      expect(find.text('Edit record'), findsOneWidget);
    });

    testWidgets('memorial pet: banner, no Edit, Delete or reminders', (
      tester,
    ) async {
      await open(
        tester,
        pets: PetRepositoryFake(pets: [_bantay.copyWith(passedAway: true)]),
        records: RecordRepositoryFake(records: [_rabies()]),
      );
      expect(find.text('In loving memory of Bantay'), findsOneWidget);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('REMIND ME'), findsNothing);
      expect(find.text(RecordDetailsScreen.deleteLabel), findsNothing);
    });

    testWidgets('overdue and one-off cards', (tester) async {
      final RecordRepositoryFake records = RecordRepositoryFake(
        records: [_rabies(due: DateTime(2026, 11, 1))],
      );
      await open(
        tester,
        pets: PetRepositoryFake(pets: [_bantay]),
        records: records,
      );
      expect(find.text('OVERDUE'), findsOneWidget);

      records.replaceAll([_rabies().copyWith(nextDue: null)]);
      await tester.pumpAndSettle();
      expect(find.text('Given Oct 21, 2026'), findsOneWidget);
      expect(find.text('UP TO DATE'), findsNothing);
      expect(find.text('REMIND ME'), findsNothing);
    });

    testWidgets('a gone record says so', (tester) async {
      await open(
        tester,
        pets: PetRepositoryFake(pets: [_bantay]),
        records: RecordRepositoryFake(),
        recordId: 'gone',
      );
      expect(find.text(RecordDetailsScreen.goneMessage), findsOneWidget);
    });
  });
}
