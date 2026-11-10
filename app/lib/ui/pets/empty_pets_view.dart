import 'package:flutter/material.dart';

import 'package:furkeeper/ui/core/placeholder_screen.dart';

/// A state shown inside another screen, so it has no route.
class EmptyPetsView extends StatelessWidget {
  const EmptyPetsView({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderBody(number: 17, name: 'Empty: no pets yet');
  }
}
