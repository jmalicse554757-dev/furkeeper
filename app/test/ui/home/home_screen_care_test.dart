import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/ui/records/record_details_screen.dart';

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
