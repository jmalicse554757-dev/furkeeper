import 'package:flutter/material.dart';

import 'package:furkeeper/ui/core/placeholder_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(number: 2, name: 'Welcome');
  }
}
