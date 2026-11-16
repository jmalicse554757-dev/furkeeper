import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/models/app_user.dart';
import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository_fake.dart';
import 'package:furkeeper/data/repositories/user/user_repository_fake.dart';
import 'package:furkeeper/ui/auth/verify_email_sheet.dart';
import 'package:furkeeper/ui/auth/verify_email_viewmodel.dart';

const String _email = 'ana@example.com';

AuthRepositoryFake _auth({String email = _email}) => AuthRepositoryFake(
  users: UserRepositoryFake(),
  signedIn: AppUser(uid: 'u1', email: email),
);

/// Pumps a page with a button that opens the sheet, then opens it.
Future<void> _openSheet(
  WidgetTester tester,
  AuthRepository auth, {
  bool reduceMotion = false,
}) async {
  await tester.pumpWidget(
    Provider<AuthRepository>.value(
      value: auth,
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(disableAnimations: reduceMotion),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showVerifyEmailSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Finder get _resendButton =>
    find.widgetWithText(TextButton, VerifyEmailSheet.resendLabel);

bool _resendEnabled(WidgetTester tester) =>
    tester.widget<TextButton>(_resendButton).onPressed != null;

void main() {
  group('VerifyEmailViewModel', () {
    testWidgets('opens with the 60 s wait running and the Auth email', (
      tester,
    ) async {
      final VerifyEmailViewModel vm = VerifyEmailViewModel(
        authRepository: _auth(),
      );
      addTearDown(vm.dispose);

      expect(vm.email, _email);
      expect(vm.secondsLeft, 60);
      expect(vm.status, 'Resend in 60 s');
      expect(vm.canResend, isFalse);

      await tester.pump(const Duration(seconds: 60));
      expect(vm.canResend, isTrue);
      expect(vm.status, '');
    });

    testWidgets('resend → sent, "Sent again" and a new wait', (tester) async {
      final AuthRepositoryFake auth = _auth();
      final VerifyEmailViewModel vm = VerifyEmailViewModel(
        authRepository: auth,
      );
      addTearDown(vm.dispose);

      await vm.resend.execute(); // still waiting: nothing sent
      expect(auth.calls['resendVerificationEmail'], isNull);

      await tester.pump(const Duration(seconds: 60));
      await vm.resend.execute();

      expect(auth.calls['resendVerificationEmail'], 1);
      expect(vm.status, 'Sent again · Resend in 60 s');
      expect(vm.canResend, isFalse);
      expect(vm.error, isNull);
      await tester.pump(const Duration(seconds: 60));
    });

    for (final AuthError error in [
      AuthError.tooManyAttempts,
      AuthError.offline,
      AuthError.timeout,
    ]) {
      testWidgets('${error.name} → its message; no new wait', (tester) async {
        final AuthRepositoryFake auth = _auth();
        final VerifyEmailViewModel vm = VerifyEmailViewModel(
          authRepository: auth,
        );
        addTearDown(vm.dispose);
        await tester.pump(const Duration(seconds: 60));

        auth.failNext = error;
        await vm.resend.execute();

        expect(vm.error, error.message);
        expect(vm.canResend, isTrue);
      });
    }
  });

  group('VerifyEmailSheet', () {
    testWidgets('texts, with the email', (tester) async {
      await _openSheet(tester, _auth());

      expect(find.text(VerifyEmailSheet.title), findsOneWidget);
      expect(
        find.text(
          'We sent a link to $_email. Tap it to verify your account.',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text(VerifyEmailSheet.note), findsOneWidget);
      expect(find.text("Didn't get it?"), findsOneWidget);
      expect(find.text(VerifyEmailSheet.spamTip), findsOneWidget);
      expect(find.text(VerifyEmailSheet.delayTip), findsOneWidget);
      expect(find.text(VerifyEmailSheet.resendLabel), findsOneWidget);
      expect(find.text('Resend in 60 s'), findsOneWidget);
      expect(find.text(VerifyEmailSheet.okLabel), findsOneWidget);
    });

    testWidgets('semantics: header title, readable tips, 44 px targets', (
      tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await _openSheet(tester, _auth());

      expect(
        tester.getSemantics(find.text(VerifyEmailSheet.title)),
        isSemantics(isHeader: true),
      );
      expect(find.bySemanticsLabel(VerifyEmailSheet.spamTip), findsOneWidget);
      expect(find.bySemanticsLabel(VerifyEmailSheet.delayTip), findsOneWidget);
      expect(tester.getSize(_resendButton).height, greaterThanOrEqualTo(44));
      expect(tester.getSize(_resendButton).width, greaterThanOrEqualTo(44));
      expect(
        tester
            .getSize(
              find.widgetWithText(FilledButton, VerifyEmailSheet.okLabel),
            )
            .height,
        greaterThanOrEqualTo(44),
      );
      semantics.dispose();
    });

    testWidgets('"OK, got it" closes it', (tester) async {
      await _openSheet(tester, _auth());
      await tester.ensureVisible(find.text(VerifyEmailSheet.okLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(VerifyEmailSheet.okLabel));
      await tester.pumpAndSettle();
      expect(find.text(VerifyEmailSheet.title), findsNothing);
    });

    testWidgets('Back closes it', (tester) async {
      await _openSheet(tester, _auth());
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(VerifyEmailSheet.title), findsNothing);
    });

    testWidgets('dragging down closes it', (tester) async {
      await _openSheet(tester, _auth());
      // From the drag handle at the top (the content itself may scroll).
      final Rect sheet = tester.getRect(find.byType(BottomSheet));
      await tester.flingFrom(
        Offset(sheet.center.dx, sheet.top + 12),
        const Offset(0, 600),
        1500,
      );
      await tester.pumpAndSettle();
      expect(find.text(VerifyEmailSheet.title), findsNothing);
    });

    testWidgets('resend: off for 60 s, then sends and shows "Sent again"', (
      tester,
    ) async {
      final AuthRepositoryFake auth = _auth();
      await _openSheet(tester, auth);
      expect(_resendEnabled(tester), isFalse);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Resend in 59 s'), findsOneWidget);

      await tester.pump(const Duration(seconds: 59));
      expect(_resendEnabled(tester), isTrue);
      expect(find.textContaining('Resend in'), findsNothing);

      await tester.tap(_resendButton);
      await tester.pump();
      expect(auth.calls['resendVerificationEmail'], 1);
      expect(find.text('Sent again · Resend in 60 s'), findsOneWidget);
      expect(_resendEnabled(tester), isFalse);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Sent again · Resend in 59 s'), findsOneWidget);
    });

    testWidgets('too many requests → its message under the link', (
      tester,
    ) async {
      final AuthRepositoryFake auth = _auth();
      await _openSheet(tester, auth);
      await tester.pump(const Duration(seconds: 60));

      auth.failNext = AuthError.tooManyAttempts;
      await tester.tap(_resendButton);
      await tester.pump();

      expect(find.text(AuthError.tooManyAttempts.message!), findsOneWidget);
    });

    testWidgets('icon fades and scales in (300 ms)', (tester) async {
      await _openSheet(tester, _auth());
      final TweenAnimationBuilder<double> icon = tester.widget(
        find.byKey(const ValueKey('verifyIcon')),
      );
      expect(icon.duration, const Duration(milliseconds: 300));
      expect(icon.tween.begin, 0);
    });

    testWidgets('reduce motion: no icon animation (BR-30)', (tester) async {
      await _openSheet(tester, _auth(), reduceMotion: true);
      final TweenAnimationBuilder<double> icon = tester.widget(
        find.byKey(const ValueKey('verifyIcon')),
      );
      expect(icon.duration, Duration.zero);
      expect(icon.tween.begin, 1);
    });

    testWidgets('a 60-character email wraps on a 360 px screen (no overflow)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final String longEmail = '${'a' * 48}@example.com';
      expect(longEmail.length, 60);

      await _openSheet(tester, _auth(email: longEmail));

      expect(tester.takeException(), isNull);
      final Finder text = find.textContaining(longEmail, findRichText: true);
      expect(text, findsOneWidget);
      final Rect box = tester.getRect(text);
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThanOrEqualTo(360));
      // Wrapped onto more than one line (one body line is about 24 px).
      expect(box.height, greaterThan(30));
    });
  });
}
