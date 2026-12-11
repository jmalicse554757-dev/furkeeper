import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/app_assets.dart';
import 'package:furkeeper/ui/core/widgets/responsive_text.dart';
import 'package:furkeeper/ui/offline/no_internet_view.dart';
import 'package:furkeeper/ui/onboarding/splash_viewmodel.dart';
import 'package:furkeeper/ui/onboarding/widgets/buddy_parade.dart';

/// Screen 1. Logo and the Buddy parade (P1b), then on to Welcome or Home.
/// No buttons. The parade only draws: the 2 s minimum is unchanged.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  static const Duration _fadeDuration = Duration(milliseconds: 400);

  static const TextStyle _wordmarkStyle = TextStyle(
    fontFamily: AppTextStyles.fontFamily,
    fontSize: 40,
    height: 1.2,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
  );

  @override
  void initState() {
    super.initState();
    // Count the 2 s from the first frame on screen, not from initState:
    // a cold start can take a while to draw that frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  Future<void> _start() async {
    final SplashViewModel viewModel = context.read<SplashViewModel>();
    await viewModel.start.execute();

    // The screen can close while the flag is read (back button, gallery).
    if (!mounted) return;

    context.goNamed(switch (viewModel.destination) {
      SplashDestination.home => AppRouteNames.home,
      SplashDestination.consent => AppRouteNames.consent,
      SplashDestination.logIn => AppRouteNames.logIn,
      SplashDestination.welcome => AppRouteNames.welcome,
    });
  }

  @override
  Widget build(BuildContext context) {
    // M11: first launch offline (no cache) → No internet (29), Try again.
    final SplashViewModel vm = context.watch<SplashViewModel>();
    if (vm.showOffline) {
      return Scaffold(
        backgroundColor: AppColors.white,
        body: SafeArea(child: NoInternetView(onTryAgain: vm.retry)),
      );
    }
    // BR-30: with reduce motion on, everything is shown at once.
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter,
            0,
            AppSpacing.gutter,
            AppSpacing.s48,
          ),
          child: TweenAnimationBuilder<double>(
            key: const ValueKey('splashFade'),
            tween: Tween<double>(begin: reduceMotion ? 1 : 0, end: 1),
            duration: reduceMotion ? Duration.zero : _fadeDuration,
            // Screen readers get the content from the first frame.
            builder: (context, opacity, child) => Opacity(
              opacity: opacity,
              alwaysIncludeSemantics: true,
              child: child,
            ),
            child: _content(),
          ),
        ),
      ),
    );
  }

  Widget _content() {
    return Column(
      children: [
        // Centred; scrolls only with very big text (AUDIT M3).
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(child: _brand()),
              ),
            ),
          ),
        ),
        const BuddyParade(),
        const SizedBox(height: AppSpacing.s16),
        Text(
          BuddyParade.caption,
          textAlign: TextAlign.center,
          style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
        ),
      ],
    );
  }

  Widget _brand() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          image: true,
          label: 'FurKeeper logo',
          child: SvgPicture.asset(
            AppAssets.logo,
            width: 128,
            height: 128,
            excludeFromSemantics: true,
          ),
        ),
        const SizedBox(height: AppSpacing.s24),
        // "FurKeeper" is one word with no break point; cap the scale so big
        // text can't run it off the screen (fix/small-screen-text).
        const MaxTextScale(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Fur',
                  style: TextStyle(color: AppColors.teal),
                ),
                TextSpan(
                  text: 'Keeper',
                  style: TextStyle(color: AppColors.teal900),
                ),
              ],
            ),
            style: _wordmarkStyle,
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        Text(
          "Your pet's health, always on time.",
          textAlign: TextAlign.center,
          style: AppTextStyles.body.copyWith(
            color: AppColors.gray,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
