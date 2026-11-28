import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_firebase.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_services.dart';

AuthError? _errorOf(Result<void> r) => switch (r) {
  Error(error: AuthException(:final error)) => error,
  _ => null,
};

/// M10 account actions (15.4 #4): recent sign-in, re-login, change
/// password and change email.
void main() {
  late FakeAuthService authService;
  late FakeGoogleSignInService google;
  late AuthRepositoryFirebase auth;
  final DateTime now = DateTime(2026, 11, 28, 10);

  setUp(() async {
    authService = FakeAuthService();
    google = FakeGoogleSignInService();
    auth = AuthRepositoryFirebase(
      auth: authService,
      google: google,
      users: UserRepositoryFake(),
      actionLimit: const Duration(milliseconds: 200),
      now: () => now,
    );
    await authService.createUserWithEmailAndPassword(
      'ana@example.com',
      'secret123',
    );
  });

  group('signedInRecently (4.5-minute window, Rules allow 5)', () {
    test('just now and 4 min 30 s ago are recent', () async {
      authService.signedInAt = now.subtract(const Duration(seconds: 5));
      expect(await auth.signedInRecently(), isTrue);
      authService.signedInAt = now.subtract(
        const Duration(minutes: 4, seconds: 30),
      );
      expect(await auth.signedInRecently(), isTrue);
    });

    test('4 min 31 s and 10 min ago are not', () async {
      authService.signedInAt = now.subtract(
        const Duration(minutes: 4, seconds: 31),
      );
      expect(await auth.signedInRecently(), isFalse);
      authService.signedInAt = now.subtract(const Duration(minutes: 10));
      expect(await auth.signedInRecently(), isFalse);
    });

    test('unknown time or signed out → false', () async {
      authService.signedInAt = null;
      expect(await auth.signedInRecently(), isFalse);
      authService.signedInAt = now;
      await authService.signOut();
      expect(await auth.signedInRecently(), isFalse);
    });

    test(
      'a phone clock up to 1 minute behind the server still counts',
      () async {
        authService.signedInAt = now.add(const Duration(seconds: 50));
        expect(await auth.signedInRecently(), isTrue);
        authService.signedInAt = now.add(const Duration(minutes: 2));
        expect(await auth.signedInRecently(), isFalse);
      },
    );
  });

  group('reauthenticate', () {
    test('right password → ok; wrong → wrongCredentials', () async {
      expect(await auth.reauthenticate(password: 'secret123'), isA<Ok<void>>());
      expect(
        _errorOf(await auth.reauthenticate(password: 'nope1234')),
        AuthError.wrongCredentials,
      );
    });

    test('Google: same account → ok; picker closed → cancelled', () async {
      authService.googleUsers['tok'] = authService.currentUser!;
      google.nextIdToken = 'tok';
      expect(await auth.reauthenticate(), isA<Ok<void>>());
      google.nextIdToken = null;
      expect(_errorOf(await auth.reauthenticate()), AuthError.cancelled);
    });

    test('Google: a different account → googleFailed', () async {
      authService.googleUsers['other'] = const AppUser(uid: 'someone-else');
      google.nextIdToken = 'other';
      expect(_errorOf(await auth.reauthenticate()), AuthError.googleFailed);
    });

    test('stuck network → timeout', () async {
      authService.hang.add('reauthenticateWithPassword');
      expect(
        _errorOf(await auth.reauthenticate(password: 'secret123')),
        AuthError.timeout,
      );
    });
  });

  group('changePassword', () {
    test('a weak password is refused before any call', () async {
      expect(
        _errorOf(await auth.changePassword('short')),
        AuthError.weakPassword,
      );
      expect(authService.calls, isNot(contains('updatePassword')));
    });

    test('ok; then the new password signs in', () async {
      expect(await auth.changePassword('newpass99'), isA<Ok<void>>());
      await authService.signOut();
      await authService.signInWithEmailAndPassword(
        'ana@example.com',
        'newpass99',
      );
      expect(authService.currentUser, isNotNull);
    });

    test('old sign-in → needsRecentLogin', () async {
      authService.failNext['updatePassword'] = 'requires-recent-login';
      expect(
        _errorOf(await auth.changePassword('newpass99')),
        AuthError.needsRecentLogin,
      );
    });
  });

  group('changeEmail (verifyBeforeUpdateEmail)', () {
    test('sends the link to the trimmed new email', () async {
      expect(await auth.changeEmail('  ana.new@example.com '), isA<Ok<void>>());
      expect(authService.pendingEmailChanges, ['ana.new@example.com']);
    });

    test('not an email, or the same email → invalidProfile, no call', () async {
      expect(
        _errorOf(await auth.changeEmail('ana.new')),
        AuthError.invalidProfile,
      );
      expect(
        _errorOf(await auth.changeEmail('ANA@example.com')),
        AuthError.invalidProfile,
      );
      expect(authService.calls, isNot(contains('verifyBeforeUpdateEmail')));
    });

    test('taken → emailInUse; old sign-in → needsRecentLogin', () async {
      await authService.createUserWithEmailAndPassword(
        'taken@example.com',
        'secret123',
      );
      // The fake signs in as the new account; back to Ana.
      await authService.signInWithEmailAndPassword(
        'ana@example.com',
        'secret123',
      );
      expect(
        _errorOf(await auth.changeEmail('taken@example.com')),
        AuthError.emailInUse,
      );
      authService.failNext['verifyBeforeUpdateEmail'] = 'requires-recent-login';
      expect(
        _errorOf(await auth.changeEmail('ana.new@example.com')),
        AuthError.needsRecentLogin,
      );
    });
  });

  test('refreshToken asks for a new ID token', () async {
    expect(await auth.refreshToken(), isA<Ok<void>>());
    expect(authService.calls, contains('refreshToken'));
  });

  test('providers: Google-only vs password accounts', () {
    const AppUser google = AppUser(uid: 'g', providerIds: ['google.com']);
    const AppUser both = AppUser(
      uid: 'b',
      providerIds: ['google.com', 'password'],
    );
    const AppUser password = AppUser(uid: 'p', providerIds: ['password']);
    expect(google.googleOnly, isTrue);
    expect(both.googleOnly, isFalse);
    expect(both.hasPassword, isTrue);
    expect(password.googleOnly, isFalse);
  });

  group('beforeSignIn (15.7: clear the cache a sign-out asked for)', () {
    late List<String> order;

    AuthRepositoryFirebase withHook({bool throws = false}) =>
        AuthRepositoryFirebase(
          auth: authService,
          google: google,
          users: UserRepositoryFake(),
          beforeSignIn: () async {
            order.add('beforeSignIn');
            if (throws) throw StateError('cache busy');
          },
        );

    setUp(() async {
      order = [];
      await authService.signOut();
    });

    test('runs before Log in', () async {
      final AuthRepositoryFirebase repo = withHook();
      await repo.signInWithEmail(
        email: 'ana@example.com',
        password: 'secret123',
      );
      expect(order, ['beforeSignIn']);
      expect(authService.calls.last, 'signIn');
    });

    test('runs before Google sign-in, after the picker', () async {
      authService.googleUsers['tok'] = const AppUser(uid: 'g1');
      google.nextIdToken = 'tok';
      final AuthRepositoryFirebase repo = withHook();
      await repo.signInWithGoogle();
      expect(order, ['beforeSignIn']);
      // Picker closed: no clean-up needed, nothing runs.
      google.nextIdToken = null;
      order.clear();
      await repo.signInWithGoogle();
      expect(order, isEmpty);
    });

    test('runs before Sign up', () async {
      final AuthRepositoryFirebase repo = withHook();
      await repo.signUpWithEmail(
        name: 'Bea',
        email: 'bea@example.com',
        password: 'secret123',
        terms: true,
        dataProcessing: true,
      );
      expect(order.first, 'beforeSignIn');
    });

    test('a failing hook never blocks the sign-in', () async {
      final AuthRepositoryFirebase repo = withHook(throws: true);
      expect(
        await repo.signInWithEmail(
          email: 'ana@example.com',
          password: 'secret123',
        ),
        isA<Ok<void>>(),
      );
    });
  });
}
