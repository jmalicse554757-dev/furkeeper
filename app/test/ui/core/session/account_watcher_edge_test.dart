import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/account/account_repository_fake.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/device/device_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/core/session/account_watcher.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';

/// Edge cases of the M10 account upkeep (BR-06, BR-36, email copy).
/// The main behaviour is in account_watcher_test.dart; these check the
/// corners: how often the device step runs, which notices win, and what
/// happens when a step fails.
void main() {
  const AppUser ana = AppUser(uid: 'u1', email: 'ana@example.com');
  const UserProfile profile = UserProfile(
    name: 'Ana',
    email: 'ana@example.com',
    policyVersion: 'v1',
  );

  late UserRepositoryFake users;
  late AuthRepositoryFake auth;
  late DeviceRepositoryFake devices;
  late AccountRepositoryFake account;
  late AccountNotices notices;
  late List<String> logs;
  late AccountWatcher watcher;

  void make({AppUser? signedIn, UserProfile? p = profile}) {
    users = UserRepositoryFake(
      profiles: {'u1': ?p},
    );
    auth = AuthRepositoryFake(users: users, signedIn: signedIn);
    devices = DeviceRepositoryFake();
    account = AccountRepositoryFake(auth);
    notices = AccountNotices();
    logs = [];
    watcher = AccountWatcher(
      auth: auth,
      users: users,
      devices: devices,
      account: account,
      notices: notices,
      log: logs.add,
    );
    addTearDown(watcher.dispose);
  }

  Future<void> signInAs(AppUser user) async {
    auth.googleAccount = user;
    await auth.signInWithGoogle();
    await pumpEventQueue();
    await watcher.idle;
  }

  group('the device step runs once per run, not per profile event', () {
    test('startup check-in is not repeated when the profile changes', () async {
      make(signedIn: ana);
      await pumpEventQueue();
      await watcher.idle;
      expect(devices.calls['checkIn'], 1);

      users.setProfile('u1', profile.copyWith(name: 'Ana Cruz'));
      await pumpEventQueue();
      expect(devices.calls['checkIn'], 1);
      expect(devices.calls['registerSignIn'], isNull);
    });

    test('a second auth event for the same user does not register again', () async {
      make();
      await pumpEventQueue();
      await signInAs(ana);
      expect(devices.calls['registerSignIn'], 1);

      // Firebase re-sends the same user (e.g. a token refresh).
      await auth.signInWithGoogle();
      await pumpEventQueue();
      expect(devices.calls['registerSignIn'], 1);
      expect(devices.calls['checkIn'], isNull);
    });

    test('the oldest-device notice only comes from a registration', () async {
      make(signedIn: ana);
      devices.nextSignedOutOldest = true;
      await pumpEventQueue();
      await watcher.idle;
      expect(devices.calls['checkIn'], 1);
      expect(devices.calls['registerSignIn'], isNull);
      expect(notices.pending, isNull);
    });

    test('sign out then sign in: registration again, no second check-in', () async {
      make(signedIn: ana);
      await pumpEventQueue();
      await watcher.idle;
      expect(devices.calls['checkIn'], 1);

      await auth.signOut();
      await pumpEventQueue();
      await signInAs(ana);

      expect(devices.calls['checkIn'], 1);
      expect(devices.calls['registerSignIn'], 1);
    });
  });

  group('the revoked watch', () {
    test('a revoke that happened before the app started signs out', () async {
      make(signedIn: ana);
      devices.revokeThisPhone(); // while the app was closed: no listener yet
      await pumpEventQueue();
      await watcher.idle;
      await pumpEventQueue();

      expect(notices.pending, AccountNotice.revokedByNewDevice);
      expect(account.calls['signOut'], 1);
    });

    test('a repeated revoked flag signs out only once', () async {
      make(signedIn: ana);
      await pumpEventQueue();
      await watcher.idle;

      devices.revokeThisPhone();
      devices.revokeThisPhone();
      await pumpEventQueue();

      expect(account.calls['signOut'], 1);
    });

    test('a failed registration is retried at the next sign-in', () async {
      make();
      await pumpEventQueue();
      devices.failNext = AuthError.needsOnline;
      await signInAs(ana);
      expect(devices.calls['registerSignIn'], 1);

      await auth.signOut();
      await pumpEventQueue();
      await signInAs(ana);
      expect(devices.calls['registerSignIn'], 2);

      // Now the watch exists: the flag signs this phone out.
      devices.revokeThisPhone();
      await pumpEventQueue();
      expect(notices.pending, AccountNotice.revokedByNewDevice);
      expect(account.calls['signOut'], 1);
    });
  });

  group('when a step fails', () {
    test('a failed deletion cancel shows no notice and logs it', () async {
      make();
      users.setProfile(
        'u1',
        profile.copyWith(deletionRequestedAt: DateTime(2026, 11, 20)),
      );
      users.failNextWrite = AuthError.unknown;
      await pumpEventQueue();
      await signInAs(ana);
      await pumpEventQueue();

      expect(notices.pending, isNull);
      expect(logs, contains('Deletion cancel failed'));
    });

    test('a failed email copy is tried again at the next profile event', () async {
      make();
      await pumpEventQueue();
      users.failNextWrite = AuthError.unknown;
      await signInAs(
        const AppUser(uid: 'u1', email: 'ana.new@example.com'),
      );
      await pumpEventQueue();
      expect(notices.pending, isNull);
      expect(users.profileOf('u1')!.email, 'ana@example.com');

      users.setProfile('u1', profile);
      await pumpEventQueue();
      await pumpEventQueue();

      expect(users.profileOf('u1')!.email, 'ana.new@example.com');
      expect(notices.pending, AccountNotice.emailChanged);
    });
  });

  group('the notices queue', () {
    test('a second notice waits and comes after the first', () {
      final AccountNotices n = AccountNotices();
      n.show(AccountNotice.deletionScheduled);
      n.show(AccountNotice.emailChanged);

      expect(n.pending, AccountNotice.deletionScheduled);
      expect(n.take(), AccountNotice.deletionScheduled);
      expect(n.pending, AccountNotice.emailChanged);
      expect(n.take(), AccountNotice.emailChanged);
      expect(n.take(), isNull);
      expect(n.pending, isNull);
    });

    test('3 notices added in one go are shown in order', () {
      final AccountNotices n = AccountNotices()
        ..show(AccountNotice.deletionCancelled)
        ..show(AccountNotice.oldestDeviceSignedOut)
        ..show(AccountNotice.emailChanged);

      expect([n.take(), n.take(), n.take()], [
        AccountNotice.deletionCancelled,
        AccountNotice.oldestDeviceSignedOut,
        AccountNotice.emailChanged,
      ]);
      expect(n.pending, isNull);
    });

    test('the same notice added twice is shown once', () {
      final AccountNotices n = AccountNotices()
        ..show(AccountNotice.emailChanged)
        ..show(AccountNotice.emailChanged);

      expect(n.take(), AccountNotice.emailChanged);
      expect(n.take(), isNull);
      expect(n.pending, isNull);
    });

    test('withdraw only drops the notice it names', () {
      final AccountNotices n = AccountNotices()
        ..show(AccountNotice.deletionScheduled)
        ..withdraw(AccountNotice.emailChanged);
      expect(n.pending, AccountNotice.deletionScheduled);

      n.withdraw(AccountNotice.deletionScheduled);
      expect(n.pending, isNull);
    });

    test('a sign-out notice waits for signedOut, never for ready', () {
      final AccountNotices n = AccountNotices()
        ..show(AccountNotice.revokedByNewDevice);
      expect(noticeToShow(n, SessionStatus.ready), isNull);
      expect(noticeToShow(n, SessionStatus.needsConsent), isNull);
      expect(noticeToShow(n, SessionStatus.loading), isNull);
      expect(
        noticeToShow(n, SessionStatus.signedOut),
        AccountNotice.revokedByNewDevice,
      );
    });
  });
}
