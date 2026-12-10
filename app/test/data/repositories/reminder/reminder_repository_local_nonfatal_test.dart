import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/data/repositories/record/record_repository_fake.dart';
import 'package:furkeeper/data/repositories/reminder/reminder_repository_local.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/utils/non_fatal.dart';

import '../../../helpers/fake_local_notifications.dart';
import '../../../helpers/fake_local_prefs.dart';

/// An error whose message holds a pet's name, to prove the non-fatal report
/// never carries it.
class _SecretError implements Exception {
  @override
  String toString() => 'wiring broke for Bantay the dog';
}

class _ThrowingOnInit extends FakeLocalNotificationService {
  @override
  Future<void> init({required void Function(String payload) onTap}) async {
    throw _SecretError();
  }
}

Future<void> _settle() async {
  for (int i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('a caught background error is reported as a PII-free non-fatal', () async {
    final List<Object> reported = [];
    final UserRepositoryFake users = UserRepositoryFake(
      profiles: {
        'alice': const UserProfile(
          name: 'Alice',
          email: 'alice@example.com',
          policyVersion: 'v1.0',
        ),
      },
    );
    final ReminderRepositoryLocal repo = ReminderRepositoryLocal(
      auth: AuthRepositoryFake(users: users, signedIn: null),
      pets: PetRepositoryFake(pets: const []),
      records: RecordRepositoryFake(records: const []),
      users: users,
      notifications: _ThrowingOnInit(),
      prefs: FakeLocalPrefsService(),
      debounce: Duration.zero,
      reportError: (Object error, StackTrace stack) => reported.add(error),
    );
    addTearDown(repo.dispose);

    // Must not throw: the repository recovers and keeps running.
    await repo.start();
    await _settle();

    expect(reported, hasLength(1));
    final Object error = reported.single;
    expect(error, isA<NonFatalReport>());
    error as NonFatalReport;
    expect(error.operation, 'init');
    expect(error.errorType, '_SecretError');
    // The message that named the pet never reaches the report.
    expect(error.toString(), isNot(contains('Bantay')));
  });

  test('with no reporter wired, a caught error is still swallowed', () async {
    final UserRepositoryFake users = UserRepositoryFake(profiles: const {});
    final ReminderRepositoryLocal repo = ReminderRepositoryLocal(
      auth: AuthRepositoryFake(users: users, signedIn: null),
      pets: PetRepositoryFake(pets: const []),
      records: RecordRepositoryFake(records: const []),
      users: users,
      notifications: _ThrowingOnInit(),
      prefs: FakeLocalPrefsService(),
      debounce: Duration.zero,
    );
    addTearDown(repo.dispose);

    await expectLater(repo.start(), completes);
  });
}
