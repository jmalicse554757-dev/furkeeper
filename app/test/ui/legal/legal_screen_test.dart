import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';
import 'package:furkeeper/ui/legal/legal_screen.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

/// Opens [location] with the given session and fakes.
Future<GoRouter> _open(
  WidgetTester tester,
  String location, {
  FakeSession? session,
  SignUpDraft? draft,
  AuthRepositoryFake? auth,
  UserRepositoryFake? users,
}) async {
  final GoRouter router = await pumpApp(
    tester,
    session: session ?? FakeSession(status: SessionStatus.signedOut),
    signUpDraft: draft,
    authRepository: auth,
    userRepository: users,
  );
  router.go(location);
  await tester.pumpAndSettle();
  return router;
}

void main() {
  group('Legal pages', () {
    for (final (String path, String title) in [
      (AppPaths.legalTerms, 'Terms'),
      (AppPaths.legalPrivacy, 'Privacy Policy'),
    ]) {
      testWidgets('$title shows the DRAFT banner and text', (tester) async {
        await _open(tester, path, session: FakeSession());
        // The first asset read needs a moment of real time.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        expect(find.text(title), findsWidgets);
        expect(find.text(LegalScreen.draftBanner), findsOneWidget);
        expect(find.textContaining('Phase 1 school project'), findsWidgets);
        expect(find.textContaining('{policyVersion}'), findsNothing);
      });
    }
  });
}
