import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/ui/records/add_record_screen.dart';
import 'package:furkeeper/ui/records/record_form_screen.dart';
import 'package:furkeeper/ui/records/widgets/record_photo_field.dart';

import '../../helpers/pump_app.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  createdAt: DateTime(2026, 1, 1),
);

final PetRecord _saved = PetRecord(
  id: 'Rec1aaaaaaaaaaaaaaaa',
  petId: _bantay.id,
  type: RecordType.deworming,
  title: 'Deworming',
  dateGiven: DateTime(2026, 10, 1),
  nextDue: DateTime(2027, 1, 1),
  product: 'Drontal',
  vetName: 'Dr. Santos',
);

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

Future<GoRouter> _open(
  WidgetTester tester, {
  required PetRepositoryFake pets,
  required RecordRepositoryFake records,
  Map<String, String>? query,
}) async {
  final GoRouter router = await pumpApp(
    tester,
    petRepository: pets,
    recordRepository: records,
  );
  router.pushNamed(
    AppRouteNames.addRecord,
    queryParameters: query ?? {AppRouteParams.petQuery: _bantay.id},
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('page 10: title, pet name, type chips, dates, Save record', (
    tester,
  ) async {
    await _open(
      tester,
      pets: PetRepositoryFake(pets: [_bantay]),
      records: RecordRepositoryFake(),
      query: {
        AppRouteParams.petQuery: _bantay.id,
        AppRouteParams.typeQuery: 'deworming',
      },
    );
    expect(find.text('New record'), findsOneWidget);
    expect(find.text('for Bantay'), findsOneWidget);
    for (final RecordType t in RecordType.values) {
      expect(find.bySemanticsLabel(t.label), findsWidgets);
    }
    expect(find.text('Product name'), findsOneWidget);
    expect(find.text(RecordFormScreen.productHint), findsOneWidget);
    expect(find.textContaining('Today, '), findsOneWidget);
    expect(
      find.text('Suggested: every 3 months · ask your vet'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RecordPhotoField.addLabel), findsOneWidget);
    expect(find.text('Save record'), findsOneWidget);
  });

  testWidgets('saving a deworming record adds it and goes back', (
    tester,
  ) async {
    final RecordRepositoryFake records = RecordRepositoryFake();
    final GoRouter router = await _open(
      tester,
      pets: PetRepositoryFake(pets: [_bantay]),
      records: records,
    );
    await _tap(tester, find.bySemanticsLabel('Deworming'));
    await tester.enterText(_field('Product name'), 'Drontal');
    await _tap(tester, find.text('Save record'));

    expect(records.records.single.product, 'Drontal');
    expect(records.records.single.type, RecordType.deworming);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      AppPaths.home,
    );
  });

  testWidgets('vaccine: name is required; a quick pick fills it', (
    tester,
  ) async {
    final RecordRepositoryFake records = RecordRepositoryFake();
    await _open(
      tester,
      pets: PetRepositoryFake(pets: [_bantay]),
      records: records,
    );
    await _tap(tester, find.text('Save record'));
    expect(find.text('Please enter a name.'), findsOneWidget);
    expect(records.records, isEmpty);

    await _tap(tester, find.bySemanticsLabel('Anti-rabies'));
    expect(
      tester.widget<TextField>(_field('Vaccine')).controller!.text,
      'Anti-rabies',
    );
    await _tap(tester, find.text('Save record'));
    expect(records.records.single.title, 'Anti-rabies');
  });

  testWidgets('More details opens clinic, vet, lot no., weight, notes', (
    tester,
  ) async {
    await _open(
      tester,
      pets: PetRepositoryFake(pets: [_bantay]),
      records: RecordRepositoryFake(),
    );
    expect(find.text('Clinic'), findsNothing);
    await _tap(tester, find.bySemanticsLabel(RecordFormScreen.moreLabel));
    for (final String label in [
      'Clinic',
      'Vet',
      'Lot no.',
      'Weight that day (kg)',
      'Notes',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('weight type: one weight field, no next due', (tester) async {
    final RecordRepositoryFake records = RecordRepositoryFake();
    await _open(
      tester,
      pets: PetRepositoryFake(pets: [_bantay]),
      records: records,
    );
    await _tap(tester, find.bySemanticsLabel('Weight'));
    expect(find.text('Next due'), findsNothing);
    expect(find.text('Product name'), findsNothing);
    await tester.enterText(_field('Weight (kg)'), '12.5kg'); // paste refused
    expect(
      tester.widget<TextField>(_field('Weight (kg)')).controller!.text,
      '',
    );
    await tester.enterText(_field('Weight (kg)'), '12,5');
    await _tap(tester, find.text('Save record'));
    expect(records.records.single.weightKg, 12.5);
  });

  testWidgets('Weight that day: only digits and one separator (AUDIT H1)', (
    tester,
  ) async {
    await _open(
      tester,
      pets: PetRepositoryFake(pets: [_bantay]),
      records: RecordRepositoryFake(),
    );
    await _tap(tester, find.bySemanticsLabel(RecordFormScreen.moreLabel));
    final Finder field = _field('Weight that day (kg)');
    await tester.ensureVisible(field);
    await tester.enterText(field, '8.2');
    await tester.enterText(field, '8.2x');
    await tester.enterText(field, '8..2');
    expect(tester.widget<TextField>(field).controller!.text, '8.2');
  });

  testWidgets('Back with changes asks first', (tester) async {
    await _open(
      tester,
      pets: PetRepositoryFake(pets: [_bantay]),
      records: RecordRepositoryFake(),
    );
    await tester.enterText(_field('Vaccine'), 'Anti-rabies');
    await _tap(tester, find.bySemanticsLabel('Back'));
    expect(find.text('Discard changes?'), findsOneWidget);
    await _tap(tester, find.text('Discard'));
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('edit: fills the form; Save changes updates', (tester) async {
    final RecordRepositoryFake records = RecordRepositoryFake(
      records: [_saved],
    );
    await _open(
      tester,
      pets: PetRepositoryFake(pets: [_bantay]),
      records: records,
      query: {
        AppRouteParams.petQuery: _bantay.id,
        AppRouteParams.recordQuery: _saved.id,
      },
    );
    expect(find.text('Edit record'), findsOneWidget);
    expect(
      tester.widget<TextField>(_field('Product name')).controller!.text,
      'Drontal',
    );
    expect(find.text('Dr. Santos'), findsOneWidget); // more details open
    await tester.enterText(_field('Product name'), 'Endogard');
    await _tap(tester, find.text('Save changes'));
    expect(records.records.single.product, 'Endogard');
    expect(records.records.single.vetName, 'Dr. Santos');
  });

  testWidgets('a pet in the memorial is read-only', (tester) async {
    await _open(
      tester,
      pets: PetRepositoryFake(pets: [_bantay.copyWith(passedAway: true)]),
      records: RecordRepositoryFake(),
    );
    expect(find.text(PetError.passedAway.message), findsOneWidget);
    expect(find.byType(RecordFormScreen), findsNothing);
  });

  testWidgets('unknown pet, or a gone record', (tester) async {
    await _open(
      tester,
      pets: PetRepositoryFake(pets: [_bantay]),
      records: RecordRepositoryFake(),
      query: {
        AppRouteParams.petQuery: _bantay.id,
        AppRouteParams.recordQuery: 'gone',
      },
    );
    expect(find.text(AddRecordScreen.goneMessage), findsOneWidget);
  });

  testWidgets('no pet id (screen gallery) explains, Back works', (
    tester,
  ) async {
    await _open(
      tester,
      pets: PetRepositoryFake(pets: [_bantay]),
      records: RecordRepositoryFake(),
      query: const {},
    );
    expect(find.text(PetGoneText.message), findsOneWidget);
    await _tap(tester, find.bySemanticsLabel('Back'));
    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
