import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/profile/widgets/relogin_sheet.dart';

/// A successful re-login closes only the sheet, never the screen under it
/// (the sheet may rebuild again before its pop runs).
void main() {
  testWidgets('re-login closes the sheet once and returns true', (
    tester,
  ) async {
    final AuthRepositoryFake auth = AuthRepositoryFake(
      users: UserRepositoryFake(),
      signedIn: const AppUser(
        uid: 'u1',
        email: 'ana@example.com',
        providerIds: ['password'],
      ),
    )..reauthPassword = 'secret123';
    bool? result;
    await tester.pumpWidget(
      Provider<AuthRepository>.value(
        value: auth,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  const Text('Screen under the sheet'),
                  TextButton(
                    onPressed: () async =>
                        result = await showReloginSheet(context),
                    child: const Text('open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'secret123');
    await tester.tap(find.text(ReloginSheet.continueLabel));
    // Several rebuilds before the post-frame pop: still one pop.
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(find.text(ReloginSheet.title), findsNothing);
    expect(find.text('Screen under the sheet'), findsOneWidget);
  });
}
