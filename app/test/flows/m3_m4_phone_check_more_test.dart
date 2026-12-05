import 'dart:convert';
import 'dart:io';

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

import '../helpers/pump_app.dart';

/// FB-W6-4: four steps that used to need a real phone, now run through the
/// real router with fakes (same style as the M3/M4 flow tests).
///
/// - M4 C3  tap a record photo → full-screen viewer → Close
/// - M4 D3b the 5 s Undo after Done, and what happens when the 5 s run out
/// - M3 B3  a memorial pet's ⋮ menu holds only Remove from memorial + Delete
/// - M3 A2  the 10 s Undo after deleting a pet, and the delete after the count
///
/// Dates are relative to today (X4): a fixed date flips "due" to "overdue"
/// the day after it passes and turns the suite red on its own.

final DateTime _today = DateUtils.dateOnly(DateTime.now());

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  birthday: DateTime(2023, 5, 1),
  weightKg: 12.5,
  createdAt: DateTime(2026, 1, 1),
);

/// Passed away: its ⋮ menu is the memorial one (BR-10).
final Pet _mingming = Pet(
  id: 'Pet2bbbbbbbbbbbbbbbb',
  name: 'Mingming',
  species: Species.cat,
  passedAway: true,
  passedAwayAt: _today.subtract(const Duration(days: 40)),
  createdAt: DateTime(2025, 1, 1),
);

/// Due today, so Home has a care item with a Done button.
final PetRecord _deworming = PetRecord(
  id: 'Rec2bbbbbbbbbbbbbbbb',
  petId: _bantay.id,
  type: RecordType.deworming,
  title: 'Deworming',
  dateGiven: _today.subtract(const Duration(days: 90)),
  nextDue: _today,
  product: 'Drontal',
);

/// A record whose photos are one real file, so the viewer can decode it.
class _PhotoRecords extends RecordRepositoryFake {
  _PhotoRecords(List<PetRecord> records, this.photo) : super(records: records);

  final File photo;

  @override
  Future<List<File>> photosFor(String petId, String recordId) async => [photo];
}

/// 1x1 transparent PNG.
const String _png1x1 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8'
    'z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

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

Future<void> _openPet(WidgetTester tester, GoRouter router, Pet pet) async {
  router.go(AppPaths.pets);
  await tester.pumpAndSettle();
  router.pushNamed(
    AppRouteNames.petDetails,
    pathParameters: {AppRouteParams.petId: pet.id},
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
  testWidgets('M4-C3 a record photo opens full screen and Close returns', (
    tester,
  ) async {
    final Directory dir = Directory.systemTemp.createTempSync('fk_flow_photo');
    addTearDown(() => dir.deleteSync(recursive: true));
    final File photo = File('${dir.path}/vet-card.png')
      ..writeAsBytesSync(base64Decode(_png1x1));

    final GoRouter router = await _app(
      tester,
      pets: [_bantay],
      recordRepository: _PhotoRecords([_deworming], photo),
    );
    await _openRecord(tester, router, _deworming);

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pump();
    final Finder thumb = find.bySemanticsLabel('Photo 1, open');
    expect(thumb, findsOneWidget);
    expect(find.byType(Dialog), findsNothing);

    await tester.tap(thumb);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(Dialog), findsNothing);
    handle.dispose();
  });

  testWidgets('M4-D3b Undo within 5 s puts the care task back', (tester) async {
    final RecordRepositoryFake records = RecordRepositoryFake(
      records: [_deworming],
    );
    await _app(tester, pets: [_bantay], recordRepository: records);

    await tester.tap(find.text('Done'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(records.calls['markDone'], 1);
    expect(find.textContaining('Deworming done for Bantay'), findsWidgets);
    expect(find.textContaining('Undo ('), findsOneWidget);

    await tester.tap(find.textContaining('Undo ('));
    await tester.pump();
    // Long enough for the snackbar's exit animation.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    expect(records.calls['undoMarkDone'], 1);
    expect(find.textContaining('Undo ('), findsNothing);
    // The task is due again, so Home still offers Done for it.
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('M4-D3b after 5 s the Undo is gone and the Done stands', (
    tester,
  ) async {
    final RecordRepositoryFake records = RecordRepositoryFake(
      records: [_deworming],
    );
    await _app(tester, pets: [_bantay], recordRepository: records);

    await tester.tap(find.text('Done'));
    await tester.pump();
    // Let the snackbar finish entering: its 5 s dismiss timer starts then.
    await tester.pump(const Duration(milliseconds: 400));
    expect(records.calls['markDone'], 1);

    // HomeViewModel.undoWindow is 5 s.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.textContaining('Undo ('), findsNothing);
    expect(records.calls['undoMarkDone'], isNull);
  });

  testWidgets(
    'M3-B3 a memorial pet offers only Remove from memorial + Delete',
    (tester) async {
      final GoRouter router = await _app(tester, pets: [_mingming]);
      await _openPet(tester, router, _mingming);

      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();

      expect(find.text('Remove from memorial'), findsOneWidget);
      expect(find.text('Delete pet'), findsOneWidget);
      expect(find.text('Edit pet'), findsNothing);
      expect(find.text('Move to memorial'), findsNothing);
    },
  );

  testWidgets('M3-A2 deleting a pet shows Undo (10) and Undo brings it back', (
    tester,
  ) async {
    final PetRepositoryFake pets = PetRepositoryFake(pets: [_bantay]);
    final GoRouter router = await _app(tester, petRepository: pets);
    await _openPet(tester, router, _bantay);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete pet'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Bantay?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Bantay deleted.'), findsWidgets);
    expect(find.textContaining('Undo (10)'), findsOneWidget);

    await tester.tap(find.textContaining('Undo (10)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(pets.calls['deletePet'], isNull);
    expect(find.text('Bantay'), findsWidgets);
  });

  testWidgets('M3-A2 after 10 s the pet is really deleted', (tester) async {
    final PetRepositoryFake pets = PetRepositoryFake(pets: [_bantay]);
    final GoRouter router = await _app(tester, petRepository: pets);
    await _openPet(tester, router, _bantay);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete pet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Undo (10)'), findsOneWidget);

    // Past the 10 s window: the queue deletes for real.
    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 500));

    expect(pets.calls['deletePet'], 1);
    expect(pets.pets, isEmpty);
    expect(find.text('Bantay'), findsNothing);
  });
}
