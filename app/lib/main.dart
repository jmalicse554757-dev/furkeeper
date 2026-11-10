import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_theme.dart';
import 'package:furkeeper/ui/core/theme_preview_screen.dart';

void main() {
  runApp(const FurKeeperApp());
}

class FurKeeperApp extends StatelessWidget {
  const FurKeeperApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FurKeeper',
      theme: AppTheme.light,
      home: const ThemePreviewScreen(),
    );
  }
}
