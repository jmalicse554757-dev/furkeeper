import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/device/device_repository.dart';
import 'package:furkeeper/data/repositories/device/device_repository_firestore.dart';
import 'package:furkeeper/data/services/device_firestore_service.dart';
import 'package:furkeeper/utils/result.dart';

import '../../../helpers/fake_device_service.dart';
import '../../../helpers/fake_local_prefs.dart';
import '../../../helpers/fake_report_service.dart';

AuthError? _errorOf(Result<Object?> r) => switch (r) {
  Error(error: AuthException(:final error)) => error,
  _ => null,
};

/// BR-06: 3 devices, the oldest is signed out by a 4th; "Sign out of all
/// devices"; check-in; this phone's id.
void main() {
  late DateTime clock;
  late FakeDeviceFirestoreService service;
  late FakeLocalPrefsService prefs;
  late DeviceRepositoryFirestore repo;
  final List<String> logs = [];

  setUp(() {
    clock = DateTime(2026, 11, 28, 10);
    service = FakeDeviceFirestoreService(now: () => clock);
    prefs = FakeLocalPrefsService();
    logs.clear();
    repo = DeviceRepositoryFirestore(
      service: service,
      info: FakeDeviceInfoService(),
      prefs: prefs,
      log: logs.add,
      random: Random(1),
    );
  });

  group('device id', () {
    test('20 random letters/digits, made once and kept', () async {
      final String id = await repo.deviceId();
      expect(RegExp(r'^[A-Za-z0-9]{20}$').hasMatch(id), isTrue);
      expect(prefs.values[deviceIdKey], id);
      final DeviceRepositoryFirestore again = DeviceRepositoryFirestore(
        service: service,
        info: FakeDeviceInfoService(),
        prefs: prefs,
      );
      expect(await again.deviceId(), id);
    });

    test('a bad stored id is replaced', () async {
      prefs.values[deviceIdKey] = 'device-1';
      final String id = await repo.deviceId();
      expect(id, isNot('device-1'));
      expect(id.length, 20);
    });

    test('newDeviceId never repeats in practice', () {
      final Set<String> ids = {for (int i = 0; i < 200; i++) newDeviceId()};
      expect(ids.length, 200);
    });
  });

  group('registerSignIn (BR-06)', () {
    test('1st to 3rd device: nobody is signed out', () async {
      service.seed('u1', 'A' * 20, DateTime(2026, 11, 1));
      service.seed('u1', 'B' * 20, DateTime(2026, 11, 2));
      final Result<DeviceSignIn> r = await repo.registerSignIn('u1');
      expect((r as Ok<DeviceSignIn>).value.signedOutOldest, isFalse);
      expect(service.calls, isNot(contains('revoke')));
      final String me = await repo.deviceId();
      expect(service.devices['u1']![me]!.model, 'Pixel 8');
      expect(service.devices['u1']![me]!.revoked, isFalse);
    });

    test('a 4th device signs out the oldest one only', () async {
      service.seed('u1', 'A' * 20, DateTime(2026, 11, 3));
      service.seed('u1', 'B' * 20, DateTime(2026, 11, 1)); // oldest
      service.seed('u1', 'C' * 20, DateTime(2026, 11, 2));
      final Result<DeviceSignIn> r = await repo.registerSignIn('u1');
      expect((r as Ok<DeviceSignIn>).value.signedOutOldest, isTrue);
      final Map<String, DeviceDoc> d = service.devices['u1']!;
      expect(d['B' * 20]!.revoked, isTrue);
      expect(d['A' * 20]!.revoked, isFalse);
      expect(d['C' * 20]!.revoked, isFalse);
    });

    test('already-revoked devices don\'t count', () async {
      service.seed('u1', 'A' * 20, DateTime(2026, 11, 1), revoked: true);
      service.seed('u1', 'B' * 20, DateTime(2026, 11, 2));
      service.seed('u1', 'C' * 20, DateTime(2026, 11, 3));
      final Result<DeviceSignIn> r = await repo.registerSignIn('u1');
      expect((r as Ok<DeviceSignIn>).value.signedOutOldest, isFalse);
    });

    test('signing in again on this phone keeps it one device', () async {
      service.seed('u1', 'A' * 20, DateTime(2026, 11, 1));
      service.seed('u1', 'B' * 20, DateTime(2026, 11, 2));
      await repo.registerSignIn('u1');
      final Result<DeviceSignIn> again = await repo.registerSignIn('u1');
      expect((again as Ok<DeviceSignIn>).value.signedOutOldest, isFalse);
      expect(service.devices['u1']!.length, 3);
    });

    test(
      'offline → needsOnline; Rules (old sign-in) → needsRecentLogin',
      () async {
        service.failNext['signIn'] = 'unavailable';
        expect(
          _errorOf(await repo.registerSignIn('u1')),
          AuthError.needsOnline,
        );
        service.failNext['signIn'] = 'permission-denied';
        expect(
          _errorOf(await repo.registerSignIn('u1')),
          AuthError.needsRecentLogin,
        );
        expect(logs.join(), isNot(contains('Pixel')), reason: 'codes only');
      },
    );
  });

  test('devicesToRevoke: never this phone; one with no time yet is newest', () {
    DeviceDoc d(String id, int day) => DeviceDoc(
      id: id,
      model: '',
      appVersion: '',
      signedInAt: DateTime(2026, 11, day),
      lastSeenAt: null,
      revoked: false,
    );
    final List<DeviceDoc> list = [d('a', 1), d('b', 2), d('c', 3)];
    // "me" isn't listed yet: counted as the 4th, newest.
    expect(devicesToRevoke(list, 'me'), ['a']);
    // 5 active (a 6th race): the two oldest go.
    expect(devicesToRevoke([...list, d('e', 4)], 'me'), ['a', 'b']);
    // me is the oldest by time: still never revoked.
    expect(
      devicesToRevoke([d('me', 1), d('b', 2), d('c', 3), d('e', 4)], 'me'),
      ['b'],
    );
  });

  group('watchRevoked', () {
    test('false, then true when another phone revokes this one', () async {
      await repo.registerSignIn('u1');
      final String me = await repo.deviceId();
      final List<bool> seen = [];
      final sub = repo.watchRevoked('u1').listen(seen.add);
      await pumpEventQueue();
      await service.revoke('u1', [me]);
      await pumpEventQueue();
      expect(seen, [false, true]);
      await sub.cancel();
    });
  });

  group('revokeAll ("Sign out of all devices")', () {
    test('revokes every active device, this one too', () async {
      service.seed('u1', 'A' * 20, DateTime(2026, 11, 1));
      await repo.registerSignIn('u1');
      expect(await repo.revokeAll('u1'), isA<Ok<void>>());
      expect(service.devices['u1']!.values.every((d) => d.revoked), isTrue);
    });

    test('offline → needsOnline, nothing revoked', () async {
      service.seed('u1', 'A' * 20, DateTime(2026, 11, 1));
      service.failNext['listDevices'] = 'unavailable';
      expect(_errorOf(await repo.revokeAll('u1')), AuthError.needsOnline);
      expect(service.devices['u1']!['A' * 20]!.revoked, isFalse);
    });
  });

  group('checkIn and forget', () {
    test(
      'checkIn updates lastSeenAt; a missing doc is skipped quietly',
      () async {
        await repo.checkIn('u1'); // pre-M10 session: no doc
        expect(logs, isEmpty);
        await repo.registerSignIn('u1');
        clock = DateTime(2026, 11, 29, 8);
        await repo.checkIn('u1');
        final String me = await repo.deviceId();
        expect(
          service.devices['u1']![me]!.lastSeenAt,
          DateTime(2026, 11, 29, 8),
        );
      },
    );

    test('forgetThisDevice removes this phone; errors are ignored', () async {
      await repo.registerSignIn('u1');
      await repo.forgetThisDevice('u1');
      expect(service.devices['u1'], isEmpty);
      service.failNext['remove'] = 'unavailable';
      await repo.forgetThisDevice('u1'); // no throw
    });
  });
}
