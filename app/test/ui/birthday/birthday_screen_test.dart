import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/birthday/birthday_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/ui/birthday/birthday_screen.dart';
import 'package:furkeeper/ui/birthday/widgets/confetti.dart';
import 'package:furkeeper/ui/pets/pet_details_screen.dart';

import '../../helpers/pump_app.dart';

// Pinned clock, far from the real today.
final DateTime _now = DateTime(2033, 6, 15, 9);

final Pet _mochi = Pet(
  id: 'p1',
  name: 'Mochi',
  species: Species.dog,
  birthday: DateTime(2030, 6, 15),
  createdAt: DateTime(2030, 7, 1),
);

PetRecord _rec(
  String id,
  RecordType type,
  DateTime given, {
  double? kg,
  DateTime? due,
}) => PetRecord(
  id: id,
  petId: 'p1',
  type: type,
  title: type == RecordType.vaccine ? 'Anti-rabies' : type.label,
  dateGiven: given,
  weightKg: kg,
  nextDue: due,
);

final List<PetRecord> _full = [
  _rec('v1', RecordType.vaccine, DateTime(2031, 7, 1)),
  _rec(
    'v2',
    RecordType.vaccine,
    DateTime(2032, 7, 1),
    due: DateTime(2033, 7, 1),
  ),
  _rec('w1', RecordType.weight, DateTime(2032, 6, 10), kg: 10.3),
  _rec('w2', RecordType.weight, DateTime(2033, 6, 14), kg: 11.5),
];

/// The app on Home (cards already seen), then the celebration of the pet
/// (the reminder-tap path).
Future<GoRouter> _open(
  WidgetTester tester, {
  List<PetRecord>? records,
  Pet? pet,
  bool settle = true,
}) async {
  final GoRouter router = await pumpApp(
    tester,
    petRepository: PetRepositoryFake(pets: [pet ?? _mochi]),
    recordRepository: RecordRepositoryFake(records: records ?? _full),
    birthdayRepository: BirthdayRepositoryFake(seenAll: true),
    clock: () => _now,
  );
  router.pushNamed(
    AppRouteNames.petBirthday,
    pathParameters: {AppRouteParams.petId: (pet ?? _mochi).id},
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump();
  }
  return router;
}

void main() {
  testWidgets('card: title, vaccine count, weight change, next vaccine', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('Mochi turns 3 today 🎉'), findsOneWidget);
    expect(find.text('Vaccines so far: 2'), findsOneWidget);
    expect(find.text('Since last birthday: +1.2 kg'), findsOneWidget);
    expect(
      find.text('Next vaccine due: Anti-rabies · Jul 1, 2033'),
      findsOneWidget,
    );
    expect(find.text('View Mochi'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
  });

  testWidgets('weight row hides without weights; "No vaccine due yet"', (
    tester,
  ) async {
    await _open(
      tester,
      records: [_rec('v1', RecordType.vaccine, DateTime(2031, 7, 1))],
    );
    expect(find.text('Vaccines so far: 1'), findsOneWidget);
    expect(find.textContaining('Since last birthday'), findsNothing);
    expect(find.text(BirthdayScreen.noVaccineDue), findsOneWidget);
  });

  testWidgets('monthly card: N months, since last month, neutral "was due"', (
    tester,
  ) async {
    await _open(
      tester,
      pet: _mochi.copyWith(birthday: DateTime(2033, 1, 15)),
      records: [
        _rec(
          'v1',
          RecordType.vaccine,
          DateTime(2033, 3, 1),
          due: DateTime(2033, 6, 1),
        ),
        _rec('w1', RecordType.weight, DateTime(2033, 5, 14), kg: 2.1),
        _rec('w2', RecordType.weight, DateTime(2033, 6, 15), kg: 2.6),
      ],
    );
    expect(find.text('🎉 Mochi is 5 months old today!'), findsOneWidget);
    expect(find.text('Vaccines so far: 1'), findsOneWidget);
    expect(find.text('Since last month: +0.5 kg'), findsOneWidget);
    expect(find.textContaining('Since last birthday'), findsNothing);
    expect(
      find.text('Next vaccine due: Anti-rabies · was due Jun 1, 2033'),
      findsOneWidget,
    );
    expect(find.text('View Mochi'), findsOneWidget);
  });

  testWidgets('"1 month" is singular; "Since last month" hides with no '
      'weights', (tester) async {
    await _open(
      tester,
      pet: _mochi.copyWith(birthday: DateTime(2033, 5, 15)),
      records: const [],
    );
    expect(find.text('🎉 Mochi is 1 month old today!'), findsOneWidget);
    expect(find.textContaining('Since last'), findsNothing);
    expect(find.text(BirthdayScreen.noVaccineDue), findsOneWidget);
  });

  testWidgets('confetti plays about 2 s, then is gone', (tester) async {
    await _open(tester, settle: false);
    expect(find.byKey(Confetti.paintKey), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byKey(Confetti.paintKey), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(find.byKey(Confetti.paintKey), findsNothing);
  });

  testWidgets('a tap anywhere skips the confetti', (tester) async {
    await _open(tester, settle: false);
    await tester.tapAt(const Offset(20, 20));
    await tester.pump();
    expect(find.byKey(Confetti.paintKey), findsNothing);
    expect(find.text('Mochi turns 3 today 🎉'), findsOneWidget);
  });

  testWidgets('reduce motion on: no animation, just the card', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _open(tester, settle: false);
    expect(find.byKey(Confetti.paintKey), findsNothing);
    expect(find.text('Mochi turns 3 today 🎉'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  for (final Size size in const [Size(360, 640), Size(393, 852)]) {
    testWidgets('200% text at ${size.width.toInt()}x${size.height.toInt()}: '
        'no overflow', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(tester, pet: _mochi.copyWith(name: 'Princess Buttercup'));
      expect(tester.takeException(), isNull);
      expect(find.byType(BirthdayCard), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Close'), 100);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('TalkBack reads the card (confetti hidden)', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await _open(tester);
    expect(
      tester.getSemantics(find.text('Mochi turns 3 today 🎉')),
      isSemantics(isHeader: true),
    );
    expect(find.bySemanticsLabel('Vaccines so far: 2'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Since last birthday: +1.2 kg'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Next vaccine due: Anti-rabies · Jul 1, 2033'),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(find.text('View Mochi')),
      isSemantics(isButton: true, hasTapAction: true, label: 'View Mochi'),
    );
    handle.dispose();
  });

  testWidgets('View <Name> opens Pet details', (tester) async {
    await _open(tester);
    await tester.tap(find.text('View Mochi'));
    await tester.pumpAndSettle();
    expect(find.byType(BirthdayScreen), findsNothing);
    expect(find.byType(PetDetailsScreen), findsOneWidget);
  });

  testWidgets('not the birthday today (an old reminder): Pet details', (
    tester,
  ) async {
    await _open(tester, pet: _mochi.copyWith(birthday: DateTime(2030, 6, 1)));
    expect(find.byType(BirthdayCard), findsNothing);
    expect(find.byType(PetDetailsScreen), findsOneWidget);
  });
}
