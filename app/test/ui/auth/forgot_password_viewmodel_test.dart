import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/auth/forgot_password_viewmodel.dart';

void main() {
  late UserRepositoryFake users;
  late AuthRepositoryFake auth;

  setUp(() {
    users = UserRepositoryFake();
    auth = AuthRepositoryFake(users: users);
  });

  group('ForgotPasswordViewModel', () {
    ForgotPasswordViewModel make() {
      final ForgotPasswordViewModel vm = ForgotPasswordViewModel(
        authRepository: auth,
      );
      addTearDown(vm.dispose);
      return vm;
    }

    for (final AuthError error in [
      AuthError.wrongCredentials, // e.g. user-not-found
      AuthError.unknown,
    ]) {
      test('${error.name} still shows Sent (no enumeration)', () async {
        auth.failNext = error;
        final ForgotPasswordViewModel vm = make();
        await vm.send.execute(' ana@example.com ');
        expect(vm.isSent, isTrue);
        expect(vm.sentTo, 'ana@example.com');
        expect(vm.error, isNull);
      });
    }

    for (final AuthError error in [
      AuthError.offline,
      AuthError.tooManyAttempts,
      AuthError.timeout,
    ]) {
      test('${error.name} stays on Ask with a message', () async {
        auth.failNext = error;
        final ForgotPasswordViewModel vm = make();
        await vm.send.execute('ana@example.com');
        expect(vm.isSent, isFalse);
        expect(vm.error, error.message);
      });
    }

    test('a bad email is caught before any request', () async {
      final ForgotPasswordViewModel vm = make();
      await vm.send.execute('nope');
      expect(vm.emailError, isNotNull);
      expect(auth.calls['sendPasswordReset'], isNull);
    });
  });
}
