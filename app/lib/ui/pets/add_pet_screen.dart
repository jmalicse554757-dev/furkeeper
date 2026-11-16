import 'package:flutter/material.dart';

import 'package:furkeeper/ui/auth/verify_email_sheet.dart';
import 'package:furkeeper/ui/core/placeholder_screen.dart';

class AddPetScreen extends StatefulWidget {
  const AddPetScreen({super.key, this.showVerifyEmail = false});

  /// True right after an email sign-up: open "Verify your email" once.
  final bool showVerifyEmail;

  @override
  State<AddPetScreen> createState() => _AddPetScreenState();
}

class _AddPetScreenState extends State<AddPetScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.showVerifyEmail) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showVerifyEmailSheet(context);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(number: 5, name: 'Add first pet');
  }
}
