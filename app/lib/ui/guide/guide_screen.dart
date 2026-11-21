import 'package:flutter/material.dart';

import 'package:furkeeper/ui/core/widgets/placeholder_screen.dart';

class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(number: 31, name: 'Pet care guide');
  }
}
