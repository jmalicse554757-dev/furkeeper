import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_router.dart';
import 'package:furkeeper/app/router/route_guards.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/data/repositories/onboarding/onboarding_repository_fake.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository_fake.dart';

/// Pumps the whole app with fake repositories (the real prefs plugin
/// doesn't run in tests). Starts at Splash, like the real app.
///
/// By default onboarding was already seen, so the app settles on Home.
Future<GoRouter> pumpApp(
  WidgetTester tester, {
  RouteGuards guards = const StubRouteGuards(),
  bool includeDevRoutes = true,
  OnboardingRepository? onboardingRepository,
  bool settle = true,
}) async {
  final GoRouter router = createAppRouter(
    guards: guards,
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
      ],
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return router;
}
