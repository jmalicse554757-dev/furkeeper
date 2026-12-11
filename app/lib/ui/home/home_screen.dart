import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/buddy_tip.dart';
import 'package:furkeeper/ui/pets/widgets/pet_avatar.dart';
import 'package:furkeeper/ui/core/widgets/secondary_button.dart';
import 'package:furkeeper/ui/home/widgets/home_care_widgets.dart';
import 'package:furkeeper/ui/home/home_viewmodel.dart';
import 'package:furkeeper/ui/core/widgets/loading_skeleton_view.dart';
import 'package:furkeeper/ui/core/widgets/responsive_text.dart';
import 'package:furkeeper/ui/pets/my_pets_screen.dart';
import 'package:furkeeper/ui/pets/my_pets_viewmodel.dart';
import 'package:furkeeper/ui/pets/no_pets_view.dart';
import 'package:furkeeper/utils/pet_summary.dart';
import 'package:furkeeper/ui/home/widgets/home_header_buttons.dart';
import 'package:furkeeper/utils/buddy_help.dart';
import 'package:furkeeper/ui/core/widgets/buddy_help_button.dart';
import 'package:furkeeper/ui/buddy/buddy_help_sheet.dart';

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
        if (vm.takeReminderPrompt()) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) {
              context.pushNamed(AppRouteNames.allowNotifications);
            }
          });
        }
        // D8: today's birthday celebrations, one after another.
        final String? birthdayPet = vm.takeBirthday();
        if (birthdayPet != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (context.mounted) {
              await context.pushNamed(
                AppRouteNames.petBirthday,
                pathParameters: {AppRouteParams.petId: birthdayPet},
              );
            }
            vm.birthdayClosed();
          });
        }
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

/// Home with pets (page 6): Next up, Today (M4), My pets.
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
                _Header(
                  greeting: vm.greeting,
                  name: vm.firstName,
                  unreadCount: vm.unreadNotificationCount,
                ),
                const SizedBox(height: AppSpacing.s24),
                const BuddyTip(
                  screen: BuddyTips.home,
                  padding: EdgeInsets.only(bottom: AppSpacing.s16),
                ),
                NextUpCard(vm: vm),
                if (vm.todayItems.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.s32),
                  TodayList(vm: vm),
                ],
                const SizedBox(height: AppSpacing.s32),
                _MyPetsRow(vm: vm),
              ],
            ),
          ),
        ),
        // M8/P1a: the Buddy's state follows the app (BR-29); still with
        // reduce motion (BR-30); hidden when the user chose "None" (BR-27).
        // TalkBack: "<Name>, your Buddy".
        Positioned(
          right: AppSpacing.s16,
          bottom: AppSpacing.s8,
          // D6: tapping the Buddy opens its help sheet.
          child: Semantics(
            button: true,
            hint: 'Opens help',
            child: GestureDetector(
              onTap: () => showBuddyHelp(context, HelpScreen.home),
              child: BuddyImage(
                key: const Key('homeBuddy'),
                height: 96,
                state: vm.buddyState,
                animated: true,
                announce: true,
              ),
            ),
          ),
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
                          child: FittedTitle(
                            vm.firstName,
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
                  const BuddyHelpButton(screen: HelpScreen.home),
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
  const _Header({
    required this.greeting,
    required this.name,
    this.unreadCount = 0,
  });

  /// B8: the unread count badge on the bell.
  final int unreadCount;

  final String greeting;
  final String name;

  /// Above this text size the name gets its own line (D6: room for the
  /// help button at 200%).
  static const double stackAbove = 1.3;

  @override
  Widget build(BuildContext context) {
    final Widget title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Scale down to fit beside the buttons instead of breaking a word or
        // clipping the name to "J…" on a narrow screen (fix/small-screen-text).
        FittedTitle(
          greeting,
          style: AppTextStyles.bodySmall.copyWith(
            fontSize: 13,
            color: AppColors.gray,
          ),
        ),
        Semantics(
          header: true,
          child: FittedTitle(
            name,
            style: AppTextStyles.display.copyWith(fontSize: 28),
          ),
        ),
      ],
    );
    final List<Widget> buttons = [
      if (kDebugMode)
        IconButton(
          tooltip: 'Screen gallery',
          icon: const Icon(Icons.grid_view, size: 20),
          onPressed: () => context.pushNamed(AppRouteNames.gallery),
        ),
      const BuddyHelpButton(screen: HelpScreen.home),
      HeaderCircleButton(
        label: 'Pet care guide',
        icon: Icons.menu_book_outlined,
        background: AppColors.veryLightTeal,
        color: AppColors.teal,
        onTap: () => context.pushNamed(AppRouteNames.guide),
      ),
      HeaderCircleButton(
        label: 'Notifications',
        icon: Icons.notifications_none_rounded,
        background: AppColors.buttonGray,
        color: AppColors.ink,
        count: unreadCount,
        onTap: () => context.pushNamed(AppRouteNames.notifications),
      ),
      const SosPill(),
    ];
    if (MediaQuery.textScalerOf(context).scale(10) > 10 * stackAbove) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          const SizedBox(height: AppSpacing.s8),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: buttons,
          ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: title),
        for (int i = 0; i < buttons.length; i++) ...[
          // 4 px between the guide, bell and SOS (as before).
          if (i > 0 &&
              buttons[i - 1] is! BuddyHelpButton &&
              buttons[i - 1] is! IconButton)
            const SizedBox(width: 4),
          buttons[i],
        ],
      ],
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
