import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/app_background.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/reminders/allow_notifications_viewmodel.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// Allow notifications (screen 15, prototype v2 page 17): shown once after
/// the first pet is saved, before the Android 13+ system dialog.
class AllowNotificationsScreen extends StatelessWidget {
  const AllowNotificationsScreen({super.key});

  /// P1: names the user's Buddy; "None" → neutral words.
  static String title(String? buddy) => BuddyChoice.words(
    buddy,
    (n) => 'Let $n remind you',
    none: 'Get care reminders',
  );
  static const String body =
      "Only for your pets' due dates: 3 days before, 1 day before, and on "
      'the day. No ads, no spam.';
  static const String turnOnLabel = 'Turn on reminders';
  static const String laterLabel = 'Maybe later';

  Future<void> _turnOn(
    BuildContext context,
    AllowNotificationsViewModel vm,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await vm.turnOn.execute();
    if (!context.mounted) return;
    if (vm.turnOn.result case Ok(value: false)) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(AllowNotificationsViewModel.deniedMessage),
        ),
      );
    }
    context.goNamed(AppRouteNames.home);
  }

  Future<void> _later(
    BuildContext context,
    AllowNotificationsViewModel vm,
  ) async {
    await vm.later.execute();
    if (context.mounted) context.goNamed(AppRouteNames.home);
  }

  @override
  Widget build(BuildContext context) {
    final AllowNotificationsViewModel vm = context
        .read<AllowNotificationsViewModel>();
    return Scaffold(
      body: AppBackground(
        icons: false,
        child: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge([vm.turnOn, vm.later]),
            builder: (context, _) {
              final bool busy = vm.turnOn.running || vm.later.running;
              return Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter,
                  AppSpacing.s32,
                  AppSpacing.gutter,
                  AppSpacing.s16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const _Preview(),
                            const SizedBox(height: AppSpacing.s32),
                            Semantics(
                              header: true,
                              child: Text(
                                title(BuddyScope.of(context)),
                                style: AppTextStyles.display.copyWith(
                                  fontSize: 30,
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.s16),
                            Text(
                              body,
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
                    const SizedBox(height: AppSpacing.s16),
                    SizedBox(
                      height: 56,
                      child: PrimaryButton(
                        label: turnOnLabel,
                        busy: vm.turnOn.running,
                        onPressed: busy ? null : () => _turnOn(context, vm),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.s8),
                    TextButton(
                      onPressed: busy ? null : () => _later(context, vm),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.gray,
                        minimumSize: const Size.fromHeight(
                          AppSpacing.buttonHeight,
                        ),
                        textStyle: AppTextStyles.body.copyWith(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: const Text(laterLabel),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The gray card with the bell and two sample reminders (decoration).
class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
        decoration: BoxDecoration(
          color: AppColors.buttonGray,
          borderRadius: BorderRadius.circular(28),
        ),
        child: const Column(
          children: [
            Icon(
              Icons.notifications_none_rounded,
              size: 64,
              color: AppColors.teal,
            ),
            SizedBox(height: AppSpacing.s16),
            _SampleNotice(
              head: 'FurKeeper · in 3 days',
              text: "Bantay's deworming is due Friday.",
            ),
            SizedBox(height: 12),
            _SampleNotice(
              head: 'FurKeeper · today',
              text: 'Deworming day! Tap to mark it done.',
            ),
          ],
        ),
      ),
    );
  }
}

class _SampleNotice extends StatelessWidget {
  const _SampleNotice({required this.head, required this.text});

  final String head;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F111827),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFFFF4E8),
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: const BuddyImage(height: 34),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  head,
                  style: AppTextStyles.bodySmall.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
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
