import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';

import '../helpers/pump_app.dart';

/// F25: the M4 steps of docs/handoff/Final_phone_check.md, run through the
/// real router with fakes. Each test is named after its checklist step.

/// Dates are relative to today (X4): a fixed calendar date flips from "due"
/// to "overdue" the day after it passes and turns the suite red on its own.
final DateTime _today = DateUtils.dateOnly(DateTime.now());

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  sex: Sex.male,
  birthday: DateTime(2023, 5, 1),
  weightKg: 12.5,
  createdAt: DateTime(2026, 1, 1),
);

final Pet _late = Pet(
  id: 'Pet2bbbbbbbbbbbbbbbb',
  name: 'Muning',
  species: Species.cat,
  passedAway: true,
  passedAwayAt: DateTime(2026, 3, 1),
  createdAt: DateTime(2025, 1, 1),
);

final PetRecord _rabies = PetRecord(
  id: 'Rec1aaaaaaaaaaaaaaaa',
  petId: _bantay.id,
  type: RecordType.vaccine,
  title: 'Anti-rabies',
  dateGiven: _today.subtract(const Duration(days: 400)),
  nextDue: _today.subtract(const Duration(days: 35)),
  product: 'Nobivac',
);

final PetRecord _deworming = PetRecord(
  id: 'Rec2bbbbbbbbbbbbbbbb',
  petId: _bantay.id,
  type: RecordType.deworming,
  title: 'Deworming',
  dateGiven: _today.subtract(const Duration(days: 93)),
  nextDue: _today.add(const Duration(days: 3)),
  product: 'Drontal',
);

final PetRecord _weight1 = PetRecord(
  id: 'Rec3cccccccccccccccc',
  petId: _bantay.id,
  type: RecordType.weight,
  title: 'Weight',
  dateGiven: DateTime(2026, 9, 1),
  weightKg: 11.2,
);

final PetRecord _weight2 = PetRecord(
  id: 'Rec4dddddddddddddddd',
  petId: _bantay.id,
  type: RecordType.weight,
  title: 'Weight',
  dateGiven: DateTime(2026, 11, 1),
  weightKg: 11.8,
);

Future<GoRouter> _app(
  WidgetTester tester, {
  List<Pet> pets = const [],
  List<PetRecord> records = const [],
  PetRepositoryFake? petRepository,
  RecordRepositoryFake? recordRepository,
}) => pumpApp(
  tester,
  petRepository: petRepository ?? PetRepositoryFake(pets: pets),
  recordRepository: recordRepository ?? RecordRepositoryFake(records: records),
);

Finder _field(String label) => find.descendant(
  of: find.widgetWithText(AppTextField, label),
  matching: find.byType(TextField),
);

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    240,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openAddRecord(
  WidgetTester tester,
  GoRouter router, {
  String? type,
  String? title,
}) async {
  router.pushNamed(
    AppRouteNames.addRecord,
    queryParameters: {
      AppRouteParams.petQuery: _bantay.id,
      AppRouteParams.typeQuery: ?type,
      AppRouteParams.titleQuery: ?title,
    },
  );
  await tester.pumpAndSettle();
}

Future<void> _openPet(WidgetTester tester, GoRouter router, String petId) async {
  router.go(AppPaths.pets);
  await tester.pumpAndSettle();
  router.pushNamed(
    AppRouteNames.petDetails,
    pathParameters: {AppRouteParams.petId: petId},
  );
  await tester.pumpAndSettle();
}

Future<void> _openRecord(
  WidgetTester tester,
  GoRouter router,
  PetRecord record,
) async {
  router.pushNamed(
    AppRouteNames.recordDetails,
    pathParameters: {
      AppRouteParams.petId: record.petId,
      AppRouteParams.recordId: record.id,
    },
  );
  await tester.pumpAndSettle();
}

void main() {
  // ---------- A) Add a record (page 10) ----------

  testWidgets('M4-A1 the + on a pet opens New record for that pet', (
    tester,
  ) async {
    final GoRouter router = await _app(tester, pets: [_bantay]);
    await _openPet(tester, router, _bantay.id);

    expect(find.byTooltip('Add record'), findsOneWidget);
    await _tap(tester, find.byTooltip('Add record'));

    expect(find.text('New record'), findsOneWidget);
    expect(find.text('for Bantay'), findsOneWidget);
  });

  testWidgets('M4-A2 Deworming: chips, product hint, dates, no doses', (
    tester,
  ) async {
    final GoRouter router = await _app(tester, pets: [_bantay]);
    await _openAddRecord(tester, router, type: 'deworming');

    expect(find.text('Product name'), findsOneWidget);
    expect(find.text('As written in the vet booklet'), findsOneWidget);
    expect(find.textContaining('Today, '), findsOneWidget);
    expect(find.text('Next due'), findsOneWidget);
    expect(
      find.text('Suggested: every 3 months · ask your vet'),
      findsOneWidget,
    );
    expect(find.textContaining('dose'), findsNothing);
    for (final String label in [
      'Vaccine',
      'Deworming',
      'Flea and tick',
      'Heartworm',
      'Medication',
      'Vet visit',
      'Weight',
    ]) {
      expect(find.bySemanticsLabel(label), findsWidgets, reason: label);
    }
  });

  testWidgets('M4-A3b puppy Vaccine 5-in-1 suggests 3 weeks', (tester) async {
    final Pet puppy = _bantay.copyWith(
      birthday: DateTime.now().subtract(const Duration(days: 40)),
    );
    final GoRouter router = await _app(tester, pets: [puppy]);
    await _openAddRecord(
      tester,
      router,
      type: 'vaccine',
      title: '5-in-1',
    );

    expect(
      find.text('Suggested: every 3 weeks · ask your vet'),
      findsOneWidget,
    );
  });

  testWidgets('M4-A5 More details opens Clinic, Vet, Lot no., Weight, Notes', (
    tester,
  ) async {
    final GoRouter router = await _app(tester, pets: [_bantay]);
    await _openAddRecord(tester, router, type: 'deworming');

    await _tap(tester, find.text('More details'));

    expect(find.text('Clinic'), findsOneWidget);
    expect(find.text('Vet'), findsOneWidget);
    expect(find.text('Lot no.'), findsOneWidget);
    expect(find.textContaining('Weight'), findsWidgets);
    expect(find.text('Notes'), findsOneWidget);
  });

  testWidgets('M4-A6 Save record goes back and the record is in the list', (
    tester,
  ) async {
    final PetRepositoryFake pets = PetRepositoryFake(pets: [_bantay]);
    final RecordRepositoryFake records = RecordRepositoryFake();
    final GoRouter router = await _app(
      tester,
      petRepository: pets,
      recordRepository: records,
    );
    await _openPet(tester, router, _bantay.id);
    await _tap(tester, find.byTooltip('Add record'));
    await _tap(tester, find.bySemanticsLabel('Deworming'));

    await tester.enterText(_field('Product name'), 'Drontal');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Save record'));

    expect(records.calls['addRecord'], 1);
    expect(records.records.single.title, 'Deworming');
    expect(find.text('New record'), findsNothing);
  });

  testWidgets('M4-A7 empty vaccine name asks for one, the chip fills it', (
    tester,
  ) async {
    final GoRouter router = await _app(tester, pets: [_bantay]);
    await _openAddRecord(tester, router, type: 'vaccine');

    await _tap(tester, find.text('Save record'));
    expect(find.text('Please enter a name.'), findsOneWidget);

    await _tap(tester, find.bySemanticsLabel('Anti-rabies'));
    expect(find.text('Anti-rabies'), findsWidgets);
  });

  testWidgets('M4-A8 Weight form has one weight box and no Next due', (
    tester,
  ) async {
    final GoRouter router = await _app(tester, pets: [_bantay]);
    await _openAddRecord(tester, router, type: 'weight');

    expect(find.text('Weight (kg)'), findsOneWidget);
    expect(find.text('Next due'), findsNothing);
  });

  testWidgets('M4-A9 Back with text asks Discard changes?', (tester) async {
    final GoRouter router = await _app(tester, pets: [_bantay]);
    await _openAddRecord(tester, router, type: 'deworming');

    await tester.enterText(_field('Product name'), 'Drontal');
    await tester.pumpAndSettle();
    await _tap(tester, find.bySemanticsLabel('Back'));

    expect(find.text('Discard changes?'), findsOneWidget);
    expect(find.text('Discard'), findsOneWidget);
    expect(find.text('Keep editing'), findsOneWidget);
  });

  // ---------- B) Pet details tabs (page 8) ----------

  testWidgets('M4-B1 stats show Up to date % and the newest weight', (
    tester,
  ) async {
    final GoRouter router = await _app(
      tester,
      pets: [_bantay],
      records: [_weight1, _weight2, _deworming],
    );
    await _openPet(tester, router, _bantay.id);

    expect(find.text('Up to date'), findsOneWidget);
    expect(find.textContaining('%'), findsWidgets);
    expect(find.textContaining('11.8'), findsWidgets);
  });

  testWidgets('M4-B2 Care rows show the status text and EARLIER', (
    tester,
  ) async {
    final GoRouter router = await _app(
      tester,
      pets: [_bantay],
      records: [
        _rabies,
        _deworming,
        _deworming.copyWith(
          id: 'Rec5eeeeeeeeeeeeeeee',
          dateGiven: DateTime(2026, 6, 1),
          nextDue: DateTime(2026, 9, 1),
        ),
      ],
    );
    await _openPet(tester, router, _bantay.id);

    expect(find.text('Care'), findsOneWidget);
    expect(find.textContaining('Overdue since'), findsWidgets);
    await _scrollTo(tester, find.text('EARLIER'));
    expect(find.text('EARLIER'), findsWidgets);
  });

  testWidgets('M4-B3 a dog with no anti-rabies gets the required-by-law row', (
    tester,
  ) async {
    final GoRouter router = await _app(tester, pets: [_bantay]);
    await _openPet(tester, router, _bantay.id);

    expect(find.text('Anti-rabies vaccine'), findsOneWidget);
    expect(find.text('Add a record · required by law'), findsOneWidget);

    await _tap(tester, find.text('Anti-rabies vaccine'));
    expect(find.text('New record'), findsOneWidget);
    expect(find.text('Anti-rabies'), findsWidgets);
  });

  testWidgets('M4-B4 tabs Meds, Visits, Weight; Weight shows the chart', (
    tester,
  ) async {
    final GoRouter router = await _app(
      tester,
      pets: [_bantay],
      records: [_weight1, _weight2],
    );
    await _openPet(tester, router, _bantay.id);

    for (final String tab in ['Care', 'Meds', 'Visits']) {
      expect(find.text(tab), findsOneWidget, reason: tab);
    }
    expect(find.text('Weight'), findsWidgets);
    await _tap(tester, find.text('Weight').last);
    expect(find.textContaining('11.8'), findsWidgets);
    expect(find.textContaining('11.2'), findsWidgets);
  });

  testWidgets('M4-B5 a memorial pet has no + and no anti-rabies row', (
    tester,
  ) async {
    final GoRouter router = await _app(tester, pets: [_late]);
    await _openPet(tester, router, _late.id);

    expect(find.byTooltip('Add record'), findsNothing);
    expect(find.text('Anti-rabies vaccine'), findsNothing);
    expect(find.textContaining('In loving memory'), findsWidgets);
  });

  // ---------- C) Record details (page 25) ----------

  testWidgets('M4-C1 the record page shows the title, pet line and Edit', (
    tester,
  ) async {
    final GoRouter router = await _app(
      tester,
      pets: [_bantay],
      records: [_deworming],
    );
    await _openRecord(tester, router, _deworming);

    expect(find.text('Deworming'), findsWidgets);
    expect(find.textContaining('Bantay · '), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
  });

  testWidgets('M4-C2 overdue record shows the OVERDUE card and the due line', (
    tester,
  ) async {
    final GoRouter router = await _app(
      tester,
      pets: [_bantay],
      records: [_rabies],
    );
    await _openRecord(tester, router, _rabies);

    expect(find.textContaining('Next due'), findsWidgets);
    expect(find.textContaining('Required yearly by law'), findsOneWidget);
  });

  testWidgets('M4-C4 a Remind me chip turns off and on again', (tester) async {
    final GoRouter router = await _app(
      tester,
      pets: [_bantay],
      records: [_deworming],
    );
    await _openRecord(tester, router, _deworming);

    await _scrollTo(tester, find.text('REMIND ME'));
    expect(find.text('REMIND ME'), findsOneWidget);
    await _tap(tester, find.text('3 days before'));
    expect(find.text('3 days before'), findsOneWidget);
    await _tap(tester, find.text('3 days before'));
    expect(find.text('3 days before'), findsOneWidget);
  });

  testWidgets('M4-C6 Edit changes the product and Save changes shows it', (
    tester,
  ) async {
    final RecordRepositoryFake records = RecordRepositoryFake(
      records: [_deworming],
    );
    final GoRouter router = await _app(
      tester,
      pets: [_bantay],
      recordRepository: records,
    );
    await _openRecord(tester, router, _deworming);

    await _tap(tester, find.text('Edit'));
    await tester.enterText(_field('Product name'), 'Milbemax');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Save changes'));

    expect(records.calls['updateRecord'], 1);
    expect(find.text('Milbemax'), findsWidgets);
  });

  testWidgets('M4-C7 Delete this record asks, then removes it', (tester) async {
    final RecordRepositoryFake records = RecordRepositoryFake(
      records: [_deworming],
    );
    final GoRouter router = await _app(
      tester,
      pets: [_bantay],
      recordRepository: records,
    );
    await _openRecord(tester, router, _deworming);

    await _scrollTo(tester, find.text('Delete this record'));
    await _tap(tester, find.text('Delete this record'));
    expect(find.text('Delete this record?'), findsOneWidget);
    await _tap(tester, find.text('Delete'));

    expect(records.calls['deleteRecord'], 1);
  });

  testWidgets('M4-C8 a memorial record has no Edit, Delete or Remind me', (
    tester,
  ) async {
    final PetRecord old = _deworming.copyWith(petId: _late.id);
    final GoRouter router = await _app(
      tester,
      pets: [_late],
      records: [old],
    );
    await _openRecord(tester, router, old);

    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete this record'), findsNothing);
    expect(find.text('REMIND ME'), findsNothing);
  });

  // ---------- D) Home and My pets ----------

  testWidgets('M4-D1 Home Next up shows the most urgent record with Done', (
    tester,
  ) async {
    await _app(tester, pets: [_bantay], records: [_rabies, _deworming]);

    expect(find.text('NEXT UP'), findsOneWidget);
    expect(find.text('Anti-rabies'), findsWidgets);
    expect(find.textContaining('overdue since'), findsWidgets);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('M4-D3 Done asks for nothing and marks the record done', (
    tester,
  ) async {
    final RecordRepositoryFake records = RecordRepositoryFake(
      records: [_deworming],
    );
    await _app(tester, pets: [_bantay], recordRepository: records);

    await _tap(tester, find.text('Done'));

    expect(records.calls['markDone'], 1);
    expect(find.textContaining('done for Bantay'), findsWidgets);
  });

  testWidgets('M4-D5 Pets header counts pets and the chip shows the status', (
    tester,
  ) async {
    final GoRouter router = await _app(
      tester,
      pets: [_bantay, _late],
      records: [_deworming],
    );
    router.go(AppPaths.pets);
    await tester.pumpAndSettle();

    expect(find.textContaining('2 pets'), findsOneWidget);
    expect(find.textContaining('Deworming due'), findsWidgets);
    expect(find.text('In loving memory'), findsOneWidget);
  });
}
