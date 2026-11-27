import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/auth/forgot_password_screen.dart';
import 'package:furkeeper/ui/auth/log_in_viewmodel.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/form_bits.dart';
import 'package:furkeeper/ui/core/widgets/google_button.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';

/// Screen 13. The guards take a ready user to Home.
class LogInScreen extends StatefulWidget {
  const LogInScreen({super.key});

  @override
  State<LogInScreen> createState() => _LogInScreenState();
}

class _LogInScreenState extends State<LogInScreen> {
  late final LogInViewModel _viewModel = context.read<LogInViewModel>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRouteNames.welcome);
    }
  }

  void _logIn() {
    _viewModel.logIn.execute((email: _email.text, password: _password.text));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _viewModel,
        _viewModel.logIn,
        _viewModel.google,
      ]),
      builder: (context, _) {
        final bool busy = _viewModel.busy;
        final String? error = _viewModel.error;
        return AuthScaffold(
          onBack: _back,
          children: [
            Row(
              children: [
                const BuddyImage(height: 66, brand: true),
                const SizedBox(width: AppSpacing.s16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Welcome back',
                          style: AppTextStyles.display.copyWith(
                            letterSpacing: -0.64,
                          ),
                        ),
                      ),
                      Text(
                        'Mochi missed you.',
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.gray,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s32),
            AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    label: 'Email',
                    controller: _email,
                    hint: 'you@example.com',
                    errorText: _viewModel.emailError,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                  ),
                  const SizedBox(height: AppSpacing.s16),
                  AppTextField(
                    label: 'Password',
                    controller: _password,
                    obscure: true,
                    errorText: _viewModel.passwordError,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => _logIn(),
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextLink(
                label: 'Forgot password?',
                onPressed: busy
                    ? null
                    : () => context.pushNamed(
                        AppRouteNames.forgotPassword,
                        extra: ForgotPasswordPrefill(_email.text.trim()),
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            if (error != null) ...[
              InlineError(error),
              const SizedBox(height: AppSpacing.s16),
            ],
            PrimaryButton(
              label: 'Log in',
              busy: _viewModel.logIn.running,
              onPressed: busy ? null : _logIn,
            ),
            const SizedBox(height: AppSpacing.s24),
            const OrDivider(),
            const SizedBox(height: AppSpacing.s24),
            GoogleButton(
              onPressed: busy ? null : _viewModel.google.execute,
              busy: _viewModel.google.running,
            ),
            const SizedBox(height: AppSpacing.s16),
            PromptLink(
              prompt: 'New to FurKeeper?',
              link: 'Create account',
              onPressed: busy
                  ? null
                  : () => context.pushNamed(AppRouteNames.signUp),
            ),
          ],
        );
      },
    );
  }
}
