// fix/small-screen-text: the listed screens must not clip a word, overlap, or
// run off a 360×640 phone at 100% or 200% text, with the real font loaded.
// "No overflow" catches the 200% overlaps/off-edge; the shared FittedTitle /
// MaxTextScale fixes are unit-tested for the 100% clipping.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_fake.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/widgets/responsive_text.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screen.dart';
import '../../helpers/signed_in_account.dart';

final Pet _pet = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  sex: Sex.male,
  weightKg: 12,
  birthday: DateTime(2024, 8, 12),
  createdAt: DateTime(2026, 1, 1),
);

final PetRecord _record = PetRecord(
  id: 'Rec1aaaaaaaaaaaaaaaa',
  petId: _pet.id,
  type: RecordType.vaccine,
  title: 'Anti-rabies',
  dateGiven: DateTime(2026, 10, 21),
  nextDue: DateTime(2027, 10, 21),
  product: 'Rabisin',
  // A long unbroken lot number: at 200% it must not break one letter per line.
  lotNo: 'A1B2C3D4E5F6G7H8',
  clinicName: 'Sample Animal Hospital',
  vetName: 'Dr. A. Santos',
  weightKg: 14.2,
  updatedAt: DateTime(2026, 10, 21),
);

const Clinic _clinic = Clinic(
  id: 'Clin1aaaaaaaaaaaaaaa',
  name: 'Sample Animal Hospital',
  kind: ClinicKind.vet,
  source: ClinicSource.admin,
  lat: 7.075,
  lng: 125.613,
  address: 'Street, Davao City',
  phone: '(082) 000 0000',
  verified: true,
  osmId: 'n123',
);

void main() {
  setUpAll(loadAppFonts);

  group('FittedTitle', () {
    testWidgets('keeps the whole word and never overflows a narrow box', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 80, // far too narrow for the word at this size
                child: FittedTitle(
                  'Notifications',
                  style: AppTextStyles.display.copyWith(fontSize: 28),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Notifications'), findsOneWidget);
      // One line: the word is scaled down, not wrapped per letter.
      final Text text = tester.widget(find.text('Notifications'));
      expect(text.maxLines, 1);
      expect(text.softWrap, false);
    });
  });

  group('MaxTextScale', () {
    testWidgets('caps the applied text scale, leaving smaller scales alone', (
      tester,
    ) async {
      Future<double> scaleInside(double outer) async {
        late double seen;
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(outer)),
            child: MaxTextScale(
              max: 1.3,
              child: Builder(
                builder: (context) {
                  seen = MediaQuery.textScalerOf(context).scale(10) / 10;
                  return const SizedBox();
                },
              ),
            ),
          ),
        );
        return seen;
      }

      expect(await scaleInside(2.0), closeTo(1.3, 0.001));
      expect(await scaleInside(1.1), closeTo(1.1, 0.001));
    });
  });

  testWidgets('Notifications empty state keeps its title in view at 200%', (
    tester,
  ) async {
    await useScreen(tester, textScale: 2.0);
    final GoRouter router = await pumpApp(
      tester,
      reminderRepository: ReminderRepositoryFake(isAllowed: true, shown: true),
    );
    router.pushNamed(AppRouteNames.notifications);
    await tester.pumpAndSettle();
    final Finder title = find.text("You're all caught up");
    expect(title, findsOneWidget);
    // #94: the "caught up" title must be on screen without scrolling.
    final double viewHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(tester.getBottomLeft(title).dy, lessThan(viewHeight));
    expectNoOverflow(tester);
  });

  group('screens fit 360×640', () {
    for (final double scale in const [1.0, 2.0]) {
      final String at = '${(scale * 100).round()}%';

      testWidgets('Welcome at $at', (tester) async {
        await useScreen(tester, textScale: scale);
        await pumpApp(
          tester,
          session: FakeSession(
            status: SessionStatus.signedOut,
            onboardingSeen: false,
          ),
        );
        expectNoOverflow(tester);
        // The first slide's whole headline must sit inside the visible slide
        // (a parent clip wouldn't throw, so check the rect, not just overflow).
        const String headline = "Your pet's vet booklet, now in your pocket";
        final Finder title = find.text(headline);
        expect(title, findsOneWidget);
        final Rect titleRect = tester.getRect(title);
        final Rect slide = tester.getRect(
          find.ancestor(
            of: title,
            matching: find.byType(SingleChildScrollView),
          ),
        );
        expect(titleRect.top, greaterThanOrEqualTo(slide.top - 0.5));
        expect(titleRect.bottom, lessThanOrEqualTo(slide.bottom + 0.5));
      });

      testWidgets('Log in at $at', (tester) async {
        await useScreen(tester, textScale: scale);
        final GoRouter router = await pumpApp(
          tester,
          session: FakeSession(status: SessionStatus.signedOut),
        );
        router.pushNamed(AppRouteNames.logIn);
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });

      testWidgets('Home at $at', (tester) async {
        await useScreen(tester, textScale: scale);
        await pumpApp(tester);
        expectNoOverflow(tester);
      });

      testWidgets('My pets at $at', (tester) async {
        await useScreen(tester, textScale: scale);
        final GoRouter router = await pumpApp(tester);
        router.goNamed(AppRouteNames.pets);
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });

      testWidgets('Notifications at $at', (tester) async {
        await useScreen(tester, textScale: scale);
        final GoRouter router = await pumpApp(tester);
        router.pushNamed(AppRouteNames.notifications);
        await tester.pumpAndSettle();
        expect(find.text('Notifications'), findsWidgets);
        expectNoOverflow(tester);
      });

      testWidgets('Pet details at $at', (tester) async {
        await useScreen(tester, textScale: scale);
        final GoRouter router = await pumpApp(
          tester,
          petRepository: PetRepositoryFake(pets: [_pet]),
        );
        router.goNamed(
          AppRouteNames.petDetails,
          pathParameters: {AppRouteParams.petId: _pet.id},
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });

      testWidgets('Edit pet at $at', (tester) async {
        await useScreen(tester, textScale: scale);
        final GoRouter router = await pumpApp(
          tester,
          petRepository: PetRepositoryFake(pets: [_pet]),
        );
        router.goNamed(
          AppRouteNames.editPet,
          pathParameters: {AppRouteParams.petId: _pet.id},
        );
        await tester.pumpAndSettle();
        // The birthday shows in full, not clipped to "Dec 10, 2…".
        expect(find.textContaining('2024'), findsWidgets);
        expectNoOverflow(tester);
      });

      testWidgets('Record details at $at', (tester) async {
        await useScreen(tester, textScale: scale);
        final account = signedInAccount();
        final GoRouter router = await pumpApp(
          tester,
          petRepository: PetRepositoryFake(pets: [_pet]),
          recordRepository: RecordRepositoryFake(records: [_record]),
          authRepository: account.auth,
          userRepository: account.users,
        );
        router.pushNamed(
          AppRouteNames.recordDetails,
          pathParameters: {
            AppRouteParams.petId: _pet.id,
            AppRouteParams.recordId: _record.id,
          },
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        // At big text the lot number stacks under its label (same left edge)
        // instead of squeezing into a narrow column that breaks it per letter.
        if (scale == 2.0) {
          final Finder lot = find.textContaining(_record.lotNo!);
          for (int i = 0; i < 30 && lot.evaluate().isEmpty; i++) {
            await tester.drag(
              find.byType(Scrollable).first,
              const Offset(0, -300),
            );
            await tester.pumpAndSettle();
          }
          expect(lot, findsOneWidget);
          expect(
            tester.getTopLeft(lot).dx,
            closeTo(tester.getTopLeft(find.text('Vaccine / lot no.')).dx, 0.5),
          );
        }
      });

      testWidgets('Clinic details at $at', (tester) async {
        await useScreen(tester, textScale: scale);
        final GoRouter router = await pumpApp(
          tester,
          clinicRepository: ClinicRepositoryFake(clinics: [_clinic]),
        );
        router.pushNamed(
          AppRouteNames.clinicDetails,
          pathParameters: {AppRouteParams.clinicId: _clinic.id},
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });

      testWidgets('Edit profile at $at', (tester) async {
        await useScreen(tester, textScale: scale);
        final account = signedInAccount();
        final GoRouter router = await pumpApp(
          tester,
          authRepository: account.auth,
          userRepository: account.users,
        );
        router.pushNamed(AppRouteNames.editProfile);
        await tester.pumpAndSettle();
        expect(find.text('Edit profile'), findsWidgets);
        expectNoOverflow(tester);
      });
    }
  });

  testWidgets('Edit pet birthday shows at full size (not shrunk) at 200%', (
    tester,
  ) async {
    const String date = 'Aug 12, 2024';
    Future<double> dateHeightAt(double scale) async {
      await useScreen(tester, textScale: scale);
      final GoRouter router = await pumpApp(
        tester,
        petRepository: PetRepositoryFake(pets: [_pet]),
      );
      router.goNamed(
        AppRouteNames.editPet,
        pathParameters: {AppRouteParams.petId: _pet.id},
      );
      await tester.pumpAndSettle();
      expect(find.text(date), findsOneWidget);
      return tester.getRect(find.text(date)).height;
    }

    final double h100 = await dateHeightAt(1.0);
    final double h200 = await dateHeightAt(2.0);
    // The date is never scaled down: at 200% it paints at least as tall as at
    // 100% (the old FittedBox shrank it to ~0.43).
    expect(h200, greaterThanOrEqualTo(h100));
    // And it is not clipped to "Aug 12, 2…": the stacked full-width field fits.
    final RenderParagraph paragraph = tester.renderObject(find.text(date));
    expect(paragraph.didExceedMaxLines, isFalse);
  });
}
