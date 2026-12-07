import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/ui/auth/sign_up_viewmodel.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/form_bits.dart';
import 'package:furkeeper/ui/core/widgets/google_button.dart';
import 'package:furkeeper/ui/core/widgets/password_checklist.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/utils/validators.dart';

/// Screen 3. Step 1 of 2: no account is made here (BR-02).
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  late final SignUpViewModel _viewModel = context.read<SignUpViewModel>();
  late final TextEditingController _name = TextEditingController(
    text: _viewModel.initialName,
  );
  late final TextEditingController _email = TextEditingController(
    text: _viewModel.initialEmail,
  );
  late final TextEditingController _password = TextEditingController(
    text: _viewModel.initialPassword,
  );

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _back() {
    _viewModel.leave();
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRouteNames.welcome);
    }
  }

  void _continue() {
    final bool ok = _viewModel.submit(
      name: _name.text,
      email: _email.text,
      password: _password.text,
    );
    if (ok) context.pushNamed(AppRouteNames.consent);
  }

  void _logIn() {
    _viewModel.leave();
    context.pushReplacementNamed(AppRouteNames.logIn);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_viewModel, _viewModel.google]),
      builder: (context, _) {
        final bool busy = _viewModel.google.running;
        final String? googleError = _viewModel.googleError;
        return AuthScaffold(
          onBack: _back,
          children: [
            const AuthHeader(
              title: 'Create your account',
              subtitle: 'Step 1 of 2',
            ),
            const SizedBox(height: AppSpacing.s32),
            AutofillGroup(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    label: 'Full name',
                    controller: _name,
                    hint: 'Juan Dela Cruz',
                    errorText: _viewModel.nameError,
                    maxUtf16Units: Validators.maxNameLength,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                  ),
                  const SizedBox(height: AppSpacing.s16),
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
                    autofillHints: const [AutofillHints.newPassword],
                    onSubmitted: (_) => _continue(),
                  ),
                  // B2: ticks as the owner types; the policy sentence shows
                  // as the error under the field on Continue.
                  PasswordChecklist(controller: _password),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s24),
            if (googleError != null) ...[
              InlineError(googleError),
              const SizedBox(height: AppSpacing.s16),
            ],
            PrimaryButton(
              label: 'Continue',
              onPressed: busy ? null : _continue,
            ),
            const SizedBox(height: AppSpacing.s24),
            const OrDivider(),
            const SizedBox(height: AppSpacing.s24),
            GoogleButton(onPressed: _viewModel.google.execute, busy: busy),
            const SizedBox(height: AppSpacing.s16),
            PromptLink(
              prompt: 'Have an account?',
              link: 'Log in',
              onPressed: busy ? null : _logIn,
            ),
          ],
        );
      },
    );
  }
}
