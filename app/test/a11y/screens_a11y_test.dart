import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/clinic.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/clinic/clinic_repository_fake.dart';
import 'package:furkeeper/data/repositories/guide/guide_repository_fake.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';

import '../helpers/fake_session.dart';
import '../helpers/pump_app.dart';

/// F26: accessibility sweep over the main screens. Every screen is pumped
/// with fakes and checked against Flutter's three guidelines:
/// tap target size, labelled tap targets and text contrast.
///
/// Findings on 2026-12-01 (all 25 screens) were three shared causes, fixed in
/// F27: the SOS pill and the round header/Back buttons were 44 dp tall, and
/// the selected bottom-nav label was white-ish teal at 3.74:1.
/// A case that fails from here on is a regression, not a known problem.

/// Dates are relative to today (X4): a fixed next-due date flips the pet card
/// from "due" to "overdue" the day after it passes.
final DateTime _now = DateTime.now();
final DateTime _today = DateTime(_now.year, _now.month, _now.day);

final Pet _bantay = Pet(
  id: 'Pet1aaaaaaaaaaaaaaaa',
  name: 'Bantay',
  species: Species.dog,
  breed: 'Aspin',
  birthday: DateTime(2023, 5, 1),
  weightKg: 12.5,
  createdAt: DateTime(2026, 1, 1),
);

final PetRecord _deworming = PetRecord(
  id: 'Rec1aaaaaaaaaaaaaaaa',
  petId: _bantay.id,
  type: RecordType.deworming,
  title: 'Deworming',
  dateGiven: _today.subtract(const Duration(days: 93)),
  nextDue: _today.add(const Duration(days: 3)),
  product: 'Drontal',
);

final Clinic _clinic = Clinic(
  id: 'Clinic1aaaaaaaaaaaaa',
  name: 'Sample Animal Hospital',
  kind: ClinicKind.vet,
  source: ClinicSource.admin,
  lat: 7.07,
  lng: 125.60,
  address: 'Street, Davao City',
  phone: '082 123 4567',
  open247: true,
  verified: true,
  lastChecked: DateTime(2026, 11, 1),
  species: const ['dog', 'cat'],
);

({UserRepositoryFake users, AuthRepositoryFake auth}) _account() {
  final UserRepositoryFake users = UserRepositoryFake(
    profiles: {
      'u1': UserProfile(
        name: 'Joshua Malicse',
        email: 'joshua@example.com',
        policyVersion: currentPolicyVersion,
        city: 'Davao City',
        petCount: 1,
      ),
    },
  );
  final AuthRepositoryFake auth = AuthRepositoryFake(
    users: users,
    signedIn: AppUser(
      uid: 'u1',
      email: 'joshua@example.com',
      emailVerified: true,
      providerIds: const ['password'],
    ),
  );
  return (users: users, auth: auth);
}

/// Pumps a screen and returns its router.
Future<GoRouter> _pump(
  WidgetTester tester, {
  SessionState? session,
  String? go,
  String? pushName,
  Map<String, String> pathParameters = const {},
  Map<String, String> queryParameters = const {},
  List<Pet> pets = const [],
  List<PetRecord> records = const [],
  List<Clinic> clinics = const [],
  bool signedIn = false,
  bool connected = true,
}) async {
  final ({UserRepositoryFake users, AuthRepositoryFake auth}) account =
      _account();
  final GoRouter router = await pumpApp(
    tester,
    session: session ?? FakeSession(),
    petRepository: PetRepositoryFake(pets: pets),
    recordRepository: RecordRepositoryFake(records: records),
    clinicRepository: ClinicRepositoryFake(clinics: clinics),
    guideRepository: GuideRepositoryFake(),
    notificationRepository: connected
        ? NotificationRepositoryFake()
        : NotificationRepositoryFake(),
    userRepository: signedIn ? account.users : null,
    authRepository: signedIn ? account.auth : null,
    settle: false,
  );
  if (go != null) {
    router.go(go);
  } else if (pushName != null) {
    router.pushNamed(
      pushName,
      pathParameters: pathParameters,
      queryParameters: queryParameters,
    );
  }
  await tester.pumpAndSettle();
  return router;
}

/// Runs the three guidelines. F27 made the shared widgets meet them, so a
/// failure here is a real regression: the test fails instead of skipping.
Future<void> _checkA11y(WidgetTester tester, {required String screen}) async {
  final SemanticsHandle handle = tester.ensureSemantics();
  try {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  } finally {
    handle.dispose();
  }
}

void main() {
  testWidgets('screen 1 Splash', (tester) async {
    await _pump(tester, go: AppPaths.splash);
    await _checkA11y(tester, screen: 'Splash');
  });

  testWidgets('screen 2 Welcome', (tester) async {
    await _pump(
      tester,
      go: AppPaths.welcome,
      session: FakeSession(status: SessionStatus.signedOut),
    );
    await _checkA11y(tester, screen: 'Welcome');
  });

  testWidgets('screen 3 Log in', (tester) async {
    await _pump(
      tester,
      go: AppPaths.logIn,
      session: FakeSession(status: SessionStatus.signedOut),
    );
    await _checkA11y(tester, screen: 'Log in');
  });

  testWidgets('screen 4 Sign up', (tester) async {
    await _pump(
      tester,
      go: AppPaths.signUp,
      session: FakeSession(status: SessionStatus.signedOut),
    );
    await _checkA11y(tester, screen: 'Sign up');
  });

  testWidgets('screen 5 Consent', (tester) async {
    await _pump(
      tester,
      go: AppPaths.consent,
      session: FakeSession(status: SessionStatus.signedOut),
    );
    await _checkA11y(tester, screen: 'Consent');
  });

  testWidgets('screen 6 Home with pets', (tester) async {
    await _pump(
      tester,
      pets: [_bantay],
      records: [_deworming],
      session: FakeSession(hasProfile: true, profileName: 'Joshua Malicse'),
    );
    await _checkA11y(tester, screen: 'Home');
  });

  testWidgets('screen 7 Pets list', (tester) async {
    await _pump(
      tester,
      pets: [_bantay],
      records: [_deworming],
      go: AppPaths.pets,
    );
    await _checkA11y(tester, screen: 'Pets');
  });

  testWidgets('page 8 Pet details', (tester) async {
    await _pump(
      tester,
      pets: [_bantay],
      records: [_deworming],
      pushName: AppRouteNames.petDetails,
      pathParameters: {AppRouteParams.petId: _bantay.id},
    );
    await _checkA11y(tester, screen: 'Pet details');
  });

  testWidgets('page 10 New record', (tester) async {
    await _pump(
      tester,
      pets: [_bantay],
      pushName: AppRouteNames.addRecord,
      queryParameters: {AppRouteParams.petQuery: _bantay.id},
    );
    await _checkA11y(tester, screen: 'New record');
  });

  testWidgets('page 25 Record details', (tester) async {
    await _pump(
      tester,
      pets: [_bantay],
      records: [_deworming],
      pushName: AppRouteNames.recordDetails,
      pathParameters: {
        AppRouteParams.petId: _bantay.id,
        AppRouteParams.recordId: _deworming.id,
      },
    );
    await _checkA11y(tester, screen: 'Record details');
  });

  testWidgets('page 11 Vets', (tester) async {
    await _pump(tester, clinics: [_clinic], go: AppPaths.vets);
    await _checkA11y(tester, screen: 'Vets');
  });

  testWidgets('page 12 Clinic details', (tester) async {
    await _pump(
      tester,
      clinics: [_clinic],
      pushName: AppRouteNames.clinicDetails,
      pathParameters: {AppRouteParams.clinicId: _clinic.id},
    );
    await _checkA11y(tester, screen: 'Clinic details');
  });

  testWidgets('page 24 Notifications', (tester) async {
    await _pump(tester, go: AppPaths.notifications);
    await _checkA11y(tester, screen: 'Notifications');
  });

  testWidgets('page 17 Allow notifications', (tester) async {
    await _pump(tester, pushName: AppRouteNames.allowNotifications);
    await _checkA11y(tester, screen: 'Allow notifications');
  });

  testWidgets('page 11 Profile', (tester) async {
    await _pump(tester, go: AppPaths.profile, signedIn: true);
    await _checkA11y(tester, screen: 'Profile');
  });

  testWidgets('page 30 Edit profile', (tester) async {
    await _pump(tester, pushName: AppRouteNames.editProfile, signedIn: true);
    await _checkA11y(tester, screen: 'Edit profile');
  });

  testWidgets('page 28 Privacy and your data', (tester) async {
    await _pump(tester, pushName: AppRouteNames.privacyData, signedIn: true);
    await _checkA11y(tester, screen: 'Privacy and your data');
  });

  testWidgets('page 25 Delete account', (tester) async {
    await _pump(tester, pushName: AppRouteNames.deleteAccount, signedIn: true);
    await _checkA11y(tester, screen: 'Delete account');
  });

  testWidgets('page 31 Pet care guide', (tester) async {
    await _pump(tester, pushName: AppRouteNames.guide);
    await _checkA11y(tester, screen: 'Pet care guide');
  });

  testWidgets('page 12 Report a problem', (tester) async {
    await _pump(tester, pushName: AppRouteNames.reportProblem);
    await _checkA11y(tester, screen: 'Report a problem');
  });

  testWidgets('page 26 My reports', (tester) async {
    await _pump(tester, pushName: AppRouteNames.myReports);
    await _checkA11y(tester, screen: 'My reports');
  });

  testWidgets('page 27 Send feedback', (tester) async {
    await _pump(tester, pushName: AppRouteNames.sendFeedback);
    await _checkA11y(tester, screen: 'Send feedback');
  });

  testWidgets('page 20 Choose your Buddy', (tester) async {
    await _pump(tester, pushName: AppRouteNames.chooseBuddy);
    await _checkA11y(tester, screen: 'Choose your Buddy');
  });

  testWidgets('page 21 Buddy playground', (tester) async {
    await _pump(tester, pushName: AppRouteNames.buddyPlayground);
    await _checkA11y(tester, screen: 'Buddy playground');
  });

  testWidgets('page 24 Share with vet', (tester) async {
    await _pump(
      tester,
      pets: [_bantay],
      records: [_deworming],
      pushName: AppRouteNames.shareRecord,
      pathParameters: {
        AppRouteParams.petId: _bantay.id,
        AppRouteParams.recordId: _deworming.id,
      },
      signedIn: true,
    );
    await _checkA11y(tester, screen: 'Share with vet');
  });
}
