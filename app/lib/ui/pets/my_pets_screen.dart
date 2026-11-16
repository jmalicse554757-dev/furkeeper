import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/ui/core/app_card.dart';
import 'package:furkeeper/ui/core/secondary_button.dart';
import 'package:furkeeper/ui/home/loading_skeleton_view.dart';
import 'package:furkeeper/ui/pets/empty_pets_view.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';

/// The Pets tab. Not in the prototype; the tab needs a list of pets.
class MyPetsScreen extends StatelessWidget {
  const MyPetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final MyPetsViewModel viewModel = context.read<MyPetsViewModel>();

    return Scaffold(
      appBar: AppBar(title: const Text('My pets')),
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) {
          if (viewModel.loading) return const LoadingSkeletonView();
          if (viewModel.error != null) {
            return _LoadError(onRetry: viewModel.retry);
          }
          if (viewModel.pets.isEmpty) return const EmptyPetsView();
          return _PetList(pets: viewModel.pets);
        },
      ),
    );
  }
}

class _PetList extends StatelessWidget {
  const _PetList({required this.pets});

  final List<Pet> pets;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.gutter),
      itemCount: pets.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.s16),
      itemBuilder: (context, index) {
        final Pet pet = pets[index];
        // TODO(3D): open Pet details (screen 7); Edit moves to its ⋮ menu.
        return InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => context.pushNamed(
            AppRouteNames.editPet,
            pathParameters: {AppRouteParams.petId: pet.id},
          ),
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(pet.name, style: AppTextStyles.title),
                Text(pet.species.label, style: AppTextStyles.bodySmall),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "Couldn't load your pets.",
              textAlign: TextAlign.center,
              style: AppTextStyles.body,
            ),
            const SizedBox(height: AppSpacing.s16),
            SecondaryButton(label: 'Retry', onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}
