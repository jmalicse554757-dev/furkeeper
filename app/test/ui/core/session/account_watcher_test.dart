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

/// M10 account upkeep: BR-06 devices, BR-36 grace-period cancel, email
/// copy after a verify-and-change link, and when notices show.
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
  late AccountWatcher watcher;

  void make({AppUser? signedIn, UserProfile? p = profile}) {
    users = UserRepositoryFake(profiles: {'u1': ?p});
    auth = AuthRepositoryFake(users: users, signedIn: signedIn);
    devices = DeviceRepositoryFake();
    account = AccountRepositoryFake(auth);
    notices = AccountNotices();
    watcher = AccountWatcher(
      auth: auth,
      users: users,
      devices: devices,
      account: account,
      notices: notices,
      log: (_) {},
    );
    addTearDown(watcher.dispose);
  }

  Future<void> signInWithGoogle(AppUser user) async {
    auth.googleAccount = user;
    await auth.signInWithGoogle();
    await pumpEventQueue();
    await watcher.idle;
  }

  group('BR-06 devices', () {
    test(
      'app start with a remembered user: check in, never register',
      () async {
        make(signedIn: ana);
        await pumpEventQueue();
        await watcher.idle;
        expect(devices.calls['checkIn'], 1);
        expect(devices.calls['registerSignIn'], isNull);
      },
    );

    test('a real sign-in registers this phone', () async {
      make();
      await pumpEventQueue();
      await signInWithGoogle(ana);
      expect(devices.calls['registerSignIn'], 1);
      expect(devices.calls['checkIn'], isNull);
      expect(notices.pending, isNull);
    });

    test('4th device: "We signed out your oldest device."', () async {
      make();
      await pumpEventQueue();
      devices.nextSignedOutOldest = true;
      await signInWithGoogle(ana);
      expect(notices.pending, AccountNotice.oldestDeviceSignedOut);
    });

    test('revoked by another phone: notice + sign-out', () async {
      make(signedIn: ana);
      await pumpEventQueue();
      await watcher.idle;
      devices.revokeThisPhone();
      await pumpEventQueue();
      expect(notices.pending, AccountNotice.revokedByNewDevice);
      expect(account.calls['signOut'], 1);
      expect(auth.currentUser, isNull);
    });

    test('registration failed: an old revoked flag never signs out', () async {
      make();
      await pumpEventQueue();
      devices.failNext = AuthError.needsOnline;
      await signInWithGoogle(ana);
      devices.revokeThisPhone();
      await pumpEventQueue();
      expect(account.calls['signOut'], isNull);
      expect(auth.currentUser, isNotNull);
    });

    test('no profile yet (consent first): devices wait for it', () async {
      make(p: null);
      await pumpEventQueue();
      auth.googleAccount = ana;
      await auth.signInWithGoogle();
      await pumpEventQueue();
      expect(devices.calls['registerSignIn'], isNull);
      users.setProfile('u1', profile);
      await pumpEventQueue();
      await watcher.idle;
      expect(devices.calls['registerSignIn'], 1);
    });
  });

  group('BR-36 grace period', () {
    test(
      'signing in with a pending deletion cancels it: "Welcome back!"',
      () async {
        make();
        users.setProfile(
          'u1',
          profile.copyWith(deletionRequestedAt: DateTime(2026, 11, 20)),
        );
        await pumpEventQueue();
        await signInWithGoogle(ana);
        await pumpEventQueue();
        expect(users.profileOf('u1')!.deletionRequestedAt, isNull);
        expect(notices.pending, AccountNotice.deletionCancelled);
      },
    );

    test('no pending deletion: nothing to cancel', () async {
      make(signedIn: ana);
      await pumpEventQueue();
      await watcher.idle;
      expect(notices.pending, isNull);
    });
  });

  group('email copy (after the verify-and-change link)', () {
    test('a new account email is copied into the profile', () async {
      make();
      await pumpEventQueue();
      await signInWithGoogle(
        const AppUser(uid: 'u1', email: 'ana.new@example.com'),
      );
      await pumpEventQueue();
      expect(auth.calls['refreshToken'], 1);
      expect(users.profileOf('u1')!.email, 'ana.new@example.com');
      expect(notices.pending, AccountNotice.emailChanged);
    });

    test('same email in another case: nothing to copy', () async {
      make();
      await pumpEventQueue();
      await signInWithGoogle(
        const AppUser(uid: 'u1', email: 'ANA@example.com'),
      );
      expect(auth.calls['refreshToken'], isNull);
    });
  });

  group('when a notice shows', () {
    test('sign-out notices wait for signedOut; others for ready', () {
      final AccountNotices n = AccountNotices()
        ..show(AccountNotice.deletionScheduled);
      expect(noticeToShow(n, SessionStatus.ready), isNull);
      expect(noticeToShow(n, SessionStatus.loading), isNull);
      expect(
        noticeToShow(n, SessionStatus.signedOut),
        AccountNotice.deletionScheduled,
      );
      // The ready notice waits behind the one already in the queue.
      n.show(AccountNotice.deletionCancelled);
      expect(
        noticeToShow(n, SessionStatus.signedOut),
        AccountNotice.deletionScheduled,
      );
      expect(noticeToShow(n, SessionStatus.ready), isNull);
      expect(n.take(), AccountNotice.deletionScheduled);
      expect(
        noticeToShow(n, SessionStatus.ready),
        AccountNotice.deletionCancelled,
      );
      expect(noticeToShow(AccountNotices(), SessionStatus.ready), isNull);
    });

    test('every notice has a side', () {
      for (final AccountNotice n in AccountNotice.values) {
        expect(n.message, isNotEmpty);
        expect(n.afterSignOut, isA<bool>());
      }
      expect(AccountNotice.revokedByNewDevice.afterSignOut, isTrue);
      expect(AccountNotice.signedOutEverywhere.afterSignOut, isTrue);
      expect(AccountNotice.oldestDeviceSignedOut.afterSignOut, isFalse);
    });
  });
}
