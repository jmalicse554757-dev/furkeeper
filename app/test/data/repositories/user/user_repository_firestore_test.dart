import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_firestore.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_services.dart';

Matcher _authError(AuthError error) => isA<Error<void>>().having(
  (e) => (e.error as AuthException).error,
  'error',
  error,
);

Map<String, Object?> _oldProfile({bool crash = true, bool tips = false}) => {
  'name': 'Ana',
  'email': 'ana@example.com',
  'createdAt': DateTime(2026, 1, 1),
  'policyVersion': '2026-01-01',
  'settings': {
    'remindAt': '09:00',
    'quietFrom': '22:00',
    'quietTo': '07:00',
    'buddy': 'mochi',
    'tips': tips,
    'crash': crash,
  },
};

void main() {
  late FakeUserFirestoreService service;
  late UserRepositoryFirestore repository;

  setUp(() {
    service = FakeUserFirestoreService();
    repository = UserRepositoryFirestore(service: service);
  });

  group('createProfileWithConsent', () {
    test('writes crash=false and tips=false in consent AND settings', () async {
      final Result<void> result = await repository.createProfileWithConsent(
        uid: 'u1',
        name: '  Ana  ',
        email: 'ana@example.com',
        terms: true,
        dataProcessing: true,
      );

      expect(result, isA<Ok<void>>());
      final RecordedWrite write = service.writes.single;
      expect(write.kind, 'create');
      expect(write.version, kBasePolicyVersion);
      expect(write.consent, {
        'terms': true,
        'dataProcessing': true,
        'crash': false,
        'tips': false,
      });
      expect(write.user, {
        'name': 'Ana',
        'email': 'ana@example.com',
        'policyVersion': kBasePolicyVersion,
        'settings': {
          'remindAt': '08:00',
          'quietFrom': '22:00',
          'quietTo': '07:00',
          'buddy': 'mochi',
          'tips': false,
          'crash': false,
        },
      });
    });

    test('a missing required tick → error and no write', () async {
      expect(
        await repository.createProfileWithConsent(
          uid: 'u1',
          name: 'Ana',
          email: 'ana@example.com',
          terms: false,
          dataProcessing: true,
        ),
        _authError(AuthError.missingConsent),
      );
      expect(
        await repository.createProfileWithConsent(
          uid: 'u1',
          name: 'Ana',
          email: 'ana@example.com',
          terms: true,
          dataProcessing: false,
        ),
        _authError(AuthError.missingConsent),
      );
      expect(service.writes, isEmpty);
    });

    test('a Firestore error comes back as an AuthException', () async {
      service.failNextWrite = 'unavailable';
      expect(
        await repository.createProfileWithConsent(
          uid: 'u1',
          name: 'Ana',
          email: 'ana@example.com',
          terms: true,
          dataProcessing: true,
        ),
        _authError(AuthError.offline),
      );
    });
  });

  group('watchProfile', () {
    test('missing from cache → loading; missing on server → missing', () async {
      service.emitInitialFromServer = false;
      final List<ProfileState> states = [];
      final sub = repository.watchProfile('u1').listen(states.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();

      service.emit('u1', data: null, fromCache: true);
      await pumpEventQueue();
      service.emit('u1', data: null, fromCache: false);
      await pumpEventQueue();

      expect(states, [isA<ProfileLoading>(), isA<ProfileMissing>()]);
    });

    test('present → the parsed profile', () async {
      service.users['u1'] = _oldProfile();
      final ProfileState state = await repository.watchProfile('u1').first;

      expect(state, isA<ProfilePresent>());
      final profile = (state as ProfilePresent).profile;
      expect(profile.name, 'Ana');
      expect(profile.policyVersion, '2026-01-01');
      expect(profile.settings.remindAt, '09:00');
      expect(profile.settings.crash, isTrue);
    });
  });

  group('acceptPolicy (BR-05)', () {
    test('copies current crash/tips into the new consent; '
        'only policyVersion changes', () async {
      service.users['u1'] = _oldProfile(crash: true, tips: false);
      await repository.watchProfile('u1').first; // load the latest profile

      final Result<void> result = await repository.acceptPolicy(
        uid: 'u1',
        terms: true,
        dataProcessing: true,
      );

      expect(result, isA<Ok<void>>());
      final RecordedWrite write = service.writes.single;
      expect(write.kind, 'acceptPolicy');
      expect(write.version, kBasePolicyVersion);
      expect(write.consent, {
        'terms': true,
        'dataProcessing': true,
        'crash': true,
        'tips': false,
      });
      expect(write.userUpdate, {'policyVersion': kBasePolicyVersion});
      // Settings untouched.
      expect((service.users['u1']!['settings'] as Map)['crash'], isTrue);
    });

    test('no profile loaded yet → error and no write', () async {
      expect(
        await repository.acceptPolicy(
          uid: 'u1',
          terms: true,
          dataProcessing: true,
        ),
        _authError(AuthError.profileNotLoaded),
      );
      expect(service.writes, isEmpty);
    });

    test('a missing required tick → error and no write', () async {
      service.users['u1'] = _oldProfile();
      await repository.watchProfile('u1').first;

      expect(
        await repository.acceptPolicy(
          uid: 'u1',
          terms: true,
          dataProcessing: false,
        ),
        _authError(AuthError.missingConsent),
      );
      expect(service.writes, isEmpty);
    });

    test('already on the current version → ok, nothing written', () async {
      service.users['u1'] = {
        ..._oldProfile(),
        'policyVersion': kBasePolicyVersion,
      };
      await repository.watchProfile('u1').first;

      expect(
        await repository.acceptPolicy(
          uid: 'u1',
          terms: true,
          dataProcessing: true,
        ),
        isA<Ok<void>>(),
      );
      expect(service.writes, isEmpty);
    });
  });
}
