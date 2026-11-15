import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_radius.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/ui/auth/verify_email_viewmodel.dart';
import 'package:furkeeper/ui/core/auth_scaffold.dart';
import 'package:furkeeper/ui/core/form_bits.dart';
import 'package:furkeeper/ui/core/primary_button.dart';

/// Route `extra` for Add pet: open the "Verify your email" sheet once.
/// Only Consent's email sign-up sends it (not Google, not Consent b).
class VerifyEmailPrompt {
  const VerifyEmailPrompt();
}

/// Opens the "Verify your email" sheet. OK, drag-down and Back close it.
Future<void> showVerifyEmailSheet(BuildContext context, {Duration? cooldown}) {
  final AuthRepository auth = context.read<AuthRepository>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.cardLarge),
      ),
    ),
    builder: (_) => ChangeNotifierProvider(
      create: (_) => cooldown == null
          ? VerifyEmailViewModel(authRepository: auth)
          : VerifyEmailViewModel(authRepository: auth, cooldown: cooldown),
      child: const VerifyEmailSheet(),
    ),
  );
}

/// Sheet content: looks like Forgot password's Sent state (prototype 14).
class VerifyEmailSheet extends StatelessWidget {
  const VerifyEmailSheet({super.key});

  static const String title = 'Verify your email';
  static const String note =
      "You can keep using FurKeeper. You'll need a verified email before "
      'sharing records with your vet.';
  static const String spamTip = 'Check your Spam or Promotions folder.';
  static const String delayTip = 'It can take a few minutes to arrive.';
  static const String resendLabel = 'Resend email';
  static const String okLabel = 'OK, got it';

  @override
  Widget build(BuildContext context) {
    final VerifyEmailViewModel viewModel = context
        .watch<VerifyEmailViewModel>();
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    final String? email = viewModel.email;
    final String? error = viewModel.error;
    final String status = viewModel.status;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter,
          0,
          AppSpacing.gutter,
          AppSpacing.s24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              // BR-30: no fade/scale with reduce motion.
              child: TweenAnimationBuilder<double>(
                key: const ValueKey('verifyIcon'),
                tween: Tween<double>(begin: reduceMotion ? 1 : 0, end: 1),
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 300),
                curve: Curves.easeOutBack,
                builder: (context, t, child) => Opacity(
                  opacity: t.clamp(0, 1).toDouble(),
                  child: Transform.scale(scale: 0.8 + 0.2 * t, child: child),
                ),
                child: Container(
                  width: 112,
                  height: 112,
                  decoration: const BoxDecoration(
                    color: AppColors.veryLightTeal,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.mail_outline,
                    size: 48,
                    color: AppColors.teal,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s24),
            Semantics(
              header: true,
              child: Text(title, style: AppTextStyles.headline),
            ),
            const SizedBox(height: AppSpacing.s8),
            // Long emails wrap (Text breaks inside a long word if needed).
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'We sent a link to '),
                  TextSpan(
                    text: email ?? 'your email',
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const TextSpan(text: '. Tap it to verify your account.'),
                ],
              ),
              style: AppTextStyles.body.copyWith(color: AppColors.gray),
            ),
            const SizedBox(height: AppSpacing.s16),
            Text(
              note,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
            ),
            const SizedBox(height: AppSpacing.s24),
            Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.s16,
                AppSpacing.s16,
                AppSpacing.s16,
                AppSpacing.s8,
              ),
              decoration: BoxDecoration(
                color: AppColors.cardGray,
                borderRadius: BorderRadius.circular(AppRadius.cardSmall),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Didn't get it?",
                    style: AppTextStyles.body.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  Text(
                    spamTip,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.gray,
                    ),
                  ),
                  Text(
                    delayTip,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.gray,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  Transform.translate(
                    // Line the link text up with the tips above.
                    offset: const Offset(-AppSpacing.s8, 0),
                    child: TextLink(
                      label: resendLabel,
                      onPressed: viewModel.canResend
                          ? viewModel.resend.execute
                          : null,
                    ),
                  ),
                  if (status.isNotEmpty)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        status,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.gray,
                        ),
                      ),
                    ),
                  if (error != null) ...[
                    const SizedBox(height: AppSpacing.s8),
                    InlineError(error),
                  ],
                  const SizedBox(height: AppSpacing.s8),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s24),
            PrimaryButton(
              label: okLabel,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
