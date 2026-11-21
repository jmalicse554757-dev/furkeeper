import 'package:flutter/material.dart';

import 'package:furkeeper/ui/core/widgets/placeholder_screen.dart';

/// A state shown inside another screen, so it has no route.
class NoInternetView extends StatelessWidget {
  const NoInternetView({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderBody(number: 29, name: 'No internet');
  }
}
