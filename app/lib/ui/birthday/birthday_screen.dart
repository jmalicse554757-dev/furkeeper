import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/ui/birthday/birthday_viewmodel.dart';
import 'package:furkeeper/ui/birthday/widgets/confetti.dart';
import 'package:furkeeper/ui/core/widgets/loading_skeleton_view.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/core/widgets/secondary_button.dart';
import 'package:furkeeper/ui/pets/widgets/pet_avatar.dart';
import 'package:furkeeper/utils/birthday.dart';

/// D8: the birthday (or monthly, months 1-11) celebration card, with a short
/// confetti fall on top.
class BirthdayScreen extends StatefulWidget {
  const BirthdayScreen({super.key});

  static const String closeLabel = 'Close';
  static const String noVaccineDue = 'No vaccine due yet';

  static String titleFor(Pet pet, int age) => '${pet.name} turns $age today 🎉';

  /// "🎉 Mochi is 1 month old today!" / "… is 5 months old today!"
  static String monthTitleFor(Pet pet, int months) =>
      '🎉 ${pet.name} is $months ${months == 1 ? 'month' : 'months'} '
      'old today!';

  static String title(Pet pet, Milestone m) =>
      m.monthly ? monthTitleFor(pet, m.count) : titleFor(pet, m.count);
  static String viewLabel(Pet pet) => 'View ${pet.name}';

  @override
  State<BirthdayScreen> createState() => _BirthdayScreenState();
}

class _BirthdayScreenState extends State<BirthdayScreen> {
  bool _left = false;

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRouteNames.home);
    }
  }

  /// Pops first, so whoever opened this page hears it closed (Home then
  /// opens the next birthday), then goes to Pet details.
  void _openPet(String petId) {
    final GoRouter router = GoRouter.of(context);
    if (router.canPop()) router.pop();
    router.goNamed(
      AppRouteNames.petDetails,
      pathParameters: {AppRouteParams.petId: petId},
    );
  }

  @override
  Widget build(BuildContext context) {
    final BirthdayViewModel vm = context.watch<BirthdayViewModel>();
    final Pet? pet = vm.pet;
    if (!vm.loaded) return const LoadingSkeletonView();
    if (pet == null || !vm.celebrate) {
      // Not today (an old reminder) or gone: Pet details, or back.
      if (!_left) {
        _left = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          pet == null ? _close() : _openPet(pet.id);
        });
      }
      return const Scaffold(backgroundColor: AppColors.veryLightTeal);
    }
    return Scaffold(
      backgroundColor: AppColors.veryLightTeal,
      body: Stack(
        children: [
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.gutter),
                child: BirthdayCard(
                  pet: pet,
                  milestone: vm.milestone!,
                  stats: vm.stats,
                  onClose: _close,
                  onView: () => _openPet(pet.id),
                ),
              ),
            ),
          ),
          const Positioned.fill(child: Confetti()),
        ],
      ),
    );
  }
}

/// The card: photo, "`Name` turns `N` today 🎉" (or "🎉 `Name` is `N` months
/// old today!"), 3 rows and 2 buttons.
class BirthdayCard extends StatelessWidget {
  const BirthdayCard({
    super.key,
    required this.pet,
    required this.milestone,
    required this.stats,
    required this.onClose,
    required this.onView,
  });

  final Pet pet;
  final Milestone milestone;

  /// Null while the records load (rows hidden).
  final BirthdayStats? stats;
  final VoidCallback onClose;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    final BirthdayStats? s = stats;
    final String? weight = s?.weightText;
    return Container(
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.all(AppSpacing.s24),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: PetAvatar(pet: pet, size: 96, ring: true)),
          const SizedBox(height: AppSpacing.s16),
          Semantics(
            header: true,
            child: Text(
              BirthdayScreen.title(pet, milestone),
              textAlign: TextAlign.center,
              style: AppTextStyles.headline,
            ),
          ),
          if (s != null) ...[
            const SizedBox(height: AppSpacing.s16),
            _Row(
              icon: Icons.vaccines_outlined,
              text: 'Vaccines so far: ${s.vaccines}',
            ),
            if (weight != null)
              _Row(
                icon: Icons.monitor_weight_outlined,
                text: milestone.monthly
                    ? 'Since last month: $weight'
                    : 'Since last birthday: $weight',
              ),
            _Row(
              icon: Icons.event_outlined,
              text: switch (s.nextVaccineText) {
                final String next => 'Next vaccine due: $next',
                null => BirthdayScreen.noVaccineDue,
              },
            ),
          ],
          const SizedBox(height: AppSpacing.s24),
          PrimaryButton(
            label: BirthdayScreen.viewLabel(pet),
            onPressed: onView,
          ),
          const SizedBox(height: 12),
          SecondaryButton(label: BirthdayScreen.closeLabel, onPressed: onClose),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(icon, color: AppColors.teal, size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: AppTextStyles.body)),
        ],
      ),
    );
  }
}
