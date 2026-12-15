import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/pets/pet_details_screen.dart';
import 'package:furkeeper/ui/pets/pet_form_viewmodel.dart';

import '../helpers/pump_app.dart';

/// CRUD audit (prof grades CRUD on Dec 14): every Create / Read / Update /
/// Delete path for a pet, end to end through the real router with fakes.

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  birthday: DateTime(2023, 5, 1),
  createdAt: DateTime(2026, 1, 1),
);

Future<GoRouter> _app(WidgetTester tester, PetRepositoryFake pets) async {
  // Tall enough that a form's Save button is on screen (default is 800x600).
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return pumpApp(tester, petRepository: pets);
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

Future<void> _openPet(WidgetTester tester, GoRouter router, String id) async {
  router.go(AppPaths.pets);
  await tester.pumpAndSettle();
  router.pushNamed(
    AppRouteNames.petDetails,
    pathParameters: {AppRouteParams.petId: id},
  );
  await tester.pumpAndSettle();
}

Future<void> _openMenu(WidgetTester tester, String item) async {
  await tester.tap(find.byTooltip('More options'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

void main() {
  // ---------- Create ----------

  testWidgets('C: add a pet with a birthday (online) adds it and says so', (
    tester,
  ) async {
    final PetRepositoryFake pets = PetRepositoryFake();
    final GoRouter router = await _app(tester, pets);
    router.pushNamed(AppRouteNames.addPet);
    await tester.pumpAndSettle();

    await tester.enterText(_field('Name'), 'Milo');
    await _tap(tester, find.text('Dog'));
    // The birthday picker opens on a valid in-range date; OK accepts it.
    await _tap(tester, find.text('Pick a date'));
    await _tap(tester, find.text('OK'));
    await _tap(tester, find.text('Save pet'));

    expect(pets.calls['addPet'], 1);
    final Pet added = pets.pets.single;
    expect(added.name, 'Milo');
    expect(added.species, Species.dog);
    expect(added.birthday, isNotNull);
    expect(find.text('Milo added.'), findsOneWidget);
  });

  testWidgets(
    'C: add a pet offline shows the pending-sync note, not "added."',
    (tester) async {
      final PetRepositoryFake pets = PetRepositoryFake()..pendingSync = true;
      final GoRouter router = await _app(tester, pets);
      router.pushNamed(AppRouteNames.addPet);
      await tester.pumpAndSettle();

      await tester.enterText(_field('Name'), 'Luna');
      await _tap(tester, find.text('Dog'));
      await _tap(tester, find.text('Save pet'));

      expect(pets.pets.single.name, 'Luna');
      expect(find.text(PetFormViewModel.pendingSyncMessage), findsOneWidget);
      expect(find.text('Luna added.'), findsNothing);
    },
  );

  // ---------- Read ----------

  testWidgets('R: Pet details shows the pet and its birthday', (tester) async {
    final GoRouter router = await _app(
      tester,
      PetRepositoryFake(pets: [_bantay]),
    );
    await _openPet(tester, router, _bantay.id);

    expect(find.text('Bantay'), findsWidgets);
    expect(find.textContaining('Aspin'), findsWidgets);
    // The birthday countdown line shows only when the birthday is known.
    expect(find.byKey(PetDetailsScreen.birthdayKey), findsOneWidget);
  });

  // ---------- Update ----------

  testWidgets('U: Edit pet changes the name and says "Changes saved."', (
    tester,
  ) async {
    final PetRepositoryFake pets = PetRepositoryFake(pets: [_bantay]);
    final GoRouter router = await _app(tester, pets);
    router.pushNamed(
      AppRouteNames.editPet,
      pathParameters: {AppRouteParams.petId: _bantay.id},
    );
    await tester.pumpAndSettle();

    await tester.enterText(_field('Name'), 'Bantayan');
    await _tap(tester, find.text('Save changes'));

    expect(pets.calls['updatePet'], 1);
    expect(pets.pets.single.name, 'Bantayan');
    expect(find.text('Changes saved.'), findsOneWidget);
  });

  testWidgets('U: Edit pet saves Allergies & conditions and closes the form', (
    tester,
  ) async {
    final PetRepositoryFake pets = PetRepositoryFake(pets: [_bantay]);
    final GoRouter router = await _app(tester, pets);
    await _openPet(tester, router, _bantay.id);
    router.pushNamed(
      AppRouteNames.editPet,
      pathParameters: {AppRouteParams.petId: _bantay.id},
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      _field('Allergies & conditions'),
      'Allergic to chicken',
    );
    await _tap(tester, find.text('Save changes'));

    expect(pets.pets.single.allergies, 'Allergic to chicken');
    // The form closed and we are back on Pet details, which shows it.
    expect(find.text('Save changes'), findsNothing);
    expect(find.byType(PetDetailsScreen), findsOneWidget);
    expect(find.text('Allergic to chicken'), findsWidgets);
    expect(find.text('None'), findsNothing);
  });

  testWidgets('C: add a pet with Allergies & conditions saves them', (
    tester,
  ) async {
    final PetRepositoryFake pets = PetRepositoryFake();
    final GoRouter router = await _app(tester, pets);
    router.pushNamed(AppRouteNames.addPet);
    await tester.pumpAndSettle();

    await tester.enterText(_field('Name'), 'Milo');
    await _tap(tester, find.text('Dog'));
    await tester.enterText(_field('Allergies & conditions'), 'Dust mites');
    await tester.pump();
    await _tap(tester, find.text('Save pet'));

    expect(pets.pets.single.allergies, 'Dust mites');
  });

  // ---------- Move to memorial and back ----------

  testWidgets('U: Move to memorial (confirm) + gentle message, then back', (
    tester,
  ) async {
    final PetRepositoryFake pets = PetRepositoryFake(pets: [_bantay]);
    final GoRouter router = await _app(tester, pets);
    await _openPet(tester, router, _bantay.id);

    await _openMenu(tester, 'Move to memorial');
    expect(find.text('Move Bantay to memorial?'), findsOneWidget);
    await _tap(tester, find.widgetWithText(TextButton, 'Move to memorial'));

    expect(pets.pets.single.passedAway, isTrue);
    expect(find.text('Bantay is now in loving memory.'), findsOneWidget);

    await _openMenu(tester, 'Remove from memorial');
    expect(pets.pets.single.passedAway, isFalse);
    expect(find.text('Bantay is back with your pets.'), findsOneWidget);
  });

  // ---------- Delete ----------

  testWidgets('D: Delete pet (confirm) shows Undo (10); Undo brings it back', (
    tester,
  ) async {
    final PetRepositoryFake pets = PetRepositoryFake(pets: [_bantay]);
    final GoRouter router = await _app(tester, pets);
    await _openPet(tester, router, _bantay.id);

    await _openMenu(tester, 'Delete pet');
    expect(find.text('Delete Bantay?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Bantay deleted.'), findsWidgets);
    expect(find.textContaining('Undo (10)'), findsOneWidget);

    await tester.tap(find.textContaining('Undo (10)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(pets.calls['deletePet'], isNull);
    expect(pets.pets.single.name, 'Bantay');
  });

  testWidgets('D: without Undo, the pet is really deleted after 10 s', (
    tester,
  ) async {
    final PetRepositoryFake pets = PetRepositoryFake(pets: [_bantay]);
    final GoRouter router = await _app(tester, pets);
    await _openPet(tester, router, _bantay.id);

    await _openMenu(tester, 'Delete pet');
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Undo (10)'), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    await tester.pump(const Duration(milliseconds: 500));

    expect(pets.calls['deletePet'], 1);
    expect(pets.pets, isEmpty);
  });
}
