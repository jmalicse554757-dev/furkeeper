import 'package:flutter/material.dart';

import 'package:furkeeper/ui/auth/verify_email_sheet.dart';
import 'package:furkeeper/ui/pets/pet_form_screen.dart';

/// Route `extra` for Add pet, sent only by Consent after sign-up: the
/// first-time mode (Mochi bubble, Skip, "Add your first pet").
/// [verifyEmail] opens the "Verify your email" sheet once (email sign-up
/// only, not Google). Lost after an app restart → normal mode.
class AddPetFirstTime {
  const AddPetFirstTime({this.verifyEmail = false});

  final bool verifyEmail;
}

/// Screen 5. The form and its mode come from the PetFormViewModel the
/// router provides.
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
  Widget build(BuildContext context) => const PetFormScreen();
}
