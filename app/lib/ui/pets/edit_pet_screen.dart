import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/pets/pet_form_screen.dart';
import 'package:furkeeper/ui/pets/pet_form_viewmodel.dart';

/// Edit pet (`/edit-pet/:petId`; not in the prototype, spec in the M3
/// plan). Finds the pet in the repository's stream by its id, then shows
/// the shared form in edit mode.
class EditPetScreen extends StatefulWidget {
  const EditPetScreen({super.key, required this.petId});

  final String petId;

  static const String goneMessage = 'This pet is no longer here.';

  @override
  State<EditPetScreen> createState() => _EditPetScreenState();
}

class _EditPetScreenState extends State<EditPetScreen> {
  late final PetRepository _repository = context.read<PetRepository>();
  StreamSubscription<PetsState>? _sub;
  PetsState _state = const PetsLoading();

  /// Made once, when the pet is first found; later list changes don't
  /// reset what the user is typing.
  PetFormViewModel? _form;

  @override
  void initState() {
    super.initState();
    _sub = _repository.watchPets().listen(_onPets);
  }

  void _onPets(PetsState state) {
    if (_form != null) return;
    if (state is PetsReady) {
      final Pet? pet = _find(state.pets);
      if (pet != null && !pet.passedAway) {
        _form = PetFormViewModel(
          petRepository: _repository,
          photos: context.read<PetPhotoService>(),
          mode: PetFormMode.edit,
          pet: pet,
        );
        unawaited(_sub?.cancel());
      }
    }
    setState(() => _state = state);
  }

  Pet? _find(List<Pet> pets) {
    for (final Pet pet in pets) {
      if (pet.id == widget.petId) return pet;
    }
    return null;
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRouteNames.home);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _form?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final PetFormViewModel? form = _form;
    if (form != null) {
      return ChangeNotifierProvider<PetFormViewModel>.value(
        value: form,
        child: const PetFormScreen(),
      );
    }
    return switch (_state) {
      // An empty cache isn't proof the pet is gone: wait for the server.
      PetsLoading() || PetsReady(fromCache: true) => const _Frame(
        child: Center(child: CircularProgressIndicator()),
      ),
      PetsFailed(:final PetException error) => _Frame(
        onBack: _back,
        message: error.error.message,
      ),
      PetsReady(:final List<Pet> pets) => _Frame(
        onBack: _back,
        message: _find(pets)?.passedAway == true
            ? PetError.passedAway.message
            : EditPetScreen.goneMessage,
      ),
    };
  }
}

/// The page around the loading and "can't edit" states.
class _Frame extends StatelessWidget {
  const _Frame({this.onBack, this.message, this.child});

  final VoidCallback? onBack;
  final String? message;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final String? text = message;
    return AuthScaffold(
      onBack: onBack,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Edit pet',
            style: AppTextStyles.display.copyWith(fontSize: 28),
          ),
        ),
        const SizedBox(height: AppSpacing.s24),
        if (text != null)
          Semantics(
            liveRegion: true,
            child: Text(
              text,
              style: AppTextStyles.body.copyWith(color: AppColors.gray),
            ),
          ),
        ?child,
      ],
    );
  }
}
