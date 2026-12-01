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

import '../helpers/fake_export_service.dart';
import '../helpers/pump_app.dart';

/// F25: the Share with vet PDF steps of docs/handoff/Final_phone_check.md.
/// The Android share sheet, saving the file and `adb` checks need a real
/// phone.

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
);

({UserRepositoryFake users, AuthRepositoryFake auth}) _account({
  bool verified = true,
  String? phone,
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

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<GoRouter> _open(
  WidgetTester tester, {
  bool verified = true,
  String? phone,
  FakeFileShareService? share,
}) async {
  final ({UserRepositoryFake users, AuthRepositoryFake auth}) account =
      _account(verified: verified, phone: phone);
  final GoRouter router = await pumpApp(
    tester,
    petRepository: PetRepositoryFake(pets: [_bantay]),
    recordRepository: RecordRepositoryFake(records: [_rabies]),
    userRepository: account.users,
    authRepository: account.auth,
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

void main() {
  testWidgets('Share-1 the include chips start on with the phone hidden', (
    tester,
  ) async {
    await _open(tester);

    expect(find.text(ShareRecordScreen.title), findsOneWidget);
    expect(find.text(ShareRecordScreen.includeHeading), findsOneWidget);
    expect(find.text('Pet info'), findsOneWidget);
    expect(find.text('Vaccines · 1'), findsOneWidget);
    expect(find.text(ShareRecordScreen.emojiNote), findsOneWidget);
    // No phone saved → no phone switch.
    expect(find.text('My phone number'), findsNothing);
  });

  testWidgets('Share-2 an unverified email refuses to share', (tester) async {
    final FakeFileShareService share = FakeFileShareService();
    await _open(tester, verified: false, share: share);

    expect(find.text(ShareRecordScreen.verifyText), findsWidgets);
    expect(find.text(ShareRecordScreen.resendLabel), findsWidgets);
    expect(share.sharedBytes, isEmpty);
  });

  testWidgets('Share-3 Share PDF builds a PDF and opens the share sheet', (
    tester,
  ) async {
    final FakeFileShareService share = FakeFileShareService();
    await _open(tester, share: share);

    await _tap(tester, find.byType(PrimaryButton));

    expect(share.sharedBytes, hasLength(1));
    expect(share.sharedBytes.single.fileName, startsWith('furkeeper-records-'));
    expect(share.sharedBytes.single.fileName, endsWith('.pdf'));
    expect(share.sharedBytes.single.mimeType, 'application/pdf');
  });

  testWidgets('Share-4 with a phone saved the switch can include it', (
    tester,
  ) async {
    await _open(tester, phone: '+63 917 123 4521');

    expect(find.text('My phone number'), findsOneWidget);
    expect(find.text(ShareRecordScreen.phoneHelper), findsOneWidget);
  });
}
