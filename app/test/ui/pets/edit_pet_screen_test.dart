import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/pets/edit_pet_screen.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

final Pet _kaido = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Kaido',
  species: Species.dog,
  breed: 'Aspin',
  sex: Sex.male,
  weightKg: 12,
  allergies: 'Chicken',
  createdAt: DateTime(2026, 1, 1),
);

Finder _field(String label) => find.descendant(
  of: find.widgetWithText(AppTextField, label),
  matching: find.byType(TextField),
);

String _text(WidgetTester tester, String label) =>
    tester.widget<TextField>(_field(label)).controller!.text;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Home, then Edit pet for [petId] pushed on top.
Future<GoRouter> _open(
  WidgetTester tester,
  PetRepositoryFake repo, {
  String? petId,
}) async {
  final GoRouter router = await pumpApp(tester, petRepository: repo);
  router.pushNamed(
    AppRouteNames.editPet,
    pathParameters: {AppRouteParams.petId: petId ?? _kaido.id},
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('shows the pet in the form, with allergies and Save changes', (
    tester,
  ) async {
    await _open(tester, PetRepositoryFake(pets: [_kaido]));

    // Prototype v2 page 9: Back and the title on one row; label suffixes.
    expect(
      tester.getCenter(find.text('Edit pet')).dy,
      closeTo(tester.getCenter(find.bySemanticsLabel('Back')).dy, 4),
    );
    expect(find.text(' (optional)'), findsNWidgets(2));
    expect(find.text(' (vets often ask)'), findsOneWidget);
    expect(
      find.text('e.g. Allergic to chicken · heart murmur'),
      findsOneWidget,
    );

    expect(find.text('Edit pet'), findsOneWidget);
    expect(_text(tester, 'Name'), 'Kaido');
    expect(_text(tester, 'Breed'), 'Aspin');
    expect(_text(tester, 'Weight (kg)'), '12');
    expect(_text(tester, 'Allergies & conditions'), 'Chicken');
    expect(find.text('Save changes'), findsOneWidget);
    expect(find.bySemanticsLabel('Back'), findsOneWidget);
  });

  testWidgets('clear breed + new weight → saved; back to where it opened', (
    tester,
  ) async {
    final PetRepositoryFake repo = PetRepositoryFake(pets: [_kaido]);
    final GoRouter router = await _open(tester, repo);

    await tester.enterText(_field('Breed'), '');
    await tester.enterText(_field('Weight (kg)'), '13,5');
    await tester.pump();
    await _tap(tester, find.text('Save changes'));

    final Pet saved = repo.pets.single;
    expect(saved.breed, isNull);
    expect(saved.weightKg, 13.5);
    expect(saved.allergies, 'Chicken');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(router.canPop(), isFalse);
  });

  // Dec 15 demo bugs: Allergies and the "Other" kind must load into the
  // form, save, close it, and still be there when Edit is reopened.
  testWidgets('edit Allergies → saved, the form closes, reopen shows it', (
    tester,
  ) async {
    final PetRepositoryFake repo = PetRepositoryFake(pets: [_kaido]);
    final GoRouter router = await _open(tester, repo);
    expect(_text(tester, 'Allergies & conditions'), 'Chicken');

    await tester.enterText(
      _field('Allergies & conditions'),
      'Allergic to chicken · heart murmur',
    );
    await tester.pump();
    await _tap(tester, find.text('Save changes'));

    expect(repo.pets.single.allergies, 'Allergic to chicken · heart murmur');
    // The form closed.
    expect(find.text('Save changes'), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);

    // Reopening Edit pet shows the saved value.
    router.pushNamed(
      AppRouteNames.editPet,
      pathParameters: {AppRouteParams.petId: _kaido.id},
    );
    await tester.pumpAndSettle();
    expect(
      _text(tester, 'Allergies & conditions'),
      'Allergic to chicken · heart murmur',
    );
  });

  testWidgets('edit the "Other" kind → saved, the form closes, reopen shows it', (
    tester,
  ) async {
    final Pet exotic = _kaido.copyWith(
      species: Species.other,
      otherSpecies: 'Guinea pig',
    );
    final PetRepositoryFake repo = PetRepositoryFake(pets: [exotic]);
    final GoRouter router = await _open(tester, repo, petId: exotic.id);
    expect(_text(tester, 'What kind of pet?'), 'Guinea pig');

    await tester.enterText(_field('What kind of pet?'), 'Sugar glider');
    await tester.pump();
    await _tap(tester, find.text('Save changes'));

    expect(repo.pets.single.otherSpecies, 'Sugar glider');
    expect(find.text('Save changes'), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);

    router.pushNamed(
      AppRouteNames.editPet,
      pathParameters: {AppRouteParams.petId: exotic.id},
    );
    await tester.pumpAndSettle();
    expect(_text(tester, 'What kind of pet?'), 'Sugar glider');
  });

  testWidgets('Edit pet: the birthday picker opens in year mode, no future', (
    tester,
  ) async {
    await _open(tester, PetRepositoryFake(pets: [_kaido]));

    await _tap(tester, find.bySemanticsLabel('Birthday, not set'));

    // The year grid, starting a couple of years back, and nothing ahead.
    expect(find.byType(YearPicker), findsOneWidget);
    final int thisYear = DateTime.now().year;
    expect(find.widgetWithText(YearPicker, '${thisYear - 2}'), findsOneWidget);
    expect(find.widgetWithText(YearPicker, '${thisYear + 1}'), findsNothing);
  });

  testWidgets('a red "Remove photo" link under the photo (not in the sheet)', (
    tester,
  ) async {
    final PetRepositoryFake repo = PetRepositoryFake(pets: [_kaido])
      ..withPhoto.add(_kaido.id);
    await _open(tester, repo);

    final TextButton link = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Remove photo'),
    );
    expect(link.style!.foregroundColor!.resolve({}), const Color(0xFFB91C1C));

    await _tap(tester, find.bySemanticsLabel('Change pet photo'));
    expect(find.text('Take photo'), findsOneWidget);
    expect(find.text('Remove photo'), findsOneWidget); // only the link
    await tester.tapAt(const Offset(10, 10)); // close the sheet
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Remove photo'));
    expect(find.bySemanticsLabel('Add pet photo'), findsOneWidget);
    expect(find.text('Remove photo'), findsNothing);

    await _tap(tester, find.text('Save changes'));
    expect(repo.withPhoto, isEmpty);
  });

  testWidgets('Back on a changed form asks first', (tester) async {
    await _open(tester, PetRepositoryFake(pets: [_kaido]));
    await tester.enterText(_field('Name'), 'Kai');
    await tester.pump();

    await _tap(tester, find.bySemanticsLabel('Back'));

    expect(find.text('Discard changes?'), findsOneWidget);
  });

  testWidgets('an unknown id: "This pet is no longer here." + Back', (
    tester,
  ) async {
    await _open(tester, PetRepositoryFake(pets: [_kaido]), petId: 'nope');

    expect(find.text(EditPetScreen.goneMessage), findsOneWidget);
    await _tap(tester, find.bySemanticsLabel('Back'));
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('a passed-away pet can not be edited (BR-10)', (tester) async {
    await _open(
      tester,
      PetRepositoryFake(
        pets: [_kaido.copyWith(passedAway: true, passedAwayAt: DateTime(2026))],
      ),
    );

    expect(find.text(PetError.passedAway.message), findsOneWidget);
    expect(find.text('Save changes'), findsNothing);
  });

  testWidgets('loading, then the form', (tester) async {
    final PetRepositoryFake repo = PetRepositoryFake(
      pets: [_kaido],
      state: const PetsLoading(),
    );
    // Home behind it shimmers while loading: fixed pumps, not pumpAndSettle.
    final GoRouter router = await pumpApp(
      tester,
      petRepository: repo,
      settle: false,
    );
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    router.pushNamed(
      AppRouteNames.editPet,
      pathParameters: {AppRouteParams.petId: _kaido.id},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    repo.setState(null);
    await tester.pumpAndSettle();
    expect(_text(tester, 'Name'), 'Kaido');
  });

  testWidgets('signed out: /edit-pet goes to Log in', (tester) async {
    final GoRouter router = await pumpApp(
      tester,
      session: FakeSession(status: SessionStatus.signedOut),
    );
    router.go('/edit-pet/${_kaido.id}');
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
  });
}
