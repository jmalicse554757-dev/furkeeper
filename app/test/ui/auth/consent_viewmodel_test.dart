import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/auth/consent_viewmodel.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/utils/result.dart';

import '../../helpers/fake_session.dart';

void main() {
  late UserRepositoryFake users;
  late AuthRepositoryFake auth;
  late SignUpDraft draft;

  setUp(() {
    users = UserRepositoryFake();
    auth = AuthRepositoryFake(users: users);
    draft = SignUpDraft();
  });

  group('ConsentViewModel', () {
    ConsentViewModel make(SessionState session) {
      final ConsentViewModel vm = ConsentViewModel(
        session: session,
        authRepository: auth,
        userRepository: users,
        draft: draft,
      );
      addTearDown(vm.dispose);
      return vm;
    }

    test('case comes from the session', () {
      expect(
        make(FakeSession(status: SessionStatus.signedOut)).consentCase,
        ConsentCase.emailSignUp,
      );
      expect(
        make(FakeSession(status: SessionStatus.needsConsent)).consentCase,
        ConsentCase.newProfile,
      );
      expect(
        make(FakeSession(status: SessionStatus.needsConsent, hasProfile: true))
            .consentCase,
        ConsentCase.newPolicy,
      );
    });

    test('can submit only with both boxes ticked (BR-02)', () {
      final ConsentViewModel vm = make(
        FakeSession(status: SessionStatus.signedOut),
      );
      expect(vm.canSubmit, isFalse);
      vm.setTerms(true);
      expect(vm.canSubmit, isFalse);
      vm.setDataProcessing(true);
      expect(vm.canSubmit, isTrue);
      vm.setTerms(false);
      expect(vm.canSubmit, isFalse);
    });

    test('a) email sign-up → account + profile → addPet; '
        'finishing set during the request', () async {
      draft.set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
      final ConsentViewModel vm =
          make(FakeSession(status: SessionStatus.signedOut))
            ..setTerms(true)
            ..setDataProcessing(true);
      auth.gate = Completer<void>();

      final Future<void> running = vm.submit.execute();
      await pumpEventQueue();
      expect(draft.finishing, isTrue);

      auth.gate!.complete();
      await running;

      expect(vm.submit.result, isA<Ok<ConsentDone>>());
      expect((vm.submit.result! as Ok<ConsentDone>).value, ConsentDone.addPet);
      expect(auth.calls['signUpWithEmail'], 1);
      expect(users.profileOf(auth.currentUser!.uid), isNotNull);

      vm.finishFlow();
      expect(draft.hasDraft, isFalse);
      expect(draft.finishing, isFalse);
    });

    test('a) error → message, finishing false, draft kept', () async {
      draft.set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
      final ConsentViewModel vm =
          make(FakeSession(status: SessionStatus.signedOut))
            ..setTerms(true)
            ..setDataProcessing(true);
      auth.failNext = AuthError.emailInUse;

      await vm.submit.execute();

      expect(vm.error, AuthError.emailInUse.message);
      expect(draft.finishing, isFalse);
      expect(draft.hasDraft, isTrue);
    });

    test('a) retry after a failed batch uses completeProfile, '
        'not a second sign-up', () async {
      draft.set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
      users.failNextWrite = AuthError.offline;
      final ConsentViewModel vm =
          make(FakeSession(status: SessionStatus.signedOut))
            ..setTerms(true)
            ..setDataProcessing(true);

      await vm.submit.execute(); // account made, profile write fails
      expect(vm.error, AuthError.offline.message);

      await vm.submit.execute(); // retry
      expect(auth.calls['signUpWithEmail'], 1);
      expect(auth.calls['completeProfile'], 1);
      expect(vm.submit.result, isA<Ok<ConsentDone>>());
    });

    test('b) new Google user → completeProfile → addPet', () async {
      auth.googleAccount = const AppUser(uid: 'g1', email: 'maria@example.com');
      await auth.signInWithGoogle();
      final ConsentViewModel vm =
          make(FakeSession(status: SessionStatus.needsConsent))
            ..setTerms(true)
            ..setDataProcessing(true);

      await vm.submit.execute();

      expect((vm.submit.result! as Ok<ConsentDone>).value, ConsentDone.addPet);
      expect(users.profileOf('g1')!.name, 'maria');
    });

    test('c) new policy → acceptPolicy → home, no finishing', () async {
      users = UserRepositoryFake(
        profiles: {
          'u1': const UserProfile(
            name: 'Ana',
            email: 'ana@example.com',
            policyVersion: '2025-01-01',
          ),
        },
      );
      auth = AuthRepositoryFake(
        users: users,
        signedIn: const AppUser(uid: 'u1', email: 'ana@example.com'),
      );
      final ConsentViewModel vm =
          make(
              FakeSession(status: SessionStatus.needsConsent, hasProfile: true),
            )
            ..setTerms(true)
            ..setDataProcessing(true);
      draft.addListener(() => fail('finishing must not change for case c'));

      await vm.submit.execute();

      expect((vm.submit.result! as Ok<ConsentDone>).value, ConsentDone.home);
      expect(users.profileOf('u1')!.policyVersion, kBasePolicyVersion);
    });

    test('b/c Back signs out', () async {
      auth.googleAccount = const AppUser(uid: 'g1', email: 'maria@example.com');
      await auth.signInWithGoogle();
      final ConsentViewModel vm = make(
        FakeSession(status: SessionStatus.needsConsent),
      );

      await vm.signOut.execute();

      expect(auth.currentUser, isNull);
    });

    test('leaving Consent mid-request → finishing false (2D #2)', () async {
      draft.set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
      final ConsentViewModel vm =
          ConsentViewModel(
              session: FakeSession(status: SessionStatus.signedOut),
              authRepository: auth,
              userRepository: users,
              draft: draft,
            )
            ..setTerms(true)
            ..setDataProcessing(true);
      auth.gate = Completer<void>();

      unawaited(vm.submit.execute());
      await pumpEventQueue();
      expect(draft.finishing, isTrue);

      vm.dispose(); // the screen closes while the request runs
      await pumpEventQueue();
      expect(draft.finishing, isFalse);

      auth.gate!.complete(); // the request ends later: nothing breaks
      await pumpEventQueue();
      expect(draft.finishing, isFalse);
    });
  });
}
