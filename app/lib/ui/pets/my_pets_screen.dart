import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/ui/core/app_background.dart';
import 'package:furkeeper/ui/core/pet_avatar.dart';
import 'package:furkeeper/ui/core/secondary_button.dart';
import 'package:furkeeper/ui/home/loading_skeleton_view.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';
import 'package:furkeeper/ui/pets/no_pets_view.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/pet_summary.dart';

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
                child: Text(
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
        // "+ Add" pill: Teal 700, ~40 px (44 px tap area).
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

/// "In loving memory" above the memorial pets (BR-10): a small coral heart,
/// 15/700 secondary text. The list adds the gap above it.
class MemorialHeading extends StatelessWidget {
  const MemorialHeading({super.key});

  static const String text = 'In loving memory';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Row(
        children: [
          const ExcludeSemantics(
            child: Icon(
              Icons.favorite_rounded,
              size: 16,
              color: AppColors.coral,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: AppTextStyles.body.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.gray,
            ),
          ),
        ],
      ),
    );
  }
}

/// One pet on My pets: the photo tile with a white details card overlapping
/// it on the right. The whole card is one tap target.
class MyPetCard extends StatelessWidget {
  const MyPetCard({
    super.key,
    required this.pet,
    required this.onTap,
    this.status,
  });

  final Pet pet;
  final VoidCallback onTap;

  /// The care chip (M4); null hides it (memorial, or still loading).
  final PetCareChip? status;

  /// How far the card reaches over the tile.
  static const double overlap = 15;

  static const List<BoxShadow> shadow = [
    BoxShadow(color: Color(0x0D111827), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0F111827), blurRadius: 20, offset: Offset(0, 8)),
  ];

  @override
  Widget build(BuildContext context) {
    final String? ageWeight = ageWeightLine(pet, DateTime.now());
    final TextStyle line = AppTextStyles.bodySmall.copyWith(
      color: AppColors.gray,
      fontWeight: FontWeight.w500,
    );
    final Widget details = Container(
      constraints: const BoxConstraints(minHeight: PetTile.height - 20),
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  pet.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.title.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
              if (pet.sex case final Sex sex)
                Icon(
                  sex == Sex.male ? Icons.male : Icons.female,
                  size: 22,
                  color: sex == Sex.male
                      ? AppColors.maleText
                      : AppColors.femaleText,
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            speciesBreedLine(pet),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: line,
          ),
          if (pet.passedAway)
            Text(
              'Forever loved',
              style: line.copyWith(fontSize: 13, fontWeight: FontWeight.w500),
            )
          else if (ageWeight != null)
            Text(ageWeight, style: line),
          if (status case final PetCareChip chip) ...[
            const SizedBox(height: 6),
            chip,
          ],
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'View details',
                style: AppTextStyles.bodySmall.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.teal700,
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColors.teal700,
              ),
            ],
          ),
        ],
      ),
    );
    final PetCareChip? chip = status;
    return Semantics(
      button: true,
      label: chip == null
          ? petCardLabel(pet)
          : '${petCardLabel(pet)}, ${chip.label}',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            PetTile(pet: pet),
            Padding(
              padding: const EdgeInsets.only(left: PetTile.width - overlap),
              child: SizedBox(width: double.infinity, child: details),
            ),
          ],
        ),
      ),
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

/// My pets status chip (prototype v2 page 7): amber "Deworming due Fri",
/// red "Heartworm overdue", or green "All up to date".
class PetCareChip extends StatelessWidget {
  const PetCareChip({super.key, required this.text, required this.status});

  static const String allGood = 'All up to date';

  /// Null = all up to date.
  final String? text;
  final CareStatus? status;

  String get label => text ?? allGood;

  @override
  Widget build(BuildContext context) {
    final (Color tint, Color dot, Color ink) = switch (status) {
      CareStatus.overdue => (
        AppColors.lightCoral,
        const Color(0xFFDC2626),
        AppColors.red,
      ),
      CareStatus.dueSoon => (
        const Color(0xFFFEF3C7),
        const Color(0xFFF59E0B),
        AppColors.amber,
      ),
      _ => (
        const Color(0xFFDCFCE7),
        const Color(0xFF16A34A),
        const Color(0xFF15803D),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodySmall.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
