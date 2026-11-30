import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/user/user_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_firestore.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_services.dart';

AuthError? _errorOf(Result<void> r) => switch (r) {
  Error(error: AuthException(:final error)) => error,
  _ => null,
};

/// M10: Edit profile (30), Reminders, Privacy switches (28), Delete
/// account (25) and the email sync, on the Firestore repository.
void main() {
  late FakeUserFirestoreService service;
  late UserRepositoryFirestore repository;

  setUp(() {
    service = FakeUserFirestoreService();
    repository = UserRepositoryFirestore(
      service: service,
      buddyWait: const Duration(milliseconds: 50),
    );
    service.users['u1'] = {
      'name': 'Ana',
      'email': 'ana@example.com',
      'policyVersion': 'v1',
      'settings': {'remindAt': '08:00', 'crash': false, 'tips': false},
    };
  });

  group('updateProfile (Edit profile 30)', () {
    test('saves name, phone and city', () async {
      final Result<void> r = await repository.updateProfile(
        uid: 'u1',
        name: '  Ana M.  ',
        phone: ' +63 917-123-4521 ',
        city: 'Davao City',
      );
      expect(r, isA<Ok<void>>());
      expect(service.writes.single.userUpdate, {
        'name': 'Ana M.',
        'phone': '+63 917-123-4521',
        'city': 'Davao City',
      });
      expect(service.lastRemoved, isEmpty);
    });

    test('an empty phone or city removes the field', () async {
      service.users['u1']!['phone'] = '0917 123 4521';
      service.users['u1']!['city'] = 'Davao City';
      await repository.updateProfile(uid: 'u1', name: 'Ana', phone: '  ');
      expect(service.writes.single.userUpdate, {'name': 'Ana'});
      expect(service.lastRemoved, {'phone', 'city'});
      expect(service.users['u1']!.containsKey('phone'), isFalse);
      expect(service.users['u1']!.containsKey('city'), isFalse);
    });

    test('a bad phone (letters, emoji, 21 chars) saves nothing', () async {
      for (final String bad in ['0917 CALL', '0917🐶', '0' * 21]) {
        expect(
          _errorOf(
            await repository.updateProfile(uid: 'u1', name: 'Ana', phone: bad),
          ),
          AuthError.invalidProfile,
          reason: bad,
        );
      }
      expect(service.writes, isEmpty);
    });

    test('an empty name saves nothing', () async {
      expect(
        _errorOf(await repository.updateProfile(uid: 'u1', name: '   ')),
        AuthError.invalidProfile,
      );
      expect(service.writes, isEmpty);
    });

    test(
      'name and city are cut at whole emoji (50 / 60 UTF-16 units)',
      () async {
        await repository.updateProfile(
          uid: 'u1',
          name: '🐶' * 26, // 52 units
          city: '🐶' * 31, // 62 units
        );
        final Map<String, Object?> update = service.writes.single.userUpdate!;
        expect(update['name'], '🐶' * 25);
        expect(update['city'], '🐶' * 30);
      },
    );

    test('offline: stays queued and returns ok', () async {
      service.hangWrites = true;
      expect(
        await repository.updateProfile(uid: 'u1', name: 'Ana'),
        isA<Ok<void>>(),
      );
    });

    test('a Rules refusal comes back as an error', () async {
      service.failNextWrite = 'permission-denied';
      expect(
        await repository.updateProfile(uid: 'u1', name: 'Ana'),
        isA<Error<void>>(),
      );
    });
  });

  group('setReminderTimes (Profile → Reminders)', () {
    test('writes only the given times', () async {
      await repository.setReminderTimes(uid: 'u1', remindAt: '07:30');
      expect(service.writes.single.userUpdate, {'settings.remindAt': '07:30'});
      expect(
        (service.users['u1']!['settings'] as Map)['crash'],
        isFalse,
        reason: 'other settings stay',
      );
    });

    test('quiet hours together', () async {
      await repository.setReminderTimes(
        uid: 'u1',
        quietFrom: '21:00',
        quietTo: '06:30',
      );
      expect(service.writes.single.userUpdate, {
        'settings.quietFrom': '21:00',
        'settings.quietTo': '06:30',
      });
    });

    test('a bad time saves nothing; no times = no write', () async {
      expect(
        _errorOf(
          await repository.setReminderTimes(uid: 'u1', remindAt: '8:00'),
        ),
        AuthError.invalidProfile,
      );
      expect(
        _errorOf(
          await repository.setReminderTimes(uid: 'u1', quietTo: '24:00'),
        ),
        AuthError.invalidProfile,
      );
      expect(await repository.setReminderTimes(uid: 'u1'), isA<Ok<void>>());
      expect(service.writes, isEmpty);
    });
  });

  group('setOptionalConsent (BR-34)', () {
    test('the switch and its log in one write', () async {
      await repository.setOptionalConsent(
        uid: 'u1',
        consent: OptionalConsent.crash,
        value: true,
      );
      expect(service.writes.single.kind, 'consentChange');
      expect((service.users['u1']!['settings'] as Map)['crash'], isTrue);
      expect(service.consentChanges['u1']!.single['key'], 'crash');
      expect(service.consentChanges['u1']!.single['value'], isTrue);
    });

    test('tips off is logged too', () async {
      await repository.setOptionalConsent(
        uid: 'u1',
        consent: OptionalConsent.tips,
        value: false,
      );
      expect(service.consentChanges['u1']!.single, containsPair('key', 'tips'));
    });
  });

  group('delete request (BR-36)', () {
    test('requestDeletion sets the field', () async {
      expect(await repository.requestDeletion('u1'), isA<Ok<void>>());
      expect(service.writes.single.kind, 'requestDeletion');
      expect(service.users['u1']!['deletionRequestedAt'], isA<DateTime>());
    });

    test('offline: never queued, needsOnline', () async {
      service.offlineTransactions = true;
      expect(
        _errorOf(await repository.requestDeletion('u1')),
        AuthError.needsOnline,
      );
      expect(service.users['u1']!.containsKey('deletionRequestedAt'), isFalse);
    });

    test('Rules refusal (old sign-in) → needsRecentLogin', () async {
      service.failNextWrite = 'permission-denied';
      expect(
        _errorOf(await repository.requestDeletion('u1')),
        AuthError.needsRecentLogin,
      );
    });

    test('no answer in time → timeout', () async {
      repository = UserRepositoryFirestore(
        service: service,
        actionLimit: const Duration(milliseconds: 50),
      );
      service.hangWrites = true;
      expect(
        _errorOf(await repository.requestDeletion('u1')),
        AuthError.timeout,
      );
    });

    test('cancelDeletion removes the field', () async {
      service.users['u1']!['deletionRequestedAt'] = DateTime(2026, 11, 28);
      expect(await repository.cancelDeletion('u1'), isA<Ok<void>>());
      expect(service.users['u1']!.containsKey('deletionRequestedAt'), isFalse);
    });
  });

  test('syncEmail copies the new email', () async {
    await repository.syncEmail(uid: 'u1', email: 'ana.new@example.com');
    expect(service.writes.single.userUpdate, {'email': 'ana.new@example.com'});
  });

  test('consentAcceptedAt reads the consent doc', () async {
    final DateTime at = DateTime(2026, 11, 16, 9);
    service.consents['u1'] = {
      'v1': {'acceptedAt': at},
    };
    expect(await repository.consentAcceptedAt(uid: 'u1', version: 'v1'), at);
    expect(
      await repository.consentAcceptedAt(uid: 'u1', version: 'v2'),
      isNull,
    );
  });

  test(
    'the profile stream reads phone, city and deletionRequestedAt',
    () async {
      final DateTime asked = DateTime(2026, 11, 28, 10);
      service.users['u1']!
        ..['phone'] = '0917 123 4521'
        ..['city'] = 'Davao City'
        ..['deletionRequestedAt'] = asked;
      final ProfilePresent state =
          await repository.watchProfile('u1').first as ProfilePresent;
      final UserProfile p = state.profile;
      expect(p.phone, '0917 123 4521');
      expect(p.city, 'Davao City');
      expect(p.deletionRequestedAt, asked);
    },
  );

  test('missing or wrong-typed M10 fields read as null', () {
    final UserProfile p = profileFromMap({
      'name': 'Ana',
      'email': 'a@example.com',
      'policyVersion': 'v1',
      'phone': '',
      'city': 42,
      'deletionRequestedAt': 'yesterday',
    });
    expect(p.phone, isNull);
    expect(p.city, isNull);
    expect(p.deletionRequestedAt, isNull);
  });
}
