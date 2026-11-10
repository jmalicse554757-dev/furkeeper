import 'package:flutter/material.dart';

import 'package:furkeeper/ui/core/placeholder_screen.dart';

/// A state shown inside another screen, so it has no route.
class LoadingSkeletonView extends StatelessWidget {
  const LoadingSkeletonView({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderBody(number: 19, name: 'Loading skeleton');
  }
}
