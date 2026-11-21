import 'package:flutter/material.dart';

import 'package:furkeeper/ui/core/widgets/placeholder_screen.dart';

class BuddyPlaygroundScreen extends StatelessWidget {
  const BuddyPlaygroundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(
      number: 21,
      name: 'Buddy actions playground',
    );
  }
}
