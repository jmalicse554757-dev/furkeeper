import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/pets/pet_details_screen.dart';
import 'package:furkeeper/ui/records/record_details_screen.dart';
import 'package:furkeeper/ui/records/record_form_screen.dart';
import 'package:furkeeper/ui/records/widgets/weight_chart.dart';

import '../../helpers/pump_app.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  weightKg: 12,
  createdAt: DateTime(2026, 1, 1),
);

PetRecord _r(
  String id, {
  RecordType type = RecordType.deworming,
  String? title,
  required DateTime given,
  DateTime? due,
  double? kg,
}) => PetRecord(
  id: id,
  petId: _bantay.id,
  type: type,
  title: title ?? type.label,
  dateGiven: given,
  nextDue: due,
  weightKg: kg,
);

/// Like the prototype: heartworm overdue, deworming due soon, two vaccines
/// up to date, plus older and other-tab records.
List<PetRecord> _sample(DateTime today) => [
  _r(
    'hw',
    type: RecordType.heartworm,
    title: 'Heartworm prevention',
    given: today.subtract(const Duration(days: 60)),
    due: today.subtract(const Duration(days: 28)),
  ),
  _r(
    'dw',
    given: today.subtract(const Duration(days: 80)),
    due: today.add(const Duration(days: 4)),
  ),
  _r(
    'dw-old',
    given: today.subtract(const Duration(days: 170)),
    due: today.subtract(const Duration(days: 80)),
  ),
  _r(
    'rab',
    type: RecordType.vaccine,
    title: 'Anti-rabies vaccine',
    given: today.subtract(const Duration(days: 90)),
    due: today.add(const Duration(days: 270)),
  ),
  _r(
    '5in1',
    type: RecordType.vaccine,
    title: '5-in-1 vaccine',
    given: today.subtract(const Duration(days: 80)),
    due: today.add(const Duration(days: 285)),
  ),
  _r(
    'med',
    type: RecordType.medication,
    title: 'Amoxicillin',
    given: today.subtract(const Duration(days: 3)),
  ),
  _r(
    'visit',
    type: RecordType.vetVisit,
    title: 'Checkup',
    given: today.subtract(const Duration(days: 10)),
    kg: 13.1,
  ),
  _r(
    'w1',
    type: RecordType.weight,
    given: today.subtract(const Duration(days: 100)),
    kg: 12.4,
  ),
];

void main() {
  group('screen', () {
    Future<GoRouter> open(
      WidgetTester tester, {
      Pet? pet,
      required RecordRepositoryFake records,
    }) async {
      final GoRouter router = await pumpApp(
        tester,
        petRepository: PetRepositoryFake(pets: [pet ?? _bantay]),
        recordRepository: records,
      );
      router.goNamed(
        AppRouteNames.petDetails,
        pathParameters: {AppRouteParams.petId: _bantay.id},
      );
      await tester.pumpAndSettle();
      return router;
    }

    Finder tab(String label) =>
        find.descendant(of: find.byType(TabBar), matching: find.text(label));

    DateTime today() {
      final DateTime n = DateTime.now();
      return DateTime(n.year, n.month, n.day);
    }

    testWidgets('page 8: Care rows with colored lines, % and FAB', (
      tester,
    ) async {
      // The prototype's phone width (390 pt); taller since the Care chips
      // (Dec 9) push the last row down.
      tester.view
        ..physicalSize = const Size(1170, 3000)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await open(
        tester,
        records: RecordRepositoryFake(records: _sample(today())),
      );
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('13.1 kg'), findsOneWidget); // newest weight entry
      expect(find.text('Heartworm prevention'), findsOneWidget);
      expect(find.textContaining('Overdue since'), findsOneWidget);
      expect(find.textContaining('Due '), findsWidgets);
      expect(find.text('Anti-rabies vaccine'), findsOneWidget);
      expect(find.textContaining('Next '), findsNWidgets(2));
      expect(find.byTooltip(PetDetailsScreen.addRecordLabel), findsOneWidget);
    });

    testWidgets('a row opens Record details', (tester) async {
      await open(
        tester,
        records: RecordRepositoryFake(records: _sample(today())),
      );
      await tester.tap(find.text('Heartworm prevention'));
      await tester.pumpAndSettle();
      expect(find.byType(RecordDetailsScreen), findsOneWidget);
      expect(find.text('OVERDUE'), findsOneWidget);
    });

    testWidgets('Weight tab: chart and entries', (tester) async {
      await open(
        tester,
        records: RecordRepositoryFake(records: _sample(today())),
      );
      await tester.tap(tab('Weight'));
      await tester.pumpAndSettle();
      expect(find.byType(WeightChart), findsOneWidget);
      expect(find.text('12.4 kg'), findsWidgets);
    });

    testWidgets('FAB on Meds opens Add record as Medication', (tester) async {
      await open(tester, records: RecordRepositoryFake());
      await tester.tap(tab('Meds'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(PetDetailsScreen.addRecordLabel));
      await tester.pumpAndSettle();
      expect(find.byType(RecordFormScreen), findsOneWidget);
      expect(find.text('Medicine name'), findsOneWidget);
    });

    testWidgets('BR-15 row opens Add record with Anti-rabies filled', (
      tester,
    ) async {
      await open(tester, records: RecordRepositoryFake());
      await tester.tap(find.text('Anti-rabies vaccine'));
      await tester.pumpAndSettle();
      final TextField title = tester.widget<TextField>(
        find.descendant(
          of: find.widgetWithText(AppTextField, 'Vaccine'),
          matching: find.byType(TextField),
        ),
      );
      expect(title.controller!.text, 'Anti-rabies');
    });

    testWidgets('memorial: no FAB, no BR-15 row', (tester) async {
      await open(
        tester,
        pet: _bantay.copyWith(passedAway: true),
        records: RecordRepositoryFake(),
      );
      expect(find.byTooltip(PetDetailsScreen.addRecordLabel), findsNothing);
      expect(find.text('Anti-rabies vaccine'), findsNothing);
    });
  });
}
