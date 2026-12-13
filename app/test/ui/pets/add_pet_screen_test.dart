import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/ui/home/home_screen.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/auth/verify_email_sheet.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/pets/add_pet_screen.dart';
import 'package:furkeeper/ui/pets/pet_form_screen.dart';
import 'package:furkeeper/ui/pets/pet_form_viewmodel.dart';

import '../../helpers/fake_pet_photo_service.dart';
import '../../helpers/pump_app.dart';

const String _dog = '🐶';

class _App {
  final PetRepositoryFake repo = PetRepositoryFake();
  final List<String> events = [];
  late final FakePetPhotoService photos = FakePetPhotoService(events);
  late GoRouter router;

  /// Home, then Add pet: pushed (normal) or first-time (as Consent does).
  Future<void> open(
    WidgetTester tester, {
    bool firstTime = false,
    bool verifyEmail = false,
  }) async {
    router = await pumpApp(
      tester,
      petRepository: repo,
      petPhotoService: photos,
    );
    if (firstTime) {
      router.goNamed(
        AppRouteNames.addPet,
        extra: AddPetFirstTime(verifyEmail: verifyEmail),
      );
    } else {
      router.pushNamed(AppRouteNames.addPet);
    }
    await tester.pumpAndSettle();
  }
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

FilledButton _saveButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byType(FilledButton));

Future<void> _fillMinimum(WidgetTester tester) async {
  await tester.enterText(_field('Name'), 'Kaido');
  await _tap(tester, find.text('Dog'));
}

void main() {
  group('modes', () {
    testWidgets('first-time: Mochi bubble, Skip, "Add your first pet"', (
      tester,
    ) async {
      await _App().open(tester, firstTime: true);

      expect(find.text(PetFormScreen.bubbleText), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
      expect(find.text('Add your first pet'), findsOneWidget);
      expect(find.bySemanticsLabel('Back'), findsNothing);
      expect(find.text('Save pet'), findsOneWidget);
      // Allergies & conditions is now on Add too (Dec 13 phone test).
      expect(find.text('Allergies & conditions'), findsOneWidget);
    });

    testWidgets('normal: Back, "Add a pet", no bubble, no Skip', (
      tester,
    ) async {
      await _App().open(tester);

      expect(find.text('Add a pet'), findsOneWidget);
      expect(find.bySemanticsLabel('Back'), findsOneWidget);
      expect(find.text(PetFormScreen.bubbleText), findsNothing);
      expect(find.text('Skip'), findsNothing);
    });

    testWidgets('the Verify sheet opens only for first-time + email sign-up', (
      tester,
    ) async {
      await _App().open(tester, firstTime: true, verifyEmail: true);
      expect(find.text(VerifyEmailSheet.title), findsOneWidget);
    });

    testWidgets('no Verify sheet for a Google sign-up', (tester) async {
      await _App().open(tester, firstTime: true);
      expect(find.text(VerifyEmailSheet.title), findsNothing);
    });
  });

  group('fields', () {
    testWidgets('spec 5 sizes: Save 56, photo 80, Sex 52, parents 46', (
      tester,
    ) async {
      await _App().open(tester);

      expect(tester.getSize(find.byType(FilledButton)).height, 56);
      expect(
        tester.getSize(find.bySemanticsLabel('Add pet photo')),
        const Size(80, 80),
      );
      expect(
        tester
            .getSize(
              find
                  .ancestor(
                    of: find.text('Male'),
                    matching: find.byType(Container),
                  )
                  .last,
            )
            .height,
        52,
      );
      final Size mother = tester.getSize(
        find.descendant(
          of: find.widgetWithText(AppTextField, 'Mother'),
          matching: find.byType(InputDecorator),
        ),
      );
      expect(mother.height, greaterThanOrEqualTo(46));
      expect(mother.height, lessThan(52));
    });

    testWidgets('Save is disabled until there is a name and a species', (
      tester,
    ) async {
      await _App().open(tester);
      expect(_saveButton(tester).onPressed, isNull);

      await tester.enterText(_field('Name'), 'Kaido');
      await tester.pump();
      expect(_saveButton(tester).onPressed, isNull);

      await _tap(tester, find.text('Cat'));
      expect(_saveButton(tester).onPressed, isNotNull);
    });

    testWidgets('the name stops at 30 UTF-16 units (15 × 🐶)', (tester) async {
      await _App().open(tester);
      await tester.enterText(_field('Name'), _dog * 16);
      await tester.pump();

      expect(
        tester.widget<TextField>(_field('Name')).controller!.text,
        _dog * 15,
      );
    });

    testWidgets('"Other" reveals the "What kind of pet?" field (required)', (
      tester,
    ) async {
      final _App app = _App();
      await app.open(tester);
      expect(find.text('What kind of pet?'), findsNothing);

      await tester.enterText(_field('Name'), 'Pip');
      await _tap(tester, find.text('Other'));
      expect(find.text('What kind of pet?'), findsOneWidget);
      // Required: a name and Other but no kind keeps Save off.
      expect(_saveButton(tester).onPressed, isNull);

      await tester.enterText(_field('What kind of pet?'), 'Guinea pig');
      await tester.pump();
      expect(_saveButton(tester).onPressed, isNotNull);

      await _tap(tester, find.text('Save pet'));
      expect(app.repo.pets.single.species, Species.other);
      expect(app.repo.pets.single.otherSpecies, 'Guinea pig');
    });

    testWidgets('switching off "Other" hides and clears the kind', (
      tester,
    ) async {
      await _App().open(tester);
      await _tap(tester, find.text('Other'));
      await tester.enterText(_field('What kind of pet?'), 'Guinea pig');
      await tester.pump();

      await _tap(tester, find.text('Dog'));
      expect(find.text('What kind of pet?'), findsNothing);

      await _tap(tester, find.text('Other'));
      expect(
        tester.widget<TextField>(_field('What kind of pet?')).controller!.text,
        '',
      );
    });

    testWidgets('"Not sure" hides the parents and shows the note', (
      tester,
    ) async {
      await _App().open(tester);
      expect(find.text('Mother'), findsOneWidget);

      await _tap(tester, find.text('Not sure'));

      expect(find.text('Mother'), findsNothing);
      expect(find.text('Father'), findsNothing);
      expect(find.text(PetFormScreen.notSureNote), findsOneWidget);
    });

    testWidgets('the birthday picker opens in year mode, on today − 2 years', (
      tester,
    ) async {
      await _App().open(tester);

      await _tap(tester, find.bySemanticsLabel('Birthday, not set'));

      // DatePickerMode.year shows the year grid (YearPicker), not the day
      // grid, and the default year (today − 2) is a selectable year.
      expect(find.byType(YearPicker), findsOneWidget);
      final int defaultYear = DateTime.now().year - 2;
      expect(find.widgetWithText(YearPicker, '$defaultYear'), findsOneWidget);
    });

    testWidgets('a wrong weight shows the error after Save', (tester) async {
      final _App app = _App();
      await app.open(tester);
      await _fillMinimum(tester);
      await tester.enterText(_field('Weight (kg)'), '151');

      await _tap(tester, find.text('Save pet'));

      expect(find.text('Enter a weight from 0.05 to 150 kg.'), findsOneWidget);
      expect(app.repo.pets, isEmpty);
    });

    testWidgets('Weight: no letters or second dot (AUDIT H1)', (tester) async {
      final _App app = _App();
      await app.open(tester);
      String weight() =>
          tester.widget<TextField>(_field('Weight (kg)')).controller!.text;
      await tester.enterText(_field('Weight (kg)'), '12,5');
      expect(weight(), '12,5');
      await tester.enterText(_field('Weight (kg)'), '12,5a');
      expect(weight(), '12,5');
      await tester.enterText(_field('Weight (kg)'), '12,5.1');
      expect(weight(), '12,5');
      await tester.enterText(_field('Weight (kg)'), 'abc');
      expect(weight(), '12,5');
    });

    testWidgets('the photo circle opens Take photo / Choose from gallery', (
      tester,
    ) async {
      final _App app = _App();
      await app.open(tester);

      await _tap(tester, find.bySemanticsLabel('Add pet photo'));

      expect(find.text('Take photo'), findsOneWidget);
      expect(find.text('Choose from gallery'), findsOneWidget);
      expect(find.text('Remove photo'), findsNothing);

      app.photos.next = const PreparedPhoto('missing.jpg');
      await _tap(tester, find.text('Choose from gallery'));
      expect(app.events, ['pick']);
      expect(find.text(PetFormScreen.photoHelp), findsOneWidget);
    });
  });

  // X6: the 48 dp chips and Sex segments must still fit a small phone and
  // big text: the chips wrap, nothing overflows (a RenderFlex overflow
  // throws in tests).
  group('small phone and big text (X6)', () {
    Future<void> openAt(WidgetTester tester, {double textScale = 1}) async {
      tester.view
        ..physicalSize = const Size(360, 640)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _App().open(tester);
    }

    Future<void> expectFits(WidgetTester tester) async {
      expect(tester.takeException(), isNull);
      // The 7 species chips wrap onto more than one line.
      expect(
        tester.getTopLeft(find.text('Other')).dy,
        greaterThan(tester.getTopLeft(find.text('Dog')).dy),
      );
      // Scroll down through the whole form to Save.
      await tester.ensureVisible(find.text('Save pet'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final String sex in ['Male', 'Female']) {
        final Finder segment = find.ancestor(
          of: find.text(sex),
          matching: find.byType(GestureDetector),
        );
        expect(tester.getSize(segment.first).height, greaterThanOrEqualTo(48));
      }
    }

    testWidgets('360×640: no overflow, chips wrap, Sex segments ≥ 48', (
      tester,
    ) async {
      await openAt(tester);
      await expectFits(tester);
    });

    testWidgets('text scale 1.3: no overflow, chips wrap', (tester) async {
      await openAt(tester, textScale: 1.3);
      await expectFits(tester);
    });
  });

  group('save', () {
    testWidgets('first-time: Save pet → Home', (tester) async {
      final _App app = _App();
      await app.open(tester, firstTime: true);
      await _fillMinimum(tester);

      await _tap(tester, find.text('Save pet'));

      expect(app.repo.pets.single.name, 'Kaido');
      expect(app.repo.pets.single.species, Species.dog);
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('normal: Save pet → back to where Add was opened', (
      tester,
    ) async {
      final _App app = _App();
      await app.open(tester);
      await _fillMinimum(tester);

      await _tap(tester, find.text('Save pet'));

      expect(app.repo.pets, hasLength(1));
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(app.router.canPop(), isFalse);
    });

    testWidgets('offline save: the snackbar stays after leaving', (
      tester,
    ) async {
      final _App app = _App();
      app.repo.pendingSync = true;
      await app.open(tester, firstTime: true);
      await _fillMinimum(tester);

      await _tap(tester, find.text('Save pet'));

      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.text(PetFormViewModel.pendingSyncMessage), findsOneWidget);
    });

    testWidgets('busy while saving; double taps do nothing', (tester) async {
      final _App app = _App();
      app.repo.gate = Completer<void>();
      await app.open(tester);
      await _fillMinimum(tester);

      await tester.ensureVisible(find.text('Save pet'));
      await tester.tap(find.text('Save pet'));
      await tester.pump();

      expect(find.bySemanticsLabel('Please wait'), findsOneWidget);
      await tester.tap(find.byType(FilledButton), warnIfMissed: false);
      await tester.pump();

      app.repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(app.repo.calls['addPet'], 1);
    });

    testWidgets('a repository error shows above the button', (tester) async {
      final _App app = _App();
      await app.open(tester);
      await _fillMinimum(tester);
      app.repo.failNext = PetError.limitReached;

      await _tap(tester, find.text('Save pet'));

      expect(
        find.text(
          'You can have up to 20 pets, including pets in the memorial.',
        ),
        findsOneWidget,
      );
      expect(find.text('Add a pet'), findsOneWidget);
    });
  });

  group('leaving ("Discard changes?")', () {
    testWidgets('Skip on a clean form → Home, no dialog', (tester) async {
      await _App().open(tester, firstTime: true);
      await _tap(tester, find.text('Skip'));

      expect(find.text('Discard changes?'), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('Skip on a dirty form asks; Keep editing stays', (
      tester,
    ) async {
      await _App().open(tester, firstTime: true);
      await tester.enterText(_field('Breed'), 'Aspin');
      await tester.pump();
      await _tap(tester, find.text('Skip'));

      expect(find.text('Discard changes?'), findsOneWidget);
      await _tap(tester, find.text('Keep editing'));
      expect(find.text('Add your first pet'), findsOneWidget);
    });

    testWidgets('Discard drops the temp photo and leaves', (tester) async {
      final _App app = _App();
      await app.open(tester);
      app.photos.next = const PreparedPhoto('missing.jpg');
      await _tap(tester, find.bySemanticsLabel('Add pet photo'));
      await _tap(tester, find.text('Take photo'));

      await _tap(tester, find.bySemanticsLabel('Back'));
      await _tap(tester, find.text('Discard'));

      expect(app.events, contains('discard missing.jpg'));
      expect(find.byType(HomeScreen), findsOneWidget);
    });

    testWidgets('system back on a dirty form asks too', (tester) async {
      await _App().open(tester);
      await tester.enterText(_field('Name'), 'Kaido');
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Discard changes?'), findsOneWidget);
    });

    testWidgets('system back on a clean form leaves', (tester) async {
      await _App().open(tester);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
    });
  });
}
