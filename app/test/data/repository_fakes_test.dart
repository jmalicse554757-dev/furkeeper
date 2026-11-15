import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';
import 'package:furkeeper/utils/result.dart';

/// The in-memory fakes in lib/ behave like the real repositories, so
/// screens built on them in 2D act the same later.
void main() {
  late UserRepositoryFake users;
  late AuthRepositoryFake auth;
  late SessionViewModel session;

  setUp(() {
    users = UserRepositoryFake();
    auth = AuthRepositoryFake(users: users);
    session = SessionViewModel(
      authRepository: auth,
      userRepository: users,
      onboardingRepository: OnboardingRepositoryFake(seen: true),
    );
    addTearDown(session.dispose);
  });

  test('sign up → ready, with privacy defaults', () async {
    await pumpEventQueue();
    expect(session.status, SessionStatus.signedOut);

    final Result<void> result = await auth.signUpWithEmail(
      name: 'Ana',
      email: 'Ana@Example.com',
      password: 'secret123',
      terms: true,
      dataProcessing: true,
    );
    await pumpEventQueue();

    expect(result, isA<Ok<void>>());
    expect(session.status, SessionStatus.ready);
    final profile = users.profileOf(auth.currentUser!.uid)!;
    expect(profile.policyVersion, kBasePolicyVersion);
    expect(profile.settings.crash, isFalse);
    expect(profile.settings.tips, isFalse);
  });

  test('Google: cancel, then a new user → needsConsent', () async {
    expect(
      await auth.signInWithGoogle(),
      isA<Error<void>>().having(
        (e) => (e.error as AuthException).error,
        'error',
        AuthError.cancelled,
      ),
    );

    auth.googleAccount = const AppUser(uid: 'g1', email: 'maria@example.com');
    await auth.signInWithGoogle();
    await pumpEventQueue();

    expect(session.status, SessionStatus.needsConsent);
  });

  test('a failed write keeps the user without a profile', () async {
    users.failNextWrite = AuthError.offline;

    await auth.signUpWithEmail(
      name: 'Ana',
      email: 'ana@example.com',
      password: 'secret123',
      terms: true,
      dataProcessing: true,
    );
    await pumpEventQueue();

    expect(session.status, SessionStatus.needsConsent);
    expect(
      await users.watchProfile(auth.currentUser!.uid).first,
      isA<ProfileMissing>(),
    );
  });

  test(
    'resendVerificationEmail: ok when signed in, unknown when not',
    () async {
      expect(
        await auth.resendVerificationEmail(),
        isA<Error<void>>().having(
          (e) => (e.error as AuthException).error,
          'error',
          AuthError.unknown,
        ),
      );
      await auth.signUpWithEmail(
        name: 'Ana',
        email: 'ana@example.com',
        password: 'secret123',
        terms: true,
        dataProcessing: true,
      );
      expect(await auth.resendVerificationEmail(), isA<Ok<void>>());
      expect(auth.calls['resendVerificationEmail'], 2);
    },
  );
}
