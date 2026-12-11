import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/core/widgets/responsive_text.dart';
import 'package:furkeeper/ui/onboarding/welcome_viewmodel.dart';

class _Slide {
  const _Slide({
    required this.eyebrow,
    required this.title,
    required this.body,
    required this.circleColor,
    required this.art,
  });

  final String eyebrow;
  final String title;
  final String body;
  final Color circleColor;
  final Widget art;
}

// Text from prototype screen 2. Slide 3 says "a 24/7 filter" because
// Verified is a badge, not a filter (Decisions Log 2026-11-04).
const List<_Slide> _slides = [
  _Slide(
    eyebrow: "Hi, I'm Mochi",
    title: "Your pet's vet booklet, now in your pocket",
    body:
        'Vaccines, deworming and visits for all your pets, in one place. '
        'Never lost again.',
    circleColor: AppColors.veryLightTeal,
    art: BuddyImage(height: 140, brand: true),
  ),
  _Slide(
    eyebrow: 'Gentle reminders',
    title: "We'll nudge you before every due date",
    body:
        '3 days before, 1 day before, and on the day. '
        'Tap once to mark it done.',
    circleColor: AppColors.lightCoral,
    art: Icon(
      Icons.notifications_none_rounded,
      size: 96,
      color: AppColors.coral,
    ),
  ),
  _Slide(
    eyebrow: 'Help when it matters',
    title: 'Find a vet fast, even at 2 AM',
    body: 'Vet clinics and pet shops near you, with a 24/7 filter.',
    circleColor: AppColors.veryLightTeal,
    art: Icon(Icons.location_on_outlined, size: 96, color: AppColors.teal),
  ),
];

/// Screen 2. Three onboarding slides, then Sign up or Log in.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  static const Duration _slideDuration = Duration(milliseconds: 300);

  final PageController _pageController = PageController();

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goTo(int target) {
    if (target < 0 || target >= WelcomeViewModel.slideCount) return;
    // BR-30: no slide animation when the phone asks for less motion.
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(target);
    } else {
      _pageController.animateToPage(
        target,
        duration: _slideDuration,
        curve: Curves.easeOut,
      );
    }
  }

  /// Saves "slides seen", then opens [routeName] on top, so Back returns here.
  Future<void> _finishThen(String routeName) async {
    final WelcomeViewModel viewModel = context.read<WelcomeViewModel>();
    if (viewModel.finish.running) return;

    await viewModel.finish.execute();
    if (!mounted) return;

    context.pushNamed(routeName);
  }

  @override
  Widget build(BuildContext context) {
    final WelcomeViewModel viewModel = context.watch<WelcomeViewModel>();
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Scaffold(
      backgroundColor: AppColors.white,
      // The PageView runs edge to edge so slides don't clip mid-swipe;
      // everything else keeps the 24 px gutter.
      body: SafeArea(
        child: Padding(
          // Skip sat flush against the top edge and looked clipped on a short
          // screen; give it clearance (fix/small-screen-text).
          padding: const EdgeInsets.only(
            top: AppSpacing.s16,
            bottom: AppSpacing.s24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.gutter,
                ),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _finishThen(AppRouteNames.signUp),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.gray,
                      minimumSize: const Size(
                        AppSpacing.minTouchTarget,
                        AppSpacing.minTouchTarget,
                      ),
                      textStyle: AppTextStyles.body.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('Skip'),
                  ),
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  onPageChanged: viewModel.onSlideChanged,
                  children: [
                    for (final _Slide slide in _slides) _SlideView(slide),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.s24),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.gutter,
                ),
                child: _bottom(viewModel, reduceMotion),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottom(WelcomeViewModel viewModel, bool reduceMotion) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SlideDots(
          controller: _pageController,
          slide: viewModel.slide,
          count: WelcomeViewModel.slideCount,
          reduceMotion: reduceMotion,
          onNext: viewModel.isLastSlide
              ? null
              : () => _goTo(viewModel.slide + 1),
          onPrevious: viewModel.slide == 0
              ? null
              : () => _goTo(viewModel.slide - 1),
        ),
        const SizedBox(height: AppSpacing.s24),
        if (viewModel.isLastSlide)
          PrimaryButton(
            label: 'Create my account',
            onPressed: () => _finishThen(AppRouteNames.signUp),
          )
        else
          PrimaryButton(
            label: 'Next',
            onPressed: () => _goTo(viewModel.slide + 1),
          ),
        const SizedBox(height: AppSpacing.s16),
        // Wraps "Log in" to its own line on narrow phones or big text
        // (AUDIT H2).
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Have an account?',
              textAlign: TextAlign.center,
              style: AppTextStyles.body.copyWith(color: AppColors.gray),
            ),
            TextButton(
              onPressed: () => _finishThen(AppRouteNames.logIn),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.teal700,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s8),
                minimumSize: const Size(
                  AppSpacing.minTouchTarget,
                  AppSpacing.minTouchTarget,
                ),
                textStyle: AppTextStyles.body.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Log in'),
            ),
          ],
        ),
      ],
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView(this.slide);

  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    // Scrolls only when the text is very large or the screen very small.
    // The gutter is inside the slide, so the slide itself is full width.
    final double scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return LayoutBuilder(
      builder: (context, constraints) {
        // The headline and body come first. The illustration takes the room
        // left over: on a short slide (large text or a small screen) it
        // shrinks, then drops out, so the whole headline stays in the visible
        // slide instead of being pushed below the fold (fix/small-screen-text).
        final double avail = constraints.maxHeight;
        double art = 220;
        if (scale > 1.3 || avail < 480) {
          art = (avail * 0.30).clamp(0, 180);
          if (art < 90) art = 0;
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.gutter),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: avail),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (art > 0) ...[
                  Center(
                    child: Container(
                      width: art,
                      height: art,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: slide.circleColor,
                        shape: BoxShape.circle,
                      ),
                      child: FittedBox(fit: BoxFit.scaleDown, child: slide.art),
                    ),
                  ),
                  SizedBox(height: art < 220 ? AppSpacing.s24 : AppSpacing.s40),
                ],
                // Teal 700, not Teal: 14 px text needs 4.5:1 contrast.
                Text(
                  slide.eyebrow,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.teal700,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.s8),
                Semantics(
                  header: true,
                  child: MaxTextScale(
                    child: Text(
                      slide.title,
                      style: AppTextStyles.display.copyWith(
                        letterSpacing: -0.64,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.s8),
                Text(
                  slide.body,
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.gray,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Page dots: an indicator only, not tappable.
///
/// The teal dot follows the swipe live and stays a circle. Screen readers
/// get one "Slide N of 3" node; swipe up or down on it to change slides.
class _SlideDots extends StatelessWidget {
  const _SlideDots({
    required this.controller,
    required this.slide,
    required this.count,
    required this.reduceMotion,
    required this.onNext,
    required this.onPrevious,
  });

  static const double _size = 8;
  static const double _pitch = _size + 8;

  final PageController controller;

  /// Used until the PageView is laid out.
  final int slide;
  final int count;
  final bool reduceMotion;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;

  /// Where the teal dot sits, in slides (0.0 to count - 1).
  double _position() {
    double page = slide.toDouble();
    if (controller.hasClients && controller.position.hasContentDimensions) {
      page = controller.page ?? page;
    }
    // BR-30: with reduce motion, the dot jumps instead of sliding.
    if (reduceMotion) page = page.roundToDouble();
    return page.clamp(0, count - 1).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Slide ${slide + 1} of $count',
      onIncrease: onNext,
      onDecrease: onPrevious,
      child: ExcludeSemantics(
        child: SizedBox(
          width: _size + _pitch * (count - 1),
          height: _size,
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) => Stack(
              children: [
                for (int i = 0; i < count; i++)
                  Positioned(
                    key: ValueKey('welcomeDot$i'),
                    left: i * _pitch,
                    child: const _Dot(color: AppColors.dotGray),
                  ),
                Positioned(
                  key: const ValueKey('welcomeActiveDot'),
                  left: _position() * _pitch,
                  child: const _Dot(color: AppColors.teal),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: _SlideDots._size,
      child: DecoratedBox(
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
