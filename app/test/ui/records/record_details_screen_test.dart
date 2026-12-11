import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/ui/records/record_details_screen.dart';
import 'package:furkeeper/ui/records/record_form_screen.dart';
import 'package:furkeeper/utils/care_status.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/signed_in_account.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  createdAt: DateTime(2026, 1, 1),
);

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
  group('screen', () {
    Future<GoRouter> open(
      WidgetTester tester, {
      required PetRepositoryFake pets,
      required RecordRepositoryFake records,
      String? recordId,
    }) async {
      // Share with vet (24) reads the signed-in owner's profile.
      final account = signedInAccount();
      final GoRouter router = await pumpApp(
        tester,
        petRepository: pets,
        recordRepository: records,
        authRepository: account.auth,
        userRepository: account.users,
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

    testWidgets('Share with my vet opens Share with vet (24) for this pet', (
      tester,
    ) async {
      final GoRouter router = await open(
        tester,
        pets: PetRepositoryFake(pets: [_bantay]),
        records: RecordRepositoryFake(records: [_rabies()]),
      );
      final Finder share = find.text(RecordDetailsScreen.shareLabel);
      // Scroll past the open-record "Mark as done" button to the bottom.
      await tester.scrollUntilVisible(
        find.text(RecordDetailsScreen.deleteLabel),
        200,
      );
      await tester.ensureVisible(share);
      await tester.pumpAndSettle();
      await tester.tap(share);
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/records/${_bantay.id}/${_rabies().id}/share',
      );
    });

    testWidgets('M12: a guide suggestion never shows a "given" date', (
      tester,
    ) async {
      await open(
        tester,
        pets: PetRepositoryFake(pets: [_bantay]),
        records: RecordRepositoryFake(
          records: [
            PetRecord(
              id: _rabies().id,
              petId: _bantay.id,
              type: RecordType.vaccine,
              title: 'Anti-rabies',
              dateGiven: DateTime(2026, 11, 27),
              nextDue: DateTime(2027, 2, 27),
              suggested: true,
            ),
          ],
        ),
      );
      expect(find.text('Next due Feb 27, 2027'), findsOneWidget);
      expect(find.text(suggestedText), findsWidgets);
      expect(find.textContaining('Given'), findsNothing);
      expect(find.text('Date given'), findsNothing);
    });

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
      await tester.scrollUntilVisible(
        find.text(RecordDetailsScreen.shareLabel),
        200,
      );
      expect(find.text(RecordDetailsScreen.shareLabel), findsOneWidget);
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
      await tester.ensureVisible(delete);
      await tester.pumpAndSettle();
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
