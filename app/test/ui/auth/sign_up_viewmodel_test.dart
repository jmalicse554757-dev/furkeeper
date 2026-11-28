import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/auth/sign_up_viewmodel.dart';

void main() {
  late UserRepositoryFake users;
  late AuthRepositoryFake auth;
  late SignUpDraft draft;

  setUp(() {
    users = UserRepositoryFake();
    auth = AuthRepositoryFake(users: users);
    draft = SignUpDraft();
  });

  group('SignUpViewModel', () {
    SignUpViewModel make() {
      final SignUpViewModel vm = SignUpViewModel(
        authRepository: auth,
        draft: draft,
      );
      addTearDown(vm.dispose);
      return vm;
    }

    test('bad input → field errors, no draft', () {
      final SignUpViewModel vm = make();
      expect(vm.submit(name: '  ', email: 'nope', password: 'short'), isFalse);
      expect(vm.nameError, isNotNull);
      expect(vm.emailError, isNotNull);
      expect(vm.passwordError, isNotNull);
      expect(draft.hasDraft, isFalse);
    });

    test('good input → draft saved (trimmed), no Auth call (BR-02)', () {
      final SignUpViewModel vm = make();
      expect(
        vm.submit(
          name: ' Ana Cruz ',
          email: ' ana@example.com ',
          password: 'secret123',
        ),
        isTrue,
      );
      expect(draft.name, 'Ana Cruz');
      expect(draft.email, 'ana@example.com');
      expect(draft.password, 'secret123');
      expect(auth.calls, isEmpty);
    });

    test('refills from the draft (Back from Consent)', () {
      draft.set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
      final SignUpViewModel vm = make();
      expect(vm.initialName, 'Ana');
      expect(vm.initialEmail, 'ana@example.com');
      expect(vm.initialPassword, 'secret123');
    });

    test('leave() clears the draft', () {
      draft.set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
      make().leave();
      expect(draft.hasDraft, isFalse);
    });

    test('Google keeps the draft when cancelled; shows no error', () async {
      draft.set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
      final SignUpViewModel vm = make();

      await vm.google.execute(); // no googleAccount = cancel

      expect(draft.hasDraft, isTrue);
      expect(draft.email, 'ana@example.com');
      expect(vm.googleError, isNull);
    });

    test('Google other error → message', () async {
      auth.failNext = AuthError.googleFailed;
      final SignUpViewModel vm = make();
      await vm.google.execute();
      expect(vm.googleError, AuthError.googleFailed.message);
    });
  });
}
