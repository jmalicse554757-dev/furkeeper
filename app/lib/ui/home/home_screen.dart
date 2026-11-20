import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/ui/core/app_background.dart';
import 'package:furkeeper/ui/core/buddy_image.dart';
import 'package:furkeeper/ui/core/pet_avatar.dart';
import 'package:furkeeper/ui/core/secondary_button.dart';
import 'package:furkeeper/ui/home/home_viewmodel.dart';
import 'package:furkeeper/ui/home/loading_skeleton_view.dart';
import 'package:furkeeper/ui/pets/my_pets_screen.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';
import 'package:furkeeper/ui/pets/no_pets_view.dart';
import 'package:furkeeper/utils/pet_summary.dart';

/// Home (screen 6, prototype v2 page 6) with its Loading (19) and No pets
/// yet (17) states.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  /// Add a pet, or the BR-07 message at 20 pets.
  static void addPet(BuildContext context, HomeViewModel vm) {
    if (!vm.canAdd) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text(MyPetsViewModel.limitMessage)),
        );
      return;
    }
    context.pushNamed(AppRouteNames.addPet);
  }

  @override
  Widget build(BuildContext context) {
    final HomeViewModel vm = context.read<HomeViewModel>();
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        if (vm.loading) return const LoadingSkeletonView();
        if (vm.error != null) {
          return _LoadError(onRetry: vm.retry);
        }
        if (!vm.hasPets) return _NoPetsHome(vm: vm);
        return _HomeWithPets(vm: vm);
      },
    );
  }
}

/// Home with pets (page 6). Before M4: no Today list, no progress bar.
class _HomeWithPets extends StatelessWidget {
  const _HomeWithPets({required this.vm});

  final HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        AppBackground(
          page: MyPetsScreen.pageColor,
          child: SafeArea(
            bottom: false,
            child: ListView(
              // Room for Mochi at the bottom right.
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.gutter,
                AppSpacing.s24,
                AppSpacing.gutter,
                120,
              ),
              children: [
                _Header(greeting: vm.greeting, name: vm.firstName),
                const SizedBox(height: AppSpacing.s24),
                const _NextUpCard(),
                const SizedBox(height: AppSpacing.s32),
                _MyPetsRow(vm: vm),
              ],
            ),
          ),
        ),
        // Mochi still for now (tip bubble and help menu come in M8).
        const Positioned(
          right: AppSpacing.s16,
          bottom: AppSpacing.s8,
          child: ExcludeSemantics(child: BuddyImage(height: 96)),
        ),
      ],
    );
  }
}

/// The No pets yet state; 3E's next commit gives it page 19's header.
class _NoPetsHome extends StatelessWidget {
  const _NoPetsHome({required this.vm});

  final HomeViewModel vm;

  /// No pets yet (17, prototype v2 page 19): "Welcome," + name and SOS on
  /// top, the invite in the middle; white page with the app background.
  @override
  Widget build(BuildContext context) {
    return AppBackground(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter,
            AppSpacing.s24,
            AppSpacing.gutter,
            0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome,',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.gray,
                          ),
                        ),
                        Semantics(
                          header: true,
                          child: Text(
                            vm.firstName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.display.copyWith(fontSize: 26),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (kDebugMode)
                    IconButton(
                      tooltip: 'Screen gallery',
                      icon: const Icon(Icons.grid_view, size: 20),
                      onPressed: () => context.pushNamed(AppRouteNames.gallery),
                    ),
                  const SosPill(height: 44),
                ],
              ),
              // The invite sits in the middle; it scrolls on short screens.
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.s24,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - AppSpacing.s24 * 2,
                      ),
                      child: Center(
                        child: NoPetsView(
                          onAddPet: () => HomeScreen.addPet(context, vm),
                          onOpenGuide: () =>
                              context.pushNamed(AppRouteNames.guide),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.greeting, required this.name});

  final String greeting;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                greeting,
                style: AppTextStyles.bodySmall.copyWith(
                  fontSize: 13,
                  color: AppColors.gray,
                ),
              ),
              Semantics(
                header: true,
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.display.copyWith(fontSize: 28),
                ),
              ),
            ],
          ),
        ),
        if (kDebugMode)
          IconButton(
            tooltip: 'Screen gallery',
            icon: const Icon(Icons.grid_view, size: 20),
            onPressed: () => context.pushNamed(AppRouteNames.gallery),
          ),
        HeaderCircleButton(
          label: 'Pet care guide',
          icon: Icons.menu_book_outlined,
          background: AppColors.veryLightTeal,
          color: AppColors.teal,
          onTap: () => context.pushNamed(AppRouteNames.guide),
        ),
        const SizedBox(width: 4),
        HeaderCircleButton(
          label: 'Notifications',
          icon: Icons.notifications_none_rounded,
          background: AppColors.buttonGray,
          color: AppColors.ink,
          // The coral dot shows unread notifications (M5).
          onTap: () => context.pushNamed(AppRouteNames.notifications),
        ),
        const SizedBox(width: 4),
        const SosPill(),
      ],
    );
  }
}

/// A 40 px round header button with a 44 px tap area.
class HeaderCircleButton extends StatelessWidget {
  const HeaderCircleButton({
    super.key,
    required this.label,
    required this.icon,
    required this.background,
    required this.color,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        radius: 22,
        child: SizedBox.square(
          dimension: AppSpacing.minTouchTarget,
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: background,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: color),
            ),
          ),
        ),
      ),
    );
  }
}

/// The SOS pill → the vet map (emergency vets come in M6).
class SosPill extends StatelessWidget {
  const SosPill({super.key, this.height = 40});

  final double height;

  @override
  Widget build(BuildContext context) {
    void open() => context.goNamed(AppRouteNames.vets);
    return Semantics(
      button: true,
      label: 'SOS, find a vet',
      onTap: open,
      excludeSemantics: true,
      child: InkWell(
        onTap: open,
        borderRadius: BorderRadius.circular(height / 2),
        child: SizedBox(
          height: AppSpacing.minTouchTarget,
          child: Center(
            child: Container(
              height: height,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(height / 2),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.red,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'SOS',
                    style: AppTextStyles.bodySmall.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.red,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Next up (call 7): white card, radius 24, soft shadow. Before M4 it
/// can only say that nothing is due yet.
class _NextUpCard extends StatelessWidget {
  const _NextUpCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: MyPetCard.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'NEXT UP',
            style: AppTextStyles.bodySmall.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: AppColors.gray,
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          Text(
            HomeViewModel.nothingDueTitle,
            style: AppTextStyles.title.copyWith(
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            HomeViewModel.nothingDueBody,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
          ),
        ],
      ),
    );
  }
}

/// "My pets" with See all + Add, and a sideways row of 56 px avatars.
class _MyPetsRow extends StatelessWidget {
  const _MyPetsRow({required this.vm});

  final HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    final TextStyle link = AppTextStyles.body.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      decoration: TextDecoration.underline,
      decorationColor: AppColors.teal700,
    );
    final ButtonStyle linkStyle = TextButton.styleFrom(
      foregroundColor: AppColors.teal700,
      minimumSize: const Size(
        AppSpacing.minTouchTarget,
        AppSpacing.minTouchTarget,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      textStyle: link,
    );
    final List<Pet> pets = vm.pets;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'My pets',
                  style: AppTextStyles.title.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
            TextButton(
              style: linkStyle,
              onPressed: () => context.goNamed(AppRouteNames.pets),
              child: const Text('See all'),
            ),
            TextButton(
              style: linkStyle,
              onPressed: () => HomeScreen.addPet(context, vm),
              child: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s8),
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: pets.length,
            separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.s16),
            itemBuilder: (context, index) {
              final Pet pet = pets[index];
              void open() => context.goNamed(
                AppRouteNames.petDetails,
                pathParameters: {AppRouteParams.petId: pet.id},
              );
              final Widget avatar = PetAvatar(pet: pet, size: 56);
              return Semantics(
                button: true,
                label: petCardLabel(pet),
                onTap: open,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: open,
                  child: SizedBox(
                    width: 64,
                    child: Column(
                      children: [
                        // Memorial pets in grey, never with tasks (BR-10).
                        if (pet.passedAway)
                          ColorFiltered(colorFilter: greyscale, child: avatar)
                        else
                          avatar,
                        const SizedBox(height: 6),
                        Text(
                          pet.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.bodySmall.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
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
