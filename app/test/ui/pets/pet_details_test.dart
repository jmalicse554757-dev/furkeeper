import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/pets/widgets/pet_avatar.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/ui/pets/pet_details_screen.dart';
import 'package:furkeeper/ui/pets/pet_details_viewmodel.dart';

import '../../helpers/pump_app.dart';

import 'package:furkeeper/ui/pets/widgets/memorial.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  sex: Sex.male,
  weightKg: 12,
  birthday: DateTime(2024, 8, 12),
  createdAt: DateTime(2026, 1, 1),
);

Future<void> _settle() => Future<void>.delayed(Duration.zero);

/// My pets, then Pet details for [pet] on top (like a tap on its card).
Future<GoRouter> _open(
  WidgetTester tester,
  PetRepositoryFake repo, {
  Pet? pet,
  String? petId,
}) async {
  final GoRouter router = await pumpApp(tester, petRepository: repo);
  router.go(AppPaths.pets);
  await tester.pumpAndSettle();
  router.goNamed(
    AppRouteNames.petDetails,
    pathParameters: {AppRouteParams.petId: petId ?? (pet ?? _bantay).id},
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

Finder _tab(String label) =>
    find.descendant(of: find.byType(TabBar), matching: find.text(label));

Future<void> _menu(WidgetTester tester, String item) async {
  await _tap(tester, find.byTooltip('More options'));
  await _tap(tester, find.text(item));
}

void main() {
  group('PetDetailsViewModel', () {
    PetDetailsViewModel make(PetRepository repo, PetDeleteQueue queue) {
      final PetDetailsViewModel vm = PetDetailsViewModel(
        petId: _bantay.id,
        petRepository: repo,
        recordRepository: RecordRepositoryFake(),
        deleteQueue: queue,
      );
      addTearDown(vm.dispose);
      return vm;
    }

    PetDeleteQueue queueFor(PetRepository repo) {
      final PetDeleteQueue queue = PetDeleteQueue(
        repository: repo,
        auth: AuthRepositoryFake(
          users: UserRepositoryFake(),
          signedIn: const AppUser(uid: 'u1'),
        ),
      );
      addTearDown(queue.dispose);
      return queue;
    }

    test('loading, then the pet', () async {
      final PetRepositoryFake repo = PetRepositoryFake(pets: [_bantay]);
      final PetDetailsViewModel vm = make(repo, queueFor(repo));
      expect(vm.loading, isTrue);
      await _settle();
      expect(vm.pet?.name, 'Bantay');
      expect(vm.gone, isFalse);
    });

    test('an unknown id is gone', () async {
      final PetRepositoryFake repo = PetRepositoryFake();
      final PetDetailsViewModel vm = make(repo, queueFor(repo));
      await _settle();
      expect(vm.gone, isTrue);
    });

    test('a pet in its undo window is gone; back after Undo', () async {
      final PetRepositoryFake repo = PetRepositoryFake(pets: [_bantay]);
      final PetDeleteQueue queue = queueFor(repo);
      final PetDetailsViewModel vm = make(repo, queue);
      await _settle();

      vm.delete();
      expect(vm.gone, isTrue);
      queue.undo(_bantay.id);
      expect(vm.pet?.name, 'Bantay');
    });

    test('mark and undo passed away go to the repository', () async {
      final PetRepositoryFake repo = PetRepositoryFake(pets: [_bantay]);
      final PetDetailsViewModel vm = make(repo, queueFor(repo));
      await _settle();

      await vm.markPassedAway.execute();
      await _settle();
      expect(vm.pet!.passedAway, isTrue);
      await vm.undoPassedAway.execute();
      await _settle();
      expect(vm.pet!.passedAway, isFalse);
    });
  });

  group('screen (prototype v2 page 8)', () {
    testWidgets('avatar with ring, name, line, stats, tabs, FAB; no Share', (
      tester,
    ) async {
      await _open(tester, PetRepositoryFake(pets: [_bantay]));

      expect(find.bySemanticsLabel('Back'), findsOneWidget);
      expect(find.byTooltip('More options'), findsOneWidget);
      expect(
        tester.widget<PetAvatar>(find.byType(PetAvatar)),
        isA<PetAvatar>().having((a) => a.ring, 'ring', isTrue),
      );
      expect(find.text('Bantay'), findsOneWidget);
      expect(find.textContaining('Aspin · Male · 2 yrs'), findsOneWidget);
      expect(find.text('12 kg'), findsOneWidget);
      expect(find.text('Up to date'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('None'), findsOneWidget);
      for (final String tab in PetDetailsScreen.tabs) {
        expect(_tab(tab), findsOneWidget);
      }
      expect(find.text('No care records yet.'), findsOneWidget);
      // BR-15: a dog with no anti-rabies record.
      expect(find.text('Anti-rabies vaccine'), findsOneWidget);
      expect(find.byTooltip(PetDetailsScreen.addRecordLabel), findsOneWidget);
      expect(find.byIcon(Icons.ios_share), findsNothing);
      expect(find.text('In loving memory'), findsNothing);
    });

    testWidgets('Info: birthday, "Not sure" parents, "None recorded"', (
      tester,
    ) async {
      await _open(tester, PetRepositoryFake(pets: [_bantay]));
      await _tap(tester, _tab('Info'));

      expect(find.text('Aug 12, 2024'), findsOneWidget);
      expect(find.text("Mother's breed"), findsOneWidget);
      expect(find.text('Not sure'), findsNWidgets(2));
      expect(find.text('None recorded'), findsOneWidget);
    });

    testWidgets('other tabs show their empty text', (tester) async {
      await _open(tester, PetRepositoryFake(pets: [_bantay]));
      for (final String tab in ['Meds', 'Visits', 'Weight']) {
        await _tap(tester, _tab(tab));
        expect(find.text(PetDetailsScreen.emptyTexts[tab]!), findsOneWidget);
      }
    });

    testWidgets('menu: Edit pet, Move to memorial, Delete pet', (tester) async {
      await _open(tester, PetRepositoryFake(pets: [_bantay]));
      await _tap(tester, find.byTooltip('More options'));

      expect(find.text('Edit pet'), findsOneWidget);
      expect(find.text('Move to memorial'), findsOneWidget);
      expect(find.text('Delete pet'), findsOneWidget);
      expect(find.text('Remove from memorial'), findsNothing);
    });

    testWidgets('Edit pet → the form → Save changes → back here', (
      tester,
    ) async {
      final PetRepositoryFake repo = PetRepositoryFake(pets: [_bantay]);
      await _open(tester, repo);
      await _menu(tester, 'Edit pet');

      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(AppTextField, 'Weight (kg)'),
          matching: find.byType(TextField),
        ),
        '13',
      );
      await tester.pump();
      await _tap(tester, find.text('Save changes'));

      expect(find.byType(PetDetailsScreen), findsOneWidget);
      expect(find.text('13 kg'), findsOneWidget);
    });

    testWidgets('move to memorial (gentle confirm), banner, then remove', (
      tester,
    ) async {
      final PetRepositoryFake repo = PetRepositoryFake(pets: [_bantay]);
      await _open(tester, repo);
      await _menu(tester, 'Move to memorial');

      expect(find.text('Move Bantay to memorial?'), findsOneWidget);
      expect(
        find.text(
          "Bantay's records stay here, read-only. You won't get reminders "
          'for Bantay.',
        ),
        findsOneWidget,
      );
      await _tap(tester, find.text('Move to memorial').last);

      expect(repo.pets.single.passedAway, isTrue);
      expect(find.text('In loving memory of Bantay'), findsOneWidget);
      // Born 2024; moved to the memorial this year (the fake uses now).
      expect(find.text('2024 – ${DateTime.now().year}'), findsOneWidget);
      expect(
        (tester
                    .widget<Container>(
                      find
                          .descendant(
                            of: find.byType(PetAvatar),
                            matching: find.byType(Container),
                          )
                          .first,
                    )
                    .decoration!
                as BoxDecoration)
            .border,
        isA<Border>().having((b) => b.top.color, 'color', passedAwayRing),
      );

      // Memorial: only Remove from memorial and Delete pet.
      await _tap(tester, find.byTooltip('More options'));
      expect(find.text('Edit pet'), findsNothing);
      expect(find.text('Move to memorial'), findsNothing);
      expect(find.text('Delete pet'), findsOneWidget);
      await _tap(tester, find.text('Remove from memorial'));

      expect(repo.pets.single.passedAway, isFalse);
      expect(find.text('Bantay is back with your pets.'), findsOneWidget);
    });

    testWidgets('delete: confirm → back to My pets, hidden, Undo brings it '
        'back', (tester) async {
      final PetRepositoryFake repo = PetRepositoryFake(pets: [_bantay]);
      final GoRouter router = await _open(tester, repo);
      await _menu(tester, 'Delete pet');

      expect(find.text('Delete Bantay?'), findsOneWidget);
      expect(
        find.text(
          "This also deletes Bantay's records. You can undo for 10 seconds.",
        ),
        findsOneWidget,
      );
      // Not pumpAndSettle: the 10 s countdown animates the whole time.
      await tester.tap(find.text('Delete'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(router.routerDelegate.currentConfiguration.uri.path, '/pets');
      expect(find.text('Bantay'), findsNothing);
      expect(find.text('Bantay deleted.'), findsOneWidget);

      await tester.tap(find.textContaining('Undo ('));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Bantay'), findsOneWidget);
      expect(repo.calls['deletePet'], isNull);
    });

    testWidgets('delete for real after 10 s', (tester) async {
      final PetRepositoryFake repo = PetRepositoryFake(pets: [_bantay]);
      await _open(tester, repo);
      await _menu(tester, 'Delete pet');
      await _tap(tester, find.text('Delete'));

      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(repo.calls['deletePet'], 1);
      expect(repo.pets, isEmpty);
    });

    testWidgets('an unknown id: "This pet is no longer here." + Back', (
      tester,
    ) async {
      final GoRouter router = await _open(
        tester,
        PetRepositoryFake(pets: [_bantay]),
        petId: 'nope',
      );
      expect(find.text('This pet is no longer here.'), findsOneWidget);
      await _tap(tester, find.bySemanticsLabel('Back'));
      expect(router.routerDelegate.currentConfiguration.uri.path, '/pets');
    });
  });

  group('memorial banner years', () {
    test('born – memorial year (from passedAwayAt)', () {
      expect(
        MemorialBanner.years(
          _bantay.copyWith(passedAway: true, passedAwayAt: DateTime(2026, 3)),
        ),
        '2024 – 2026',
      );
    });

    test('no birthday: no years line', () {
      expect(
        MemorialBanner.years(
          _bantay.copyWith(
            birthday: null,
            passedAway: true,
            passedAwayAt: DateTime(2026),
          ),
        ),
        isNull,
      );
    });
  });
}
