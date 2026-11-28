import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/records/share_record_screen.dart';
import 'package:furkeeper/ui/share/widgets/pdf_preview.dart';

import '../../helpers/fake_export_service.dart';
import '../../helpers/fake_share_pdf_renderer.dart';
import '../../helpers/pump_app.dart';

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  sex: Sex.male,
  weightKg: 14.2,
  createdAt: DateTime(2026, 1, 1),
);

final PetRecord _rabies = PetRecord(
  id: 'Rec1aaaaaaaaaaaaaaaa',
  petId: _bantay.id,
  type: RecordType.vaccine,
  title: 'Anti-rabies',
  dateGiven: DateTime(2026, 10, 21),
  nextDue: DateTime(2027, 10, 21),
  product: 'Rabisin',
  clinicName: 'Sample Animal Hospital',
  updatedAt: DateTime(2026, 10, 21),
);

final PetRecord _deworm = PetRecord(
  id: 'Rec2aaaaaaaaaaaaaaaa',
  petId: _bantay.id,
  type: RecordType.deworming,
  title: 'Pyrantel',
  dateGiven: DateTime(2026, 7, 30),
  nextDue: DateTime(2026, 10, 30),
  updatedAt: DateTime(2026, 7, 30),
);

({UserRepositoryFake users, AuthRepositoryFake auth}) _account({
  String? phone,
  bool verified = true,
}) {
  final UserRepositoryFake users = UserRepositoryFake(
    profiles: {
      'u1': UserProfile(
        name: 'Joshua Malicse',
        email: 'joshua@example.com',
        policyVersion: currentPolicyVersion,
        phone: phone,
        city: 'Davao City',
      ),
    },
  );
  final AuthRepositoryFake auth = AuthRepositoryFake(
    users: users,
    signedIn: AppUser(
      uid: 'u1',
      email: 'joshua@example.com',
      emailVerified: verified,
      providerIds: const ['password'],
    ),
  );
  return (users: users, auth: auth);
}

void main() {
  Future<GoRouter> open(
    WidgetTester tester, {
    PetRepositoryFake? pets,
    RecordRepositoryFake? records,
    UserRepositoryFake? users,
    AuthRepositoryFake? auth,
    FakeSharePdfRenderer? renderer,
    FakeFileShareService? share,
  }) async {
    final ({UserRepositoryFake users, AuthRepositoryFake auth}) account =
        users == null || auth == null ? _account() : (users: users, auth: auth);
    final GoRouter router = await pumpApp(
      tester,
      petRepository: pets ?? PetRepositoryFake(pets: [_bantay]),
      recordRepository:
          records ?? RecordRepositoryFake(records: [_rabies, _deworm]),
      userRepository: account.users,
      authRepository: account.auth,
      sharePdfRenderer: renderer,
      fileShareService: share,
    );
    router.pushNamed(
      AppRouteNames.shareRecord,
      pathParameters: {
        AppRouteParams.petId: _bantay.id,
        AppRouteParams.recordId: _rabies.id,
      },
    );
    await tester.pumpAndSettle();
    return router;
  }


  /// Taps a control that may be below the fold (the page scrolls).
  Future<void> tapText(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('the preview and the switch chips show what goes in the PDF', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await open(tester);

    expect(find.text(ShareRecordScreen.title), findsOneWidget);
    expect(find.text("Bantay's health record"), findsOneWidget);
    expect(find.byType(PdfPreview), findsOneWidget);
    expect(find.text(PdfPreview.pageChip), findsOneWidget);
    expect(find.text('1 page · PDF'), findsNothing);

    // Pet info line and one chip per record section, with counts.
    expect(find.text('Pet info'), findsOneWidget);
    expect(find.text('Vaccines · 1'), findsOneWidget);
    expect(find.text('Deworming · 1'), findsOneWidget);
    expect(find.text('Other records · 0'), findsOneWidget);
    expect(find.text('Weight · 0'), findsOneWidget);

    // The preview holds the same strings the PDF gets.
    expect(find.text('Bantay'), findsWidgets);
    expect(find.text('Dog · Aspin · Male · 14.2 kg'), findsOneWidget);
    expect(find.text('VACCINES'), findsOneWidget);
    expect(find.text('Anti-rabies'), findsOneWidget);
    expect(find.text('Next due Oct 21, 2027'), findsOneWidget);
    expect(find.text('DEWORMING'), findsOneWidget);
    expect(find.text('Pyrantel'), findsOneWidget);

    expect(find.text(ShareRecordScreen.emojiNote), findsOneWidget);
    expect(find.text(ShareRecordScreen.shareLabel), findsOneWidget);
  });

  testWidgets('turning a part off takes it out of the preview', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await open(tester);

    await tapText(tester, find.text('Deworming · 1'));

    expect(find.text('DEWORMING'), findsNothing);
    expect(find.text('Pyrantel'), findsNothing);
    expect(find.text('VACCINES'), findsOneWidget);

    // And back on.
    await tapText(tester, find.text('Deworming · 1'));
    expect(find.text('DEWORMING'), findsOneWidget);
  });

  testWidgets('Share PDF renders and opens the share sheet', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final FakeSharePdfRenderer renderer = FakeSharePdfRenderer();
    final FakeFileShareService share = FakeFileShareService();
    await open(tester, renderer: renderer, share: share);

    await tapText(tester, find.text(ShareRecordScreen.shareLabel));

    expect(renderer.rendered, hasLength(1));
    expect(renderer.rendered.single.petName, 'Bantay');
    expect(renderer.rendered.single.ownerLine, 'Owner: Joshua Malicse');
    expect(renderer.rendered.single.sections, hasLength(2));

    expect(share.sharedBytes, hasLength(1));
    expect(
      share.sharedBytes.single.fileName,
      matches(RegExp(r'^furkeeper-records-\d{4}-\d{2}-\d{2}\.pdf$')),
    );
    expect(share.sharedBytes.single.mimeType, 'application/pdf');
    expect(share.sharedBytes.single.bytes, isNotEmpty);
    expect(find.text(ShareRecordScreen.sharedMessage), findsWidgets);
  });

  testWidgets('nothing picked turns Share PDF off', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final FakeSharePdfRenderer renderer = FakeSharePdfRenderer();
    await open(tester, renderer: renderer);

    // Every part off (the empty sections are on by default too).
    for (final String label in [
      'Pet info',
      'Vaccines · 1',
      'Deworming · 1',
      'Other records · 0',
      'Weight · 0',
    ]) {
      await tapText(tester, find.text(label));
    }

    expect(
      tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed,
      isNull,
    );
    await tapText(tester, find.text(ShareRecordScreen.shareLabel));
    expect(renderer.rendered, isEmpty);
  });

  testWidgets('the phone switch is only there with a phone, off by default', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ({UserRepositoryFake users, AuthRepositoryFake auth}) noPhone =
        _account();
    await open(tester, users: noPhone.users, auth: noPhone.auth);

    expect(find.text(ShareRecordScreen.phoneHelper), findsNothing);
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('turning the phone on adds it to the PDF owner line', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ({UserRepositoryFake users, AuthRepositoryFake auth}) withPhone =
        _account(phone: '0917 123 4521');
    final FakeSharePdfRenderer renderer = FakeSharePdfRenderer();
    final FakeFileShareService share = FakeFileShareService();
    await open(
      tester,
      users: withPhone.users,
      auth: withPhone.auth,
      renderer: renderer,
      share: share,
    );

    expect(find.text(ShareRecordScreen.phoneHelper), findsOneWidget);

    await tapText(tester, find.byType(Switch));
    expect(
      tester.widget<Switch>(find.byType(Switch)).value,
      isTrue,
    );

    await tapText(tester, find.text(ShareRecordScreen.shareLabel));

    expect(
      renderer.rendered.single.ownerLine,
      'Owner: Joshua Malicse · 0917 123 4521',
    );
  });

  testWidgets('unverified email shows the BR-04 notice and Resend', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ({UserRepositoryFake users, AuthRepositoryFake auth}) unverified =
        _account(verified: false);
    await open(tester, users: unverified.users, auth: unverified.auth);

    expect(find.text(ShareRecordScreen.verifyText), findsOneWidget);
    expect(find.text(ShareRecordScreen.resendLabel), findsOneWidget);

    await tapText(tester, find.text(ShareRecordScreen.resendLabel));
    expect(unverified.auth.calls['resendVerificationEmail'], 1);
  });

  testWidgets('a deleted pet says it is no longer here', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await open(tester, pets: PetRepositoryFake());

    expect(find.text(ShareRecordScreen.missingText), findsOneWidget);
    expect(find.text(ShareRecordScreen.shareLabel), findsNothing);
  });
}
