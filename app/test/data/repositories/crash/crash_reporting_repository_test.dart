import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/crash/crash_reporting_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/data/services/crash_reporting_service.dart';

const AppUser _alice = AppUser(uid: 'alice', email: 'alice@example.com');

UserProfile _profile({required bool crash}) => UserProfile(
  name: 'Alice',
  email: 'alice@example.com',
  policyVersion: 'v1.0',
  settings: UserSettings(crash: crash),
);

class _FakeCrashService implements CrashReportingService {
  final List<bool> enabledCalls = [];
  final List<Object> sent = [];
  final List<Object> nonFatal = [];

  @override
  Future<void> setEnabled(bool enabled) async => enabledCalls.add(enabled);

  @override
  Future<void> recordFlutterError(FlutterErrorDetails details) async =>
      sent.add(details.exception);

  @override
  Future<void> recordError(Object error, StackTrace stack) async =>
      sent.add(error);

  @override
  Future<void> recordNonFatalError(Object error, StackTrace stack) async =>
      nonFatal.add(error);
}

Future<void> _settle() async {
  for (int i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class _Setup {
  _Setup({
    required bool crash,
    AppUser? user = _alice,
    UserRepositoryFake? users,
  }) {
    this.users =
        users ??
        UserRepositoryFake(profiles: {'alice': _profile(crash: crash)});
    auth = AuthRepositoryFake(users: this.users, signedIn: user);
    repo = CrashReportingRepository(
      auth: auth,
      users: this.users,
      service: service,
    );
  }

  late final UserRepositoryFake users;
  late final AuthRepositoryFake auth;
  final _FakeCrashService service = _FakeCrashService();
  late final CrashReportingRepository repo;

  Future<void> start() async {
    repo.start(installErrorHandlers: false);
    await _settle();
  }
}

class _UnknownBobUsers extends UserRepositoryFake {
  _UnknownBobUsers() : super(profiles: {'alice': _profile(crash: true)});

  @override
  Stream<ProfileState> watchProfile(String uid) => uid == 'bob'
      ? const Stream<ProfileState>.empty()
      : super.watchProfile(uid);
}

void main() {
  test('crash consent off (the sign-up default): off, nothing sent', () async {
    final _Setup s = _Setup(crash: false);
    await s.start();
    expect(s.repo.enabled, isFalse);
    expect(s.service.enabledCalls, [false]);
    s.repo.recordError(StateError('boom'), StackTrace.empty);
    expect(s.service.sent, isEmpty);
    s.repo.dispose();
  });

  test('crash consent on: on, errors are sent', () async {
    final _Setup s = _Setup(crash: true);
    await s.start();
    expect(s.repo.enabled, isTrue);
    expect(s.service.enabledCalls, [true]);
    final StateError error = StateError('boom');
    s.repo.recordError(error, StackTrace.empty);
    s.repo.recordFlutterError(FlutterErrorDetails(exception: error));
    expect(s.service.sent, [error, error]);
    s.repo.dispose();
  });

  test('switching crash off on Privacy & data turns sending off', () async {
    final _Setup s = _Setup(crash: true);
    await s.start();
    s.users.setProfile('alice', _profile(crash: false));
    await _settle();
    expect(s.repo.enabled, isFalse);
    expect(s.service.enabledCalls, [true, false]);
    s.repo.recordError(StateError('boom'), StackTrace.empty);
    expect(s.service.sent, isEmpty);
    s.repo.dispose();
  });

  test('sign-out turns it off; signed out at start stays off', () async {
    final _Setup s = _Setup(crash: true);
    await s.start();
    await s.auth.signOut();
    await _settle();
    expect(s.repo.enabled, isFalse);
    expect(s.service.enabledCalls, [true, false]);
    s.repo.dispose();

    final _Setup out = _Setup(crash: true, user: null);
    await out.start();
    expect(out.repo.enabled, isFalse);
    expect(out.service.enabledCalls, [false]);
    out.repo.dispose();
  });

  test(
    'switching from consenting Alice to unknown Bob turns it off at once',
    () async {
      final _Setup s = _Setup(crash: true, users: _UnknownBobUsers());
      await s.start();
      expect(s.repo.enabled, isTrue);

      s.auth.googleAccount = const AppUser(
        uid: 'bob',
        email: 'bob@example.com',
      );
      await s.auth.signInWithGoogle();
      await _settle();
      expect(s.repo.enabled, isFalse);
      expect(s.service.enabledCalls, [true, false]);

      s.repo.recordError(StateError('must not send'), StackTrace.empty);
      expect(s.service.sent, isEmpty);
      s.repo.dispose();
    },
  );

  test('non-fatal errors follow the same consent as crashes', () async {
    final _Setup off = _Setup(crash: false);
    await off.start();
    off.repo.recordNonFatal(StateError('caught'), StackTrace.empty);
    expect(off.service.nonFatal, isEmpty);
    off.repo.dispose();

    final _Setup on = _Setup(crash: true);
    await on.start();
    final StateError error = StateError('caught');
    on.repo.recordNonFatal(error, StackTrace.empty);
    expect(on.service.nonFatal, [error]);
    expect(on.service.sent, isEmpty, reason: 'non-fatal is separate from crashes');
    on.repo.dispose();
  });

  test('the platform error handler records then chains to the previous one', () async {
    final FlutterExceptionHandler? savedFlutter = FlutterError.onError;
    final bool Function(Object, StackTrace)? savedPlatform =
        PlatformDispatcher.instance.onError;
    final List<Object> previousSaw = [];
    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      previousSaw.add(error);
      return true; // the earlier handler says it handled it
    };

    final _Setup s = _Setup(crash: true);
    try {
      s.repo.start(); // installs the chaining handlers
      await _settle();
      final StateError error = StateError('platform boom');
      final bool handled = PlatformDispatcher.instance.onError!(error, StackTrace.empty);
      expect(s.service.sent, [error], reason: 'recorded while consent is on');
      expect(previousSaw, [error], reason: 'the previous handler still runs');
      expect(handled, isTrue, reason: 'the previous handler\'s result is returned');
    } finally {
      FlutterError.onError = savedFlutter;
      PlatformDispatcher.instance.onError = savedPlatform;
      s.repo.dispose();
    }
  });
}
