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
import 'package:furkeeper/ui/records/add_record_screen.dart';
import 'package:furkeeper/ui/records/widgets/record_tab_view.dart';

import '../../helpers/pump_app.dart';

final Pet _bantay = Pet(
  id: 'p1',
  name: 'Bantay',
  species: Species.dog,
  createdAt: DateTime(2026, 1, 1),
);

// Dates relative to today: filtering doesn't depend on the date.
PetRecord _r(String id, RecordType type, String title) {
  final DateTime n = DateTime.now();
  return PetRecord(
    id: id,
    petId: 'p1',
    type: type,
    title: title,
    dateGiven: DateTime(n.year, n.month, n.day - 30),
    nextDue: DateTime(n.year, n.month, n.day + 60),
  );
}

final List<PetRecord> _records = [
  _r('v1', RecordType.vaccine, '5-in-1 vaccine'),
  _r('f1', RecordType.fleaTick, 'Flea and tick'),
  _r('h1', RecordType.heartworm, 'Heartworm prevention'),
];

Future<GoRouter> _open(
  WidgetTester tester, {
  List<PetRecord>? records,
  Pet? pet,
  bool tall = true,
}) async {
  if (tall) {
    // The Care list sits under a tall header: keep it on screen.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }
  final GoRouter router = await pumpApp(
    tester,
    petRepository: PetRepositoryFake(pets: [pet ?? _bantay]),
    recordRepository: RecordRepositoryFake(records: records ?? _records),
  );
  router.go(AppPaths.pets);
  await tester.pumpAndSettle();
  router.goNamed(
    AppRouteNames.petDetails,
    pathParameters: {AppRouteParams.petId: 'p1'},
  );
  await tester.pumpAndSettle();
  return router;
}

Finder _chip(String label) => find.descendant(
  of: find.byType(CareFilterChips),
  matching: find.text(label),
);

Future<void> _pick(WidgetTester tester, String label) async {
  await tester.tap(_chip(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('chips filter the Care tab; flea/tick + heartworm under All '
      'only', (tester) async {
    await _open(tester);
    expect(_chip('All'), findsOneWidget);
    expect(_chip('Vaccines'), findsOneWidget);
    expect(_chip('Deworming'), findsOneWidget);
    expect(find.text('5-in-1 vaccine'), findsOneWidget);
    expect(find.text('Flea and tick'), findsOneWidget);
    expect(find.text('Heartworm prevention'), findsOneWidget);

    await _pick(tester, 'Vaccines');
    expect(find.text('5-in-1 vaccine'), findsOneWidget);
    expect(find.text('Flea and tick'), findsNothing);
    expect(find.text('Heartworm prevention'), findsNothing);
    // The BR-15 prompt is a vaccine: it stays under Vaccines.
    expect(find.text(RecordTabView.rabiesTitle), findsOneWidget);

    await _pick(tester, 'Deworming');
    expect(find.text('5-in-1 vaccine'), findsNothing);
    expect(find.text(RecordTabView.rabiesTitle), findsNothing);
    expect(find.text('No deworming records yet'), findsOneWidget);
  });

  testWidgets('empty filter: Add opens the form with that type', (
    tester,
  ) async {
    await _open(tester, records: const []);
    await _pick(tester, 'Deworming');
    expect(find.text('No deworming records yet'), findsOneWidget);
    await tester.tap(find.text('Add deworming'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<AddRecordScreen>(find.byType(AddRecordScreen)).initialType,
      RecordType.deworming,
    );
  });

  testWidgets('Vaccines empty state + FAB follow the chip', (tester) async {
    await _open(tester, records: [_records[1]]);
    await _pick(tester, 'Vaccines');
    expect(find.text('No vaccine records yet'), findsOneWidget);
    await tester.tap(find.byTooltip('Add record'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<AddRecordScreen>(find.byType(AddRecordScreen)).initialType,
      RecordType.vaccine,
    );
  });

  testWidgets('memorial: empty filter has no Add button', (tester) async {
    await _open(
      tester,
      records: const [],
      pet: _bantay.copyWith(passedAway: true),
    );
    await _pick(tester, 'Vaccines');
    expect(find.text('No vaccine records yet'), findsOneWidget);
    expect(find.text('Add vaccine'), findsNothing);
  });

  testWidgets('the filter resets when leaving the screen', (tester) async {
    final GoRouter router = await _open(tester);
    await _pick(tester, 'Vaccines');
    expect(find.text('Flea and tick'), findsNothing);
    router.go(AppPaths.pets);
    await tester.pumpAndSettle();
    router.goNamed(
      AppRouteNames.petDetails,
      pathParameters: {AppRouteParams.petId: 'p1'},
    );
    await tester.pumpAndSettle();
    expect(find.text('Flea and tick'), findsOneWidget);
  });

  testWidgets('TalkBack reads the selected chip as selected', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await _open(tester);
    expect(
      tester.getSemantics(find.bySemanticsLabel('All')),
      isSemantics(
        label: 'All',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
      ),
    );
    await _pick(tester, 'Vaccines');
    expect(
      tester.getSemantics(find.bySemanticsLabel('Vaccines')),
      isSemantics(
        label: 'Vaccines',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
        isInMutuallyExclusiveGroup: true,
        hasTapAction: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('48 dp chips; 200% text at 360x640: one line, no overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, records: const [], tall: false);
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(NestedScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    final double allY = tester.getCenter(_chip('All')).dy;
    final double dewormY = tester.getCenter(_chip('Deworming')).dy;
    expect(dewormY, allY, reason: 'one line (scrolls sideways)');
    expect(
      tester.getSize(find.byType(CareFilterChips)).height,
      greaterThanOrEqualTo(48),
    );
    await tester.drag(find.byType(CareFilterChips), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.tap(_chip('Deworming'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('No deworming records yet'), findsOneWidget);
  });
}
