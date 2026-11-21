import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'package:furkeeper/app/router/app_router.dart';
import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/ui/core/session/session_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';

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

  String? _loggedPath;

  /// The root messenger: messages that outlive a page (a pet delete that
  /// failed after its undo window).
  final GlobalKey<ScaffoldMessengerState> _messenger =
      GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<PetDeleteFailure>? _deleteFailures;

  @override
  void initState() {
    super.initState();
    // go_router's own diagnostics go to DevTools; this puts the path in the
    // `flutter run` console too. Paths hold no user data (debug only).
    if (kDebugMode) _router.routerDelegate.addListener(_logRoute);
    _deleteFailures = context.read<PetDeleteQueue>().failures.listen(
      (PetDeleteFailure failure) => _messenger.currentState?.showSnackBar(
        SnackBar(content: Text(failure.message)),
      ),
    );
  }

  void _logRoute() {
    // The top page, including pushed ones (uri keeps the base page).
    final RouteMatchList routes = _router.routerDelegate.currentConfiguration;
    if (routes.isEmpty) return;
    final String path = routes.last.matchedLocation;
    if (path == _loggedPath) return;
    _loggedPath = path;
    debugPrint('Route: $path');
  }

  @override
  void dispose() {
    if (kDebugMode) _router.routerDelegate.removeListener(_logRoute);
    _deleteFailures?.cancel();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'FurKeeper',
      theme: AppTheme.light,
      routerConfig: _router,
      scaffoldMessengerKey: _messenger,
    );
  }
}
