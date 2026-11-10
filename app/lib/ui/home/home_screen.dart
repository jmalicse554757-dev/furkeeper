import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/ui/core/placeholder_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return PlaceholderScreen(
      number: 6,
      name: 'Home',
      actions: [
        if (kDebugMode)
          IconButton(
            tooltip: 'Screen gallery',
            icon: const Icon(Icons.grid_view),
            onPressed: () => context.pushNamed(AppRouteNames.gallery),
          ),
      ],
    );
  }
}
