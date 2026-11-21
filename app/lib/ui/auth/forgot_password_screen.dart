import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/auth/forgot_password_viewmodel.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/form_bits.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';

/// Route `extra` for Forgot password: the email typed on Log in (trimmed).
/// In `extra`, not the URL, so the email never shows in the route log.
class ForgotPasswordPrefill {
  const ForgotPasswordPrefill(this.email);

  final String email;
}

/// Screen 14. Ask for the email, then the same Sent state for everyone.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  /// Starting text only; the field stays editable and nothing is sent
  /// until "Send reset link".
  final String initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final ForgotPasswordViewModel _viewModel = context
      .read<ForgotPasswordViewModel>();
  late final TextEditingController _email = TextEditingController(
    text: widget.initialEmail,
  );

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _backToLogIn() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRouteNames.logIn);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _viewModel,
        _viewModel.send,
        _viewModel.resend,
      ]),
      builder: (context, _) => AuthScaffold(
        onBack: _backToLogIn,
        backLabel: 'Back to log in',
        children: _viewModel.isSent ? _sent() : _ask(),
      ),
    );
  }

  List<Widget> _ask() {
    final String? error = _viewModel.error;
    return [
      const AuthHeader(
        title: 'Forgot password?',
        subtitle:
            "Enter your email and we'll send you a link to set a new one.",
      ),
      const SizedBox(height: AppSpacing.s32),
      AppTextField(
        label: 'Email',
        controller: _email,
        hint: 'you@example.com',
        errorText: _viewModel.emailError,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.email],
        onSubmitted: (value) => _viewModel.send.execute(value),
      ),
      const SizedBox(height: AppSpacing.s24),
      if (error != null) ...[
        InlineError(error),
        const SizedBox(height: AppSpacing.s16),
      ],
      PrimaryButton(
        label: 'Send reset link',
        busy: _viewModel.send.running,
        onPressed: () => _viewModel.send.execute(_email.text),
      ),
    ];
  }

  List<Widget> _sent() {
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    final String? error = _viewModel.error;
    final int seconds = _viewModel.secondsLeft;
    final String status = _viewModel.resendStatus;

    return [
      const SizedBox(height: AppSpacing.s24),
      Center(
        // A small fly-in; BR-30: none with reduce motion.
        child: TweenAnimationBuilder<double>(
          key: const ValueKey('sentIcon'),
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
      const SizedBox(height: AppSpacing.s32),
      const AuthHeader(title: 'Check your email'),
      const SizedBox(height: AppSpacing.s8),
      Text(
        'If an account exists for ${_viewModel.sentTo}, we sent a link to '
        'set a new password.',
        style: AppTextStyles.body.copyWith(color: AppColors.gray),
      ),
      const SizedBox(height: AppSpacing.s32),
      if (error != null) ...[
        InlineError(error),
        const SizedBox(height: AppSpacing.s16),
      ],
      PrimaryButton(label: 'Back to log in', onPressed: _backToLogIn),
      const SizedBox(height: AppSpacing.s16),
      PromptLink(
        prompt: "Didn't get it?",
        link: 'Resend',
        onPressed: seconds > 0 || _viewModel.resend.running
            ? null
            : _viewModel.resend.execute,
      ),
      if (status.isNotEmpty)
        Semantics(
          liveRegion: true,
          child: Text(
            status,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
          ),
        ),
    ];
  }
}
