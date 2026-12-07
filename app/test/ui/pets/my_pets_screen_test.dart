import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';
import 'package:furkeeper/ui/core/widgets/app_shell.dart';
import 'package:furkeeper/ui/pets/my_pets_screen.dart';
import 'package:furkeeper/ui/pets/no_pets_view.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';

import '../../helpers/pump_app.dart';

import 'package:furkeeper/ui/pets/widgets/memorial.dart';

final Pet _mingming = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Mingming',
  species: Species.cat,
  breed: 'Persian',
  sex: Sex.female,
  weightKg: 3.5,
  createdAt: DateTime(2026, 1, 1),
);
final Pet _kaido = Pet(
  id: 'Pet2bbbbbbbbbbbbbbbb',
  name: 'Kaido',
  species: Species.dog,
  breed: 'Aspin',
  sex: Sex.male,
  weightKg: 9.8,
  createdAt: DateTime(2026, 2, 1),
);
final Pet _muning = Pet(
  id: 'Pet3cccccccccccccccc',
  name: 'Muning',
  species: Species.cat,
  breed: 'Puspin',
  passedAway: true,
  passedAwayAt: DateTime(2026, 3, 1),
  createdAt: DateTime(2025, 1, 1),
);

/// The app on the Pets tab.
Future<GoRouter> _openPets(
  WidgetTester tester,
  PetRepository repo, {
  PetDeleteQueue? queue,
}) async {
  final GoRouter router = await pumpApp(
    tester,
    petRepository: repo,
    petDeleteQueue: queue,
  );
  await tester.tap(
    find.descendant(of: find.byType(AppTabBar), matching: find.text('Pets')),
  );
  await tester.pumpAndSettle();
  return router;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('header, count, Add pill, on the app background', (tester) async {
    await _openPets(tester, PetRepositoryFake(pets: [_mingming, _kaido]));

    expect(find.text('My pets'), findsOneWidget);
    expect(find.text('2 pets'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Add'), findsOneWidget);
    expect(
      tester.widget<AppBackground>(find.byType(AppBackground)).page,
      MyPetsScreen.pageColor,
    );
  });

  testWidgets('cards: name, sex mark, species · breed, age · weight', (
    tester,
  ) async {
    await _openPets(tester, PetRepositoryFake(pets: [_mingming, _kaido]));

    expect(find.text('Mingming'), findsOneWidget);
    expect(find.text('Cat · Persian'), findsOneWidget);
    expect(find.text('3.5 kg'), findsOneWidget);
    expect(find.text('Dog · Aspin'), findsOneWidget);
    expect(find.text('View details'), findsNWidgets(2));
    expect(
      tester.widget<Icon>(find.byIcon(Icons.female)).color,
      AppColors.femaleText,
    );
    expect(
      tester.widget<Icon>(find.byIcon(Icons.male)).color,
      AppColors.maleText,
    );
  });

  testWidgets('memorial: living pets, then the "In loving memory" section', (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _openPets(tester, PetRepositoryFake(pets: [_muning, _kaido]));

    final double kaido = tester.getTopLeft(find.text('Kaido')).dy;
    final double heading = tester.getTopLeft(find.text('In loving memory')).dy;
    final double muning = tester.getTopLeft(find.text('Muning')).dy;
    expect(kaido, lessThan(heading));
    expect(heading, lessThan(muning));

    // Heading: coral heart, 15/700 secondary.
    final TextStyle style = tester
        .widget<Text>(find.text('In loving memory'))
        .style!;
    expect(style.fontSize, 15);
    expect(style.fontWeight, FontWeight.w700);
    expect(style.color, AppColors.gray);
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: find.byType(MemorialHeading),
              matching: find.byType(Icon),
            ),
          )
          .color,
      AppColors.coral,
    );

    // Memorial card: full opacity, "Forever loved" instead of age/weight.
    expect(find.text('Forever loved'), findsOneWidget);
    expect(find.byType(Opacity), findsNothing);
    expect(find.bySemanticsLabel('Muning, in loving memory'), findsOneWidget);
    expect(find.text('2 pets'), findsOneWidget); // all pets
    semantics.dispose();
  });

  testWidgets('no memorial pets: no "In loving memory" heading', (
    tester,
  ) async {
    await _openPets(tester, PetRepositoryFake(pets: [_mingming, _kaido]));
    expect(find.text('In loving memory'), findsNothing);
    expect(find.byType(MemorialHeading), findsNothing);
  });

  testWidgets('a card is one button for TalkBack and opens Pet details', (
    tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final GoRouter router = await _openPets(
      tester,
      PetRepositoryFake(pets: [_kaido]),
    );

    expect(
      find.bySemanticsLabel('Kaido, Dog, view details, All up to date'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Kaido'));

    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      '/pets/${_kaido.id}',
    );
    semantics.dispose();
  });

  testWidgets('no pets: the No pets yet content; Add a pet opens the form', (
    tester,
  ) async {
    await _openPets(tester, PetRepositoryFake());

    expect(find.text(NoPetsView.title(null)), findsOneWidget);
    expect(find.text(NoPetsView.guideLabel), findsOneWidget);
    expect(find.text('0 pets'), findsNothing);

    await _tap(tester, find.text(NoPetsView.addLabel));
    expect(find.text('Add a pet'), findsWidgets);
    expect(find.text('Save pet'), findsOneWidget);
  });

  testWidgets('20 pets: Add shows the limit message', (tester) async {
    await _openPets(
      tester,
      PetRepositoryFake(
        pets: [
          for (int i = 0; i < 20; i++)
            Pet(
              id: 'p$i',
              name: 'Pet $i',
              species: Species.cat,
              createdAt: DateTime(2026, 1, i + 1),
            ),
        ],
      ),
    );

    await _tap(tester, find.widgetWithText(FilledButton, 'Add'));
    expect(
      find.text('You can have up to 20 pets, including pets in the memorial.'),
      findsOneWidget,
    );
    expect(find.text('Save pet'), findsNothing);
  });

  testWidgets('a pet waiting to be deleted is hidden', (tester) async {
    final PetRepositoryFake repo = PetRepositoryFake(pets: [_mingming, _kaido]);
    await _openPets(tester, repo);
    final PetDeleteQueue queue = Provider.of<PetDeleteQueue>(
      tester.element(find.byType(MyPetsScreen)),
      listen: false,
    );

    queue.delete(_kaido);
    await tester.pump();
    expect(find.text('Kaido'), findsNothing);
    expect(find.text('1 pet'), findsOneWidget);
    queue.undo(_kaido.id);
  });

  testWidgets('a read error shows Retry', (tester) async {
    await _openPets(
      tester,
      PetRepositoryFake(
        state: const PetsFailed(PetException(PetError.offline)),
      ),
    );
    expect(find.text('Retry'), findsOneWidget);
  });
}
