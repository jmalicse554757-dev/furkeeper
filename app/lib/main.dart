import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_router.dart';
import 'package:furkeeper/app/theme/app_theme.dart';

final GoRouter _router = createAppRouter();

void main() {
  runApp(const FurKeeperApp());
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
