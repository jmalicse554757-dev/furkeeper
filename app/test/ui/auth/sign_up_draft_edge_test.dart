import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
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

  SignUpViewModel make() {
    final SignUpViewModel vm = SignUpViewModel(
      authRepository: auth,
      draft: draft,
    );
    addTearDown(vm.dispose);
    return vm;
  }

  void typeSignUp() =>
      draft.set(name: 'Ana', email: 'ana@example.com', password: 'secret123');

  test('a completed Google sign-in drops the half-typed email sign-up', () async {
    typeSignUp();
    auth.googleAccount = const AppUser(
      uid: 'g1',
      email: 'maria@example.com',
    );

    await make().google.execute();

    expect(draft.hasDraft, isFalse);
    expect(draft.email, isNull);
    expect(draft.password, isNull);
    expect(auth.currentUser?.uid, 'g1');
  });

  test('a cancelled Google sheet keeps the typed email draft', () async {
    typeSignUp();
    auth.googleAccount = null; // the user closes the sheet

    await make().google.execute();

    expect(draft.hasDraft, isTrue);
    expect(draft.email, 'ana@example.com');
    // The password is never stored anywhere; it only lives in the draft.
    expect(draft.password, 'secret123');
    expect(auth.currentUser, isNull);
  });

  test('a failed Google sign-in keeps the draft and shows the error', () async {
    typeSignUp();
    auth.failNext = AuthError.offline;

    final SignUpViewModel vm = make();
    await vm.google.execute();

    expect(vm.googleError, AuthError.offline.message);
    expect(draft.hasDraft, isTrue);
    expect(draft.email, 'ana@example.com');
    expect(draft.password, 'secret123');
  });

  test('the draft is cleared after a completed sign-in, not before', () async {
    typeSignUp();
    auth.googleAccount = const AppUser(
      uid: 'g1',
      email: 'maria@example.com',
    );

    final SignUpViewModel vm = make();
    final Future<void> running = vm.google.execute();

    // Still typed while the Google sheet is open.
    expect(draft.hasDraft, isTrue);
    await running;
    expect(draft.hasDraft, isFalse);
  });

  test('clearing the draft also ends "finishing"', () async {
    typeSignUp();
    draft.finishing = true;

    draft.clear();

    expect(draft.hasDraft, isFalse);
    expect(draft.finishing, isFalse);
  });
}
