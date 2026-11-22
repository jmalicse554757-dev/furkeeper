import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/clinics/allow_location_viewmodel.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';

/// Allow location (screen 16, prototype v2 page 18): shown once before the
/// system dialog. Either button counts; "Not now" → the place list (BR-23).
class AllowLocationScreen extends StatelessWidget {
  const AllowLocationScreen({super.key});

  static const String title = 'Find the closest vet, fast';
  static const String body =
      "We use your location only while you're on the map, to sort clinics by "
      'distance. It never leaves your phone.';
  static const String useLabel = 'Use my location';
  static const String laterLabel = 'Not now';

  void _close(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRouteNames.vets);
    }
  }

  Future<void> _use(BuildContext context, AllowLocationViewModel vm) async {
    await vm.useMyLocation();
    if (context.mounted) _close(context);
  }

  Future<void> _later(BuildContext context, AllowLocationViewModel vm) async {
    await vm.notNow();
    if (context.mounted) _close(context);
  }

  @override
  Widget build(BuildContext context) {
    final AllowLocationViewModel vm = context.watch<AllowLocationViewModel>();
    final bool busy = vm.busy;
    return Scaffold(
      body: AppBackground(
        icons: false,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.gutter,
              AppSpacing.s24,
              AppSpacing.gutter,
              AppSpacing.s16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: RoundBackButton(onPressed: () => _later(context, vm)),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: AppSpacing.s32),
                        const _Pin(),
                        const SizedBox(height: AppSpacing.s32),
                        Semantics(
                          header: true,
                          child: Text(
                            AllowLocationScreen.title,
                            style: AppTextStyles.display.copyWith(fontSize: 30),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.s16),
                        Text(
                          AllowLocationScreen.body,
                          style: AppTextStyles.body.copyWith(
                            fontSize: 17,
                            color: AppColors.gray,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  height: 56,
                  child: PrimaryButton(
                    label: AllowLocationScreen.useLabel,
                    busy: busy,
                    onPressed: busy ? null : () => _use(context, vm),
                  ),
                ),
                const SizedBox(height: AppSpacing.s8),
                TextButton(
                  onPressed: busy ? null : () => _later(context, vm),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.gray,
                    minimumSize: const Size.fromHeight(48),
                    textStyle: AppTextStyles.body.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text(AllowLocationScreen.laterLabel),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Pin extends StatelessWidget {
  const _Pin();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Center(
        child: Container(
          width: 220,
          height: 220,
          decoration: const BoxDecoration(
            color: Color(0xFFECFDF8),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Container(
            width: 150,
            height: 150,
            decoration: const BoxDecoration(
              color: AppColors.veryLightTeal,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.location_on_rounded,
              size: 80,
              color: AppColors.teal,
            ),
          ),
        ),
      ),
    );
  }
}
