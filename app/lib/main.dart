import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/di/providers.dart';
import 'package:furkeeper/app/router/app_router.dart';
import 'package:furkeeper/app/theme/app_theme.dart';

final GoRouter _router = createAppRouter();

/// Shared startup. Each flavor has its own entry file, such as main_dev.dart,
/// that does its setup and then calls this.
void bootstrap() {
  runApp(MultiProvider(providers: appProviders, child: const FurKeeperApp()));
}

class FurKeeperApp extends StatelessWidget {
  const FurKeeperApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'FurKeeper',
      theme: AppTheme.light,
      routerConfig: _router,
    );
  }
}
