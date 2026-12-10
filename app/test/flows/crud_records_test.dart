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
import 'package:furkeeper/ui/records/record_details_screen.dart';
import 'package:furkeeper/ui/records/record_form_viewmodel.dart';

import '../helpers/pump_app.dart';

/// CRUD audit (prof grades CRUD on Dec 14): every Create / Read / Update /
/// Delete path for a record, end to end through the real router with fakes.
/// Create covers each of the 7 record types.

final DateTime _today = DateUtils.dateOnly(DateTime.now());

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  birthday: DateTime(2023, 5, 1),
  createdAt: DateTime(2026, 1, 1),
);

final PetRecord _overdueRabies = PetRecord(
  id: 'Rec1aaaaaaaaaaaaaaaa',
  petId: _bantay.id,
  type: RecordType.vaccine,
  title: 'Anti-rabies',
  dateGiven: _today.subtract(const Duration(days: 400)),
  nextDue: _today.subtract(const Duration(days: 35)),
  product: 'Nobivac',
);

/// Each addable type: its title field label (null = no title field) and the
/// title to type.
const List<({RecordType type, String? titleLabel, String? title})> _types = [
  (type: RecordType.vaccine, titleLabel: 'Vaccine', title: 'Anti-rabies'),
  (type: RecordType.deworming, titleLabel: null, title: null),
  (type: RecordType.fleaTick, titleLabel: null, title: null),
  (type: RecordType.heartworm, titleLabel: null, title: null),
  (
    type: RecordType.medication,
    titleLabel: 'Medicine name',
    title: 'Amoxicillin',
  ),
  (type: RecordType.vetVisit, titleLabel: 'Reason for visit', title: 'Checkup'),
  (type: RecordType.weight, titleLabel: null, title: null),
];

Future<GoRouter> _app(
  WidgetTester tester, {
  List<PetRecord> records = const [],
  RecordRepositoryFake? recordRepository,
}) async {
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return pumpApp(
    tester,
    petRepository: PetRepositoryFake(pets: [_bantay]),
    recordRepository:
        recordRepository ?? RecordRepositoryFake(records: records),
  );
}

Finder _field(String label) => find.descendant(
  of: find.widgetWithText(AppTextField, label),
  matching: find.byType(TextField),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openAddRecord(
  WidgetTester tester,
  GoRouter router,
  String wire,
) async {
  router.pushNamed(
    AppRouteNames.addRecord,
    queryParameters: {
      AppRouteParams.petQuery: _bantay.id,
      AppRouteParams.typeQuery: wire,
    },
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
  // ---------- Create: each of the 7 types ----------

  for (final entry in _types) {
    testWidgets('C: add a ${entry.type.label} record', (tester) async {
      final RecordRepositoryFake records = RecordRepositoryFake();
      final GoRouter router = await _app(tester, recordRepository: records);
      await _openAddRecord(tester, router, entry.type.wire);

      if (entry.titleLabel != null) {
        await tester.enterText(_field(entry.titleLabel!), entry.title!);
      }
      if (entry.type == RecordType.weight) {
        await tester.enterText(_field('Weight (kg)'), '12.5');
      }
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Save record'));

      expect(records.calls['addRecord'], 1);
      expect(records.records.single.type, entry.type);
      expect(find.text(RecordFormViewModel.savedMessage), findsOneWidget);
    });
  }

  testWidgets('C: add a record offline shows the pending-sync note', (
    tester,
  ) async {
    final RecordRepositoryFake records = RecordRepositoryFake()
      ..pendingSync = true;
    final GoRouter router = await _app(tester, recordRepository: records);
    await _openAddRecord(tester, router, RecordType.deworming.wire);

    await _tap(tester, find.text('Save record'));

    expect(records.records, hasLength(1));
    expect(find.text(RecordFormViewModel.pendingSyncMessage), findsOneWidget);
    expect(find.text(RecordFormViewModel.savedMessage), findsNothing);
  });

  // ---------- Read ----------

  testWidgets('R: Record details shows the title and the pet line', (
    tester,
  ) async {
    final GoRouter router = await _app(tester, records: [_overdueRabies]);
    await _openRecord(tester, router, _overdueRabies);

    expect(find.text('Anti-rabies'), findsWidgets);
    expect(find.textContaining('Bantay'), findsWidgets);
    expect(find.text('Nobivac'), findsWidgets);
  });

  // ---------- Update ----------

  testWidgets('U: Edit a record changes the product and says "Record saved."', (
    tester,
  ) async {
    final RecordRepositoryFake records = RecordRepositoryFake(
      records: [_overdueRabies],
    );
    final GoRouter router = await _app(tester, recordRepository: records);
    await _openRecord(tester, router, _overdueRabies);

    await _tap(tester, find.text('Edit'));
    await tester.enterText(_field('Product name'), 'Rabisin');
    await _tap(tester, find.text('Save changes'));

    expect(records.calls['updateRecord'], 1);
    expect(records.records.single.product, 'Rabisin');
    expect(find.text(RecordFormViewModel.savedMessage), findsOneWidget);
  });

  // ---------- Mark done + Undo (G1) ----------

  testWidgets('U: Mark as done adds the next record; Undo reverses it', (
    tester,
  ) async {
    final RecordRepositoryFake records = RecordRepositoryFake(
      records: [_overdueRabies],
    );
    final GoRouter router = await _app(tester, recordRepository: records);
    await _openRecord(tester, router, _overdueRabies);

    await _tap(tester, find.text(RecordDetailsScreen.markDoneLabel));
    await tester.pump(const Duration(milliseconds: 400));

    expect(records.calls['markDone'], 1);
    expect(records.records, hasLength(2)); // old (done) + the next one
    expect(find.textContaining('Anti-rabies done for Bantay.'), findsOneWidget);

    await tester.tap(find.textContaining('Undo ('));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(records.calls['undoMarkDone'], 1);
    expect(records.records, hasLength(1));
  });

  testWidgets('U: a memorial pet shows no Mark as done', (tester) async {
    final Pet gone = _bantay.copyWith(
      passedAway: true,
      passedAwayAt: DateTime(2026, 3, 1),
    );
    final GoRouter router = await pumpApp(
      tester,
      petRepository: PetRepositoryFake(pets: [gone]),
      recordRepository: RecordRepositoryFake(records: [_overdueRabies]),
    );
    await _openRecord(tester, router, _overdueRabies);

    expect(find.text(RecordDetailsScreen.markDoneLabel), findsNothing);
  });

  // ---------- Delete ----------

  testWidgets('D: Delete this record (confirm) removes it', (tester) async {
    final RecordRepositoryFake records = RecordRepositoryFake(
      records: [_overdueRabies],
    );
    final GoRouter router = await _app(tester, recordRepository: records);
    await _openRecord(tester, router, _overdueRabies);

    await _tap(tester, find.text(RecordDetailsScreen.deleteLabel));
    expect(find.text('Delete this record?'), findsOneWidget);
    await _tap(tester, find.widgetWithText(TextButton, 'Delete'));

    expect(records.calls['deleteRecord'], 1);
    expect(records.records, isEmpty);
    expect(find.text('Record deleted.'), findsOneWidget);
  });
}
