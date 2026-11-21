import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/auth/log_in_viewmodel.dart';

void main() {
  late UserRepositoryFake users;
  late AuthRepositoryFake auth;

  setUp(() {
    users = UserRepositoryFake();
    auth = AuthRepositoryFake(users: users);
  });

  group('LogInViewModel', () {
    LogInViewModel make() {
      final LogInViewModel vm = LogInViewModel(authRepository: auth);
      addTearDown(vm.dispose);
      return vm;
    }

    test('client checks stop the request', () async {
      final LogInViewModel vm = make();
      await vm.logIn.execute((email: 'nope', password: ''));
      expect(vm.emailError, isNotNull);
      expect(vm.passwordError, isNotNull);
      expect(auth.calls['signInWithEmail'], isNull);
    });

    final Map<AuthError, String?> messages = {
      AuthError.wrongCredentials: 'Email or password is wrong.',
      AuthError.tooManyAttempts: AuthError.tooManyAttempts.message,
      AuthError.offline: AuthError.offline.message,
      AuthError.timeout:
          'This is taking too long. Check your connection and try again.',
    };
    messages.forEach((error, text) {
      test('${error.name} → "$text"', () async {
        auth.failNext = error;
        final LogInViewModel vm = make();
        await vm.logIn.execute((email: 'ana@example.com', password: 'x1'));
        expect(vm.error, text);
      });
    });
  });
}
