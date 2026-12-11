import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';
import 'package:furkeeper/ui/core/widgets/secondary_button.dart';
import 'package:furkeeper/ui/core/widgets/loading_skeleton_view.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';
import 'package:furkeeper/ui/pets/no_pets_view.dart';
import 'package:furkeeper/ui/pets/widgets/memorial.dart';
import 'package:furkeeper/ui/pets/widgets/my_pet_card.dart';
import 'package:furkeeper/utils/buddy_help.dart';
import 'package:furkeeper/ui/core/widgets/buddy_help_button.dart';
import 'package:furkeeper/ui/core/widgets/responsive_text.dart';

/// My pets (screen 33, prototype v2 page 7): the Pets tab.
class MyPetsScreen extends StatelessWidget {
  const MyPetsScreen({super.key});

  /// The page color behind the white cards.
  static const Color pageColor = Color(0xFFF6F7F8);

  static void _addPet(BuildContext context, MyPetsViewModel viewModel) {
    if (!viewModel.canAdd) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text(MyPetsViewModel.limitMessage)),
        );
      return;
    }
    context.pushNamed(AppRouteNames.addPet);
  }

  static Widget _card(
    BuildContext context,
    MyPetsViewModel viewModel,
    Pet pet,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.s16),
    child: MyPetCard(
      pet: pet,
      status: viewModel.showsChip(pet)
          ? PetCareChip(
              text: viewModel.chipFor(pet),
              status: viewModel.chipStatus(pet),
            )
          : null,
      onTap: () => context.goNamed(
        AppRouteNames.petDetails,
        pathParameters: {AppRouteParams.petId: pet.id},
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final MyPetsViewModel viewModel = context.read<MyPetsViewModel>();
    return Scaffold(
      body: AppBackground(
        page: pageColor,
        child: SafeArea(
          bottom: false,
          child: ListenableBuilder(
            listenable: viewModel,
            builder: (context, _) {
              if (viewModel.loading) {
                return const LoadingSkeletonView(
                  layout: SkeletonLayout.list,
                  background: false,
                );
              }
              if (viewModel.error != null) {
                return _LoadError(onRetry: viewModel.retry);
              }
              final List<Pet> pets = viewModel.pets;
              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter,
                  AppSpacing.s24,
                  AppSpacing.gutter,
                  AppSpacing.s32,
                ),
                children: [
                  _Header(
                    countText: pets.isEmpty ? null : viewModel.countText,
                    onAdd: () => _addPet(context, viewModel),
                  ),
                  const SizedBox(height: AppSpacing.s24),
                  if (pets.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.s48),
                      child: NoPetsView(
                        onAddPet: () => _addPet(context, viewModel),
                        onOpenGuide: () =>
                            context.pushNamed(AppRouteNames.guide),
                      ),
                    )
                  else ...[
                    for (final Pet pet in pets.where((p) => !p.passedAway))
                      _card(context, viewModel, pet),
                    if (pets.any((p) => p.passedAway)) ...[
                      const SizedBox(height: AppSpacing.s8),
                      const MemorialHeading(),
                      const SizedBox(height: AppSpacing.s16),
                      for (final Pet pet in pets.where((p) => p.passedAway))
                        _card(context, viewModel, pet),
                    ],
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.countText, required this.onAdd});

  final String? countText;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final String? count = countText;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: FittedTitle(
                  'My pets',
                  style: AppTextStyles.display.copyWith(fontSize: 28),
                ),
              ),
              if (count != null)
                Text(
                  count,
                  style: AppTextStyles.bodySmall.copyWith(
                    fontSize: 13,
                    color: AppColors.gray,
                  ),
                ),
            ],
          ),
        ),
        const BuddyHelpButton(screen: HelpScreen.pets),
        const SizedBox(width: 4),
        // "+ Add" pill: Teal 700, ~40 px (48 px tap area, padded).
        FilledButton.icon(
          onPressed: onAdd,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 40),
            fixedSize: const Size.fromHeight(40),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            tapTargetSize: MaterialTapTargetSize.padded,
            textStyle: AppTextStyles.button.copyWith(fontSize: 15),
          ),
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text('Add'),
        ),
      ],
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
