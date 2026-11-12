import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/app_assets.dart';
import 'package:furkeeper/ui/core/buddy_image.dart';
import 'package:furkeeper/ui/onboarding/splash_viewmodel.dart';

/// Screen 1. Logo and Mochi, then on to Welcome or Home. No buttons.
/// The Buddy parade comes in Week 7.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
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
    _start();
  }

  Future<void> _start() async {
    final SplashViewModel viewModel = context.read<SplashViewModel>();
    await viewModel.start.execute();

    // The screen can close while the flag is read (back button, gallery).
    if (!mounted) return;

    switch (viewModel.destination) {
      case SplashDestination.home:
        context.goNamed(AppRouteNames.home);
      case SplashDestination.welcome:
        context.goNamed(AppRouteNames.welcome);
    }
  }

  @override
  Widget build(BuildContext context) {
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
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Column(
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
                      const Text.rich(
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
                  ),
                ),
              ),
              const BuddyImage(height: 72),
              const SizedBox(height: AppSpacing.s16),
              Text(
                'Mochi is ready to help.',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
