import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/profile/relogin_viewmodel.dart';
import 'package:furkeeper/utils/result.dart';

void main() {
  late AuthRepositoryFake auth;

  ReloginViewModel make({List<String> providers = const ['password']}) {
    auth = AuthRepositoryFake(
      users: UserRepositoryFake(),
      signedIn: AppUser(
        uid: 'u1',
        email: 'ana@example.com',
        providerIds: providers,
      ),
    )..reauthPassword = 'secret123';
    final ReloginViewModel vm = ReloginViewModel(auth: auth);
    addTearDown(vm.dispose);
    return vm;
  }

  test('email account: right password → done; wrong → message', () async {
    final ReloginViewModel vm = make();
    expect(vm.googleOnly, isFalse);
    expect(vm.email, 'ana@example.com');
    await vm.withPassword.execute('nope1234');
    expect(vm.done, isFalse);
    expect(vm.error, AuthError.wrongCredentials.message);
    await vm.withPassword.execute('secret123');
    expect(vm.done, isTrue);
  });

  test(
    'Google-only: continue with Google; a closed picker shows nothing',
    () async {
      final ReloginViewModel vm = make(providers: ['google.com']);
      expect(vm.googleOnly, isTrue);
      await vm.withGoogle.execute();
      expect(vm.done, isFalse);
      expect(vm.error, isNull, reason: 'cancelled shows nothing');
      auth.googleAccount = const AppUser(uid: 'u1');
      await vm.withGoogle.execute();
      expect(vm.done, isTrue);
    },
  );

  test('needsRelogin and messageFor', () {
    const Result<void> relogin = Result.error(
      AuthException(AuthError.needsRecentLogin),
    );
    const Result<void> offline = Result.error(AuthException(AuthError.offline));
    expect(needsRelogin(relogin), isTrue);
    expect(needsRelogin(offline), isFalse);
    expect(needsRelogin(null), isFalse);
    expect(messageFor(relogin), isNull);
    expect(messageFor(offline), AuthError.offline.message);
    expect(messageFor(const Result<void>.ok(null)), isNull);
  });

  test('AccountNotices: show, take once, withdraw only the same one', () {
    final AccountNotices notices = AccountNotices();
    notices.show(AccountNotice.deletionCancelled);
    notices.withdraw(AccountNotice.deletionScheduled);
    expect(notices.pending, AccountNotice.deletionCancelled);
    expect(notices.take(), AccountNotice.deletionCancelled);
    expect(notices.take(), isNull);
  });
}
