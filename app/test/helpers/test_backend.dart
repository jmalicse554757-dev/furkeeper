import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/auth/auth_repository_firebase.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_firestore.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';

import 'fake_services.dart';

/// The real repositories and session over fake services: the whole data
/// layer runs, but nothing touches the network.
class TestBackend {
  TestBackend({bool onboardingSeen = true}) {
    users = UserRepositoryFirestore(service: firestore);
    auth = AuthRepositoryFirebase(
      auth: authService,
      google: google,
      users: users,
    );
    onboarding = OnboardingRepositoryFake(seen: onboardingSeen);
  }

  final FakeAuthService authService = FakeAuthService();
  final FakeGoogleSignInService google = FakeGoogleSignInService();
  final FakeUserFirestoreService firestore = FakeUserFirestoreService();
  late final UserRepositoryFirestore users;
  late final AuthRepositoryFirebase auth;
  late final OnboardingRepositoryFake onboarding;

  /// A session over this backend, disposed after the test.
  SessionViewModel session() {
    final SessionViewModel session = SessionViewModel(
      authRepository: auth,
      userRepository: users,
      onboardingRepository: onboarding,
    );
    addTearDown(session.dispose);
    return session;
  }
}
