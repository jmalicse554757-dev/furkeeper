import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:furkeeper/app/router/app_router.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';

/// Shared startup. Each flavor has its own entry file, such as main_dev.dart,
/// that does its setup and then calls this with its providers.
void bootstrap(List<SingleChildWidget> providers) {
  runApp(MultiProvider(providers: providers, child: const FurKeeperApp()));
}

class FurKeeperApp extends StatefulWidget {
  const FurKeeperApp({super.key});

  @override
  State<FurKeeperApp> createState() => _FurKeeperAppState();
}

class _FurKeeperAppState extends State<FurKeeperApp> {
  // Created once, not on every build: it listens to the session and draft.
  late final GoRouter _router = createAppRouter(
    session: context.read<SessionViewModel>(),
    signUpDraft: context.read<SignUpDraft>(),
    logRoutes: kDebugMode,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'FurKeeper',
      theme: AppTheme.light,
      routerConfig: _router,
    );
  }
}
