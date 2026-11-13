import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_router.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/session/session_state.dart';

import 'fake_session.dart';

/// Pumps the whole app with fakes (no Firebase, no prefs plugin, no
/// network). Starts at Splash, like the real app.
///
/// By default the session is ready, so the app settles on Home.
Future<GoRouter> pumpApp(
  WidgetTester tester, {
  SessionState? session,
  SignUpDraft? signUpDraft,
  bool includeDevRoutes = true,
  OnboardingRepository? onboardingRepository,
  bool settle = true,
}) async {
  final SignUpDraft draft = signUpDraft ?? SignUpDraft();
  final GoRouter router = createAppRouter(
    session: session ?? FakeSession(),
    signUpDraft: draft,
    includeDevRoutes: includeDevRoutes,
    splashMinDisplay: Duration.zero,
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<OnboardingRepository>.value(
          value: onboardingRepository ?? OnboardingRepositoryFake(seen: true),
        ),
        Provider<PetRepository>(create: (_) => PetRepositoryFake()),
        ChangeNotifierProvider<SignUpDraft>.value(value: draft),
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return router;
}
