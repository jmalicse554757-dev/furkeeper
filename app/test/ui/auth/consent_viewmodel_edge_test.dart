import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/consent_choices.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_firestore_mapping.dart';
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

  group('the case comes from the session, not the screen', () {
    test('signed out without a draft is still case a (email sign-up)', () {
      final ConsentViewModel vm = make(
        FakeSession(status: SessionStatus.signedOut),
      );
      expect(vm.consentCase, ConsentCase.emailSignUp);
      expect(vm.showsStep, isTrue);
    });

    test('a Google user with no profile is case b', () async {
      auth.googleAccount = const AppUser(
        uid: 'g1',
        email: 'maria@example.com',
      );
      await auth.signInWithGoogle();
      final FakeSession session = FakeSession(
        status: SessionStatus.needsConsent,
        hasProfile: false,
      );

      final ConsentViewModel vm = make(session);
      expect(vm.consentCase, ConsentCase.newProfile);
      expect(vm.showsStep, isFalse);
    });

    test('an old policy version is case c', () {
      final ConsentViewModel vm = make(
        FakeSession(status: SessionStatus.needsConsent, hasProfile: true),
      );
      expect(vm.consentCase, ConsentCase.newPolicy);
    });

    test('the case is fixed when the VM is made (session moves on)', () {
      final FakeSession session = FakeSession(
        status: SessionStatus.signedOut,
      );
      final ConsentViewModel vm = make(session);
      draft.set(name: 'Ana', email: 'ana@example.com', password: 'secret123');

      session.status = SessionStatus.ready;
      session.hasProfile = true;

      expect(vm.consentCase, ConsentCase.emailSignUp);
    });

    test('a loading session falls back to case a', () {
      expect(
        make(FakeSession(status: SessionStatus.loading)).consentCase,
        ConsentCase.emailSignUp,
      );
    });
  });

  group('case b (new profile)', () {
    test('Google name comes from the account, not the draft', () async {
      auth.googleAccount = const AppUser(
        uid: 'g1',
        email: 'maria@example.com',
      );
      await auth.signInWithGoogle();

      final ConsentViewModel vm =
          make(FakeSession(status: SessionStatus.needsConsent))
            ..setTerms(true)
            ..setDataProcessing(true);
      await vm.submit.execute();

      expect((vm.submit.result! as Ok<ConsentDone>).value, ConsentDone.addPet);
      expect(users.profileOf('g1')!.name, 'maria');
      expect(users.profileOf('g1')!.policyVersion, currentPolicyVersion);
    });
  });

  group('case c (new policy, BR-05)', () {
    UserRepositoryFake withSettings({required bool crash, required bool tips}) {
      final UserRepositoryFake repo = UserRepositoryFake(
        profiles: {
          'u1': UserProfile(
            name: 'Ana',
            email: 'ana@example.com',
            policyVersion: '2025-01-01',
            settings: UserSettings(crash: crash, tips: tips),
          ),
        },
      );
      auth = AuthRepositoryFake(
        users: repo,
        signedIn: const AppUser(uid: 'u1', email: 'ana@example.com'),
      );
      return repo;
    }

    test('acceptPolicy keeps the current crash/tips settings', () async {
      users = withSettings(crash: true, tips: false);

      final ConsentViewModel vm =
          make(
              FakeSession(status: SessionStatus.needsConsent, hasProfile: true),
            )
            ..setTerms(true)
            ..setDataProcessing(true);
      await vm.submit.execute();

      final UserProfile after = users.profileOf('u1')!;
      expect((vm.submit.result! as Ok<ConsentDone>).value, ConsentDone.home);
      expect(after.policyVersion, currentPolicyVersion);
      expect(after.settings.crash, isTrue);
      expect(after.settings.tips, isFalse);
    });

    test('the consent doc takes the settings as they are', () {
      expect(
        consentToMap(
          const ConsentChoices(
            terms: true,
            dataProcessing: true,
            crash: true,
            tips: false,
          ),
        ),
        containsPair('crash', true),
      );
      expect(
        consentToMap(
          const ConsentChoices(
            terms: true,
            dataProcessing: true,
            crash: true,
            tips: false,
          ),
        ),
        containsPair('tips', false),
      );
    });

    test('a stored version newer than the app is overwritten (goes back)', () async {
      users = UserRepositoryFake(
        profiles: {
          'u1': const UserProfile(
            name: 'Ana',
            email: 'ana@example.com',
            policyVersion: '2099-01-01',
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
      await vm.submit.execute();

      // The code writes the app's version, even when the stored one is newer.
      expect(users.profileOf('u1')!.policyVersion, currentPolicyVersion);
    }, skip: 'Known bug F17: newer stored policyVersion counts as needsConsent and is rewritten backwards; fix queued');

    test('no signed-in user → unknown error, nothing written', () async {
      auth = AuthRepositoryFake(users: users);

      final ConsentViewModel vm =
          make(
              FakeSession(status: SessionStatus.needsConsent, hasProfile: true),
            )
            ..setTerms(true)
            ..setDataProcessing(true);
      await vm.submit.execute();

      expect(vm.submit.result, isA<Error<ConsentDone>>());
      expect(vm.error, AuthError.unknown.message);
    });

    test('a profile that is not loaded yet → profileNotLoaded', () async {
      auth = AuthRepositoryFake(
        users: users,
        signedIn: const AppUser(uid: 'ghost', email: 'ghost@example.com'),
      );

      final ConsentViewModel vm =
          make(
              FakeSession(status: SessionStatus.needsConsent, hasProfile: true),
            )
            ..setTerms(true)
            ..setDataProcessing(true);
      await vm.submit.execute();

      expect(vm.error, AuthError.profileNotLoaded.message);
    });
  });

  group('the two required ticks', () {
    test('only both ticks enable the button', () {
      final ConsentViewModel vm = make(
        FakeSession(status: SessionStatus.signedOut),
      );
      expect(vm.canSubmit, isFalse);
      vm.setTerms(true);
      expect(vm.canSubmit, isFalse);
      vm.setDataProcessing(true);
      expect(vm.canSubmit, isTrue);
      vm.setDataProcessing(false);
      expect(vm.canSubmit, isFalse);
    });

    test('the button is off while Create account runs', () async {
      draft.set(name: 'Ana', email: 'ana@example.com', password: 'secret123');
      final ConsentViewModel vm =
          make(FakeSession(status: SessionStatus.signedOut))
            ..setTerms(true)
            ..setDataProcessing(true);
      auth.gate = Completer<void>();

      final Future<void> running = vm.submit.execute();
      await pumpEventQueue();
      expect(vm.submit.running, isTrue);
      expect(vm.canSubmit, isFalse);

      auth.gate!.complete();
      await running;
      expect(vm.canSubmit, isTrue);
    });

    test('acceptPolicy itself refuses a missing tick', () async {
      users = UserRepositoryFake(
        profiles: {
          'u1': const UserProfile(
            name: 'Ana',
            email: 'ana@example.com',
            policyVersion: '2025-01-01',
          ),
        },
      );

      final Result<void> result = await users.acceptPolicy(
        uid: 'u1',
        terms: true,
        dataProcessing: false,
      );

      expect(result, isA<Error<void>>());
      expect(users.profileOf('u1')!.policyVersion, '2025-01-01');
    });
  });
}
