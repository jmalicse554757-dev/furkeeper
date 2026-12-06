import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/guide.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/guide/guide_viewmodel.dart';
import 'package:furkeeper/ui/guide/widgets/draft_banner.dart';
import 'package:furkeeper/utils/care_guide.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// Pet care guide (screen 31, prototype v2): pet chips, "This month for",
/// what to do at this age (Master Plan 8.1, bundled), and the published
/// articles (BR-41). Dogs and cats only (BR-44).
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  static const String title = 'Pet care guide';
  static const String subtitle = 'For first-time fur parents';
  static const String atThisAge = 'WHAT TO DO AT THIS AGE';
  static const String basics = 'LEARN THE BASICS';

  /// P1: names the user's Buddy; "None" → neutral words.
  static String reviewing(String? buddy) => BuddyChoice.words(
    buddy,
    (n) =>
        "$n's vet is still checking these articles. They'll show here once "
        'a licensed vet has reviewed them.',
    none:
        "Our vet is still checking these articles. They'll show here once "
        'a licensed vet has reviewed them.',
  );

  static IconData iconFor(String name) => switch (name) {
    'food' => Icons.rice_bowl_rounded,
    'vaccine' => Icons.vaccines_rounded,
    'deworming' => Icons.pest_control_rounded,
    _ => Icons.favorite_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final GuideViewModel vm = context.watch<GuideViewModel>();
    final Pet pet = vm.pet;
    return Scaffold(
      body: AppBackground(
        icons: false,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.gutter,
              AppSpacing.s24,
              AppSpacing.gutter,
              AppSpacing.s32,
            ),
            children: [
              _Header(onBack: () => context.pop()),
              const SizedBox(height: AppSpacing.s24),
              _PetChips(vm: vm),
              const SizedBox(height: AppSpacing.s24),
              if (!vm.covered)
                _Note(text: '${pet.name}: $guideComingSoon')
              else ...[
                _ThisMonth(
                  label: vm.hasPets
                      ? 'THIS MONTH FOR ${pet.name.toUpperCase()}'
                      : 'FOR A NEW ${CareGuide.young(pet.species).toUpperCase()}',
                  headline: vm.hasPets
                      ? vm.thisMonth.headline
                      : 'A ${CareGuide.young(pet.species)} about 10 weeks old',
                  text: vm.thisMonth.text,
                ),
                const SizedBox(height: AppSpacing.s32),
                const _SectionLabel(atThisAge),
                const SizedBox(height: 12),
                _Rows(rows: vm.rows),
                const SizedBox(height: AppSpacing.s32),
                const _SectionLabel(basics),
                const SizedBox(height: 12),
                _Articles(vm: vm, petId: vm.hasPets ? pet.id : null),
              ],
              const SizedBox(height: AppSpacing.s24),
              Text(
                guideFooter,
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RoundBackButton(onPressed: onBack),
        const SizedBox(width: AppSpacing.s16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  GuideScreen.title,
                  style: AppTextStyles.display.copyWith(fontSize: 28),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                GuideScreen.subtitle,
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One chip per living pet ("Mingming · kitten"); Dog / Cat without pets.
class _PetChips extends StatelessWidget {
  const _PetChips({required this.vm});

  final GuideViewModel vm;

  @override
  Widget build(BuildContext context) {
    final List<Widget> chips = vm.hasPets
        ? [
            for (final Pet p in vm.pets)
              _Chip(
                label: '${p.name} · ${vm.stageWord(p)}',
                icon: p.species == Species.cat
                    ? Icons.emoji_nature_rounded
                    : Icons.pets_rounded,
                selected: p.id == vm.pet.id,
                onTap: () => vm.selectPet(p.id),
              ),
          ]
        : [
            for (final Species s in [Species.dog, Species.cat])
              _Chip(
                label: s.label,
                icon: Icons.pets_rounded,
                selected: vm.noPetSpecies == s,
                onTap: () => vm.selectNoPetSpecies(s),
              ),
          ];
    return Wrap(spacing: 10, runSpacing: 10, children: chips);
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color fg = selected ? AppColors.white : AppColors.ink;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? AppColors.ink : AppColors.buttonGray,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ThisMonth extends StatelessWidget {
  const _ThisMonth({
    required this.label,
    required this.headline,
    required this.text,
  });

  final String label;
  final String headline;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s16),
      decoration: BoxDecoration(
        color: AppColors.veryLightTeal,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          const BuddyImage(height: 88),
          const SizedBox(width: AppSpacing.s16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.teal700,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(headline, style: AppTextStyles.title),
                const SizedBox(height: 4),
                Text(
                  text,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.gray,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text,
        style: AppTextStyles.caption.copyWith(
          color: AppColors.gray,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _Rows extends StatelessWidget {
  const _Rows({required this.rows});

  final List<GuideRow> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.divider),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.s16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    GuideScreen.iconFor(rows[i].icon),
                    color: AppColors.teal,
                    size: 26,
                  ),
                  const SizedBox(width: AppSpacing.s16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(rows[i].title, style: AppTextStyles.title),
                        const SizedBox(height: 4),
                        Text(
                          rows[i].text,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.gray,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Learn the basics": published articles, or a note while a vet reviews
/// them (BR-41).
class _Articles extends StatelessWidget {
  const _Articles({required this.vm, required this.petId});

  final GuideViewModel vm;
  final String? petId;

  @override
  Widget build(BuildContext context) {
    if (vm.articlesLoading) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.s16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (vm.articlesError) {
      return _Note(
        text: "Couldn't load the articles.",
        action: TextButton(onPressed: vm.retry, child: const Text('Try again')),
      );
    }
    final List<Guide> articles = vm.articles;
    if (articles.isEmpty) {
      return _Note(text: GuideScreen.reviewing(BuddyScope.of(context)));
    }
    return Column(
      children: [
        for (final Guide g in articles)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Material(
              color: AppColors.veryLightTeal,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => context.pushNamed(
                  AppRouteNames.guideArticle,
                  pathParameters: {AppRouteParams.articleId: g.id},
                  queryParameters: {AppRouteParams.petQuery: ?petId},
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.s16),
                  child: Row(
                    children: [
                      Icon(
                        GuideScreen.iconFor(switch (g.topic) {
                          'vaccines' => 'vaccine',
                          'deworming' => 'deworming',
                          'never-feed' || 'food' => 'food',
                          _ => 'care',
                        }),
                        color: AppColors.teal,
                        size: 28,
                      ),
                      const SizedBox(width: AppSpacing.s16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Plan B: debug dev builds only.
                            if (kDebugMode && g.draft) ...[
                              const DraftBanner(),
                              const SizedBox(height: 6),
                            ],
                            Text(g.title, style: AppTextStyles.title),
                            const SizedBox(height: 2),
                            Text(
                              '${g.minutesToRead} min read',
                              style: AppTextStyles.bodySmall.copyWith(
                                color: AppColors.gray,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.gray,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s16),
      decoration: BoxDecoration(
        color: AppColors.cardGray,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: AppTextStyles.body),
          ?action,
        ],
      ),
    );
  }
}
