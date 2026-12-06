import 'package:flutter_test/flutter_test.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/models/user_profile.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/export/data_export_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_firestore_mapping.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/profile/privacy_data_viewmodel.dart';
import 'package:furkeeper/ui/profile/relogin_viewmodel.dart';

void main() {
  late UserRepositoryFake users;
  late DataExportRepositoryFake export;

  PrivacyDataViewModel make() {
    users = UserRepositoryFake(
      profiles: {
        'u1': const UserProfile(
          name: 'Ana',
          email: 'ana@example.com',
          policyVersion: 'v1',
        ),
      },
    )..acceptedAt = DateTime(2026, 11, 16, 9);
    final AuthRepositoryFake auth = AuthRepositoryFake(
      users: users,
      signedIn: const AppUser(uid: 'u1', emailVerified: true),
    );
    export = DataExportRepositoryFake();
    final PrivacyDataViewModel vm = PrivacyDataViewModel(
      auth: auth,
      users: users,
      export: export,
    );
    addTearDown(vm.dispose);
    return vm;
  }

  test('switches start off; the agreed date shows', () async {
    final PrivacyDataViewModel vm = make();
    await pumpEventQueue();
    expect(vm.crash, isFalse);
    expect(vm.tips, isFalse);
    expect(vm.agreedLabel, 'Agreed Nov 16, 2026.');
  });

  test('a switch saves the setting and logs the change (BR-34)', () async {
    final PrivacyDataViewModel vm = make();
    await pumpEventQueue();
    await vm.setCrash.execute(true);
    await pumpEventQueue();
    expect(vm.crash, isTrue);
    await vm.setTips.execute(true);
    await vm.setTips.execute(false);
    await pumpEventQueue();
    expect(vm.tips, isFalse);
    expect(
      [for (final c in users.consentChanges) (c.consent, c.value)],
      [
        (OptionalConsent.crash, true),
        (OptionalConsent.tips, true),
        (OptionalConsent.tips, false),
      ],
    );
  });

  test('a failed switch shows its message', () async {
    final PrivacyDataViewModel vm = make();
    await pumpEventQueue();
    users.failNextWrite = AuthError.offline;
    await vm.setCrash.execute(true);
    expect(vm.error, AuthError.offline.message);
  });

  test('download: ok → downloaded', () async {
    final PrivacyDataViewModel vm = make();
    await vm.download.execute();
    expect(vm.downloaded, isTrue);
    expect(export.downloads, 1);
  });

  test('download: re-login case for the sheet; other errors shown', () async {
    final PrivacyDataViewModel vm = make();
    export.failNext = AuthError.needsRecentLogin;
    await vm.download.execute();
    expect(needsRelogin(vm.download.result), isTrue);
    expect(vm.error, isNull);
    export.failNext = AuthError.exportLimit;
    await vm.download.execute();
    expect(vm.error, AuthError.exportLimit.message);
    export.failNext = AuthError.emailNotVerified;
    await vm.download.execute();
    expect(vm.error, AuthError.emailNotVerified.message);
  });

  test('privacy officer mailto uses the placeholder', () {
    expect(
      make().privacyOfficerMailto.toString(),
      'mailto:$privacyOfficerEmail',
    );
  });
}
