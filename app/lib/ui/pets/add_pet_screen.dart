import 'package:flutter/material.dart';

import 'package:furkeeper/ui/core/placeholder_screen.dart';

class AddPetScreen extends StatelessWidget {
  const AddPetScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(number: 5, name: 'Add first pet');
  }
}
