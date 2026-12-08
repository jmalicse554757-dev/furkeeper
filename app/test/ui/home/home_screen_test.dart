import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';
import 'package:furkeeper/ui/pets/widgets/pet_avatar.dart';
import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/ui/home/home_viewmodel.dart';
import 'package:furkeeper/ui/core/widgets/loading_skeleton_view.dart';
import 'package:furkeeper/ui/pets/my_pets_screen.dart';
import 'package:furkeeper/ui/pets/no_pets_view.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

import 'package:furkeeper/ui/home/widgets/home_header_buttons.dart';

final Pet _kaido = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Kaido',
  species: Species.dog,
  createdAt: DateTime(2026, 1, 1),
);
final Pet _muning = Pet(
  id: 'Pet2bbbbbbbbbbbbbbbb',
  name: 'Muning',
  species: Species.cat,
  passedAway: true,
  passedAwayAt: DateTime(2026, 3, 1),
  createdAt: DateTime(2025, 1, 1),
);

Future<GoRouter> _home(
  WidgetTester tester, {
  List<Pet> pets = const [],
  String? name = 'Joshua Malicse',
}) => pumpApp(
  tester,
  session: FakeSession(hasProfile: true, profileName: name),
  petRepository: PetRepositoryFake(pets: pets),
);

/// The page on top (pushed pages included; `uri` keeps the base page).
String _path(GoRouter router) =>
    router.routerDelegate.currentConfiguration.last.matchedLocation;

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('header: greeting, first name, Guide, Bell, SOS', (tester) async {
    await _home(tester, pets: [_kaido]);

    expect(
      find.text(HomeViewModel.greetingFor(DateTime.now())),
      findsOneWidget,
    );
    expect(find.text('Joshua'), findsOneWidget);
    expect(find.bySemanticsLabel('Pet care guide'), findsOneWidget);
    expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
    expect(find.text('SOS'), findsOneWidget);
    expect(
      tester.widget<AppBackground>(find.byType(AppBackground)).page,
      MyPetsScreen.pageColor,
    );
  });

  testWidgets('no name → "there"', (tester) async {
    await _home(tester, pets: [_kaido], name: null);
    expect(find.text('there'), findsOneWidget);
  });

  testWidgets('no open records (rabbit): "Nothing due yet", no Today list', (
    tester,
  ) async {
    await _home(tester, pets: [_kaido.copyWith(species: Species.rabbit)]);

    expect(find.text('NEXT UP'), findsOneWidget);
    expect(find.text(HomeViewModel.nothingDueTitle), findsOneWidget);
    expect(find.text(HomeViewModel.nothingDueBody), findsOneWidget);
    expect(find.text('Today'), findsNothing);
    expect(find.text('Done'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('a dog with no records: BR-15 Add record is Next up', (
    tester,
  ) async {
    await _home(tester, pets: [_kaido]);
    expect(find.text('Add anti-rabies record'), findsNWidgets(2));
    expect(find.text('Kaido · required by law'), findsNWidgets(2));
    expect(find.text('Add record'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
  });

  testWidgets('My pets row: avatars, memorial ones in grey, See all + Add', (
    tester,
  ) async {
    await _home(tester, pets: [_muning, _kaido]);

    expect(find.text('My pets'), findsOneWidget);
    expect(find.byType(PetAvatar), findsNWidgets(2));
    expect(
      tester.getTopLeft(find.text('Kaido')).dx,
      lessThan(tester.getTopLeft(find.text('Muning')).dx),
    );
    expect(
      find.ancestor(
        of: find.byType(PetAvatar).last,
        matching: find.byType(ColorFiltered),
      ),
      findsOneWidget,
    );
    expect(find.text('See all'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);
  });

  testWidgets('P1a: TalkBack reads "Mochi, your Buddy" once', (tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _home(tester, pets: [_kaido]);
    // D6: the help button shows a small Buddy too (no label of its own).
    expect(find.byKey(const Key('homeBuddy')), findsOneWidget);
    expect(find.bySemanticsLabel('Mochi, your Buddy'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Mochi')), findsOneWidget);
    semantics.dispose();
  });

  group('taps', () {
    testWidgets('SOS → the vet map', (tester) async {
      final GoRouter router = await _home(tester, pets: [_kaido]);
      await _tap(tester, find.text('SOS'));
      expect(_path(router), '/vets');
    });

    testWidgets('Guide → the care guide; Bell → notifications', (tester) async {
      final GoRouter router = await _home(tester, pets: [_kaido]);
      await _tap(tester, find.bySemanticsLabel('Pet care guide'));
      expect(_path(router), '/guide');

      router.go('/home');
      await tester.pumpAndSettle();
      await _tap(tester, find.bySemanticsLabel('Notifications'));
      expect(_path(router), '/notifications');
    });

    testWidgets('See all → My pets; Add → Add a pet', (tester) async {
      final GoRouter router = await _home(tester, pets: [_kaido]);
      await _tap(tester, find.text('See all'));
      expect(_path(router), '/pets');

      router.go('/home');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Add'));
      expect(find.text('Add a pet'), findsWidgets);
    });

    testWidgets('an avatar opens Pet details', (tester) async {
      final GoRouter router = await _home(tester, pets: [_kaido]);
      await _tap(tester, find.text('Kaido'));
      expect(_path(router), '/pets/${_kaido.id}');
    });

    testWidgets('20 pets: Add shows the limit message', (tester) async {
      await _home(
        tester,
        pets: [
          for (int i = 0; i < 20; i++)
            Pet(
              id: 'p$i',
              name: 'P$i',
              // No BR-15 items, so My pets stays on screen.
              species: Species.rabbit,
              createdAt: DateTime(2026, 1, i + 1),
            ),
        ],
      );
      await _tap(tester, find.text('Add'));
      expect(
        find.text(
          'You can have up to 20 pets, including pets in the memorial.',
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('loading → the Home skeleton', (tester) async {
    await pumpApp(
      tester,
      petRepository: PetRepositoryFake(state: const PetsLoading()),
      settle: false,
    );
    // The skeleton shimmers: fixed pumps.
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(
      tester
          .widget<LoadingSkeletonView>(find.byType(LoadingSkeletonView))
          .layout,
      SkeletonLayout.home,
    );
  });

  testWidgets('a read error shows Retry', (tester) async {
    await pumpApp(
      tester,
      petRepository: PetRepositoryFake(
        state: const PetsFailed(PetException(PetError.offline)),
      ),
    );
    expect(find.text('Retry'), findsOneWidget);
  });

  group('No pets yet (17, page 19)', () {
    testWidgets('"Welcome," + name, SOS 44 px, the invite, white page', (
      tester,
    ) async {
      await _home(tester);

      expect(find.text('Welcome,'), findsOneWidget);
      expect(find.text('Joshua'), findsOneWidget);
      expect(find.text(NoPetsView.title(null)), findsOneWidget);
      expect(find.text('NEXT UP'), findsNothing);
      expect(
        tester.widget<AppBackground>(find.byType(AppBackground)).page,
        Colors.white,
      );
      expect(tester.widget<SosPill>(find.byType(SosPill)).height, 44);
    });

    testWidgets('Add a pet → the form; the guide link → the guide', (
      tester,
    ) async {
      final GoRouter router = await _home(tester);
      await _tap(tester, find.text(NoPetsView.addLabel));
      expect(find.text('Save pet'), findsOneWidget);

      router.go('/home');
      await tester.pumpAndSettle();
      await _tap(tester, find.text(NoPetsView.guideLabel));
      expect(_path(router), '/guide');
    });

    testWidgets('offline first launch with 0 pets: no endless skeleton', (
      tester,
    ) async {
      await pumpApp(
        tester,
        session: FakeSession(hasProfile: true, petCount: 0),
        petRepository: PetRepositoryFake(
          state: const PetsReady([], fromCache: true),
        ),
      );
      expect(find.byType(LoadingSkeletonView), findsNothing);
      expect(find.text(NoPetsView.title(null)), findsOneWidget);
    });
  });
}
