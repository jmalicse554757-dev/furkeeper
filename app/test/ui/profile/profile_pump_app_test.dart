import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/repositories/account/account_repository_fake.dart';
import 'package:furkeeper/data/repositories/device/device_repository.dart';
import 'package:furkeeper/data/repositories/device/device_repository_fake.dart';
import 'package:furkeeper/data/repositories/export/data_export_repository.dart';
import 'package:furkeeper/data/repositories/export/data_export_repository_fake.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';

import '../../helpers/fake_profile_photo_service.dart';
import '../../helpers/pump_app.dart';

/// Codex C12 builds screens 11/30/28/25 on these: they must be there by
/// default.
void main() {
  testWidgets('pumpApp provides the M10 fakes by default', (tester) async {
    final GoRouter router = await pumpApp(tester);
    final BuildContext context =
        router.routerDelegate.navigatorKey.currentContext!;
    expect(context.read<AccountRepository>(), isA<AccountRepositoryFake>());
    expect(
      context.read<DataExportRepository>(),
      isA<DataExportRepositoryFake>(),
    );
    expect(context.read<DeviceRepository>(), isA<DeviceRepositoryFake>());
    expect(context.read<ProfilePhotoService>(), isA<FakeProfilePhotoService>());
    expect(context.read<AccountNotices>(), isA<AccountNotices>());
  });
}
