import 'package:flutter/material.dart';

import 'package:furkeeper/ui/core/widgets/placeholder_screen.dart';

/// A state shown inside another screen, so it has no route.
class EmptyClinicsView extends StatelessWidget {
  const EmptyClinicsView({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderBody(number: 18, name: 'Empty: no clinics found');
  }
}
