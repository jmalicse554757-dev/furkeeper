import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/auth/consent_viewmodel.dart';
import 'package:furkeeper/ui/core/auth_scaffold.dart';
import 'package:furkeeper/ui/core/form_bits.dart';
import 'package:furkeeper/ui/core/primary_button.dart';
import 'package:furkeeper/utils/result.dart';

/// Screen 4. Plain-language notice and the 2 required boxes (BR-02).
class ConsentScreen extends StatefulWidget {
  const ConsentScreen({super.key});

  static const String verifySnack = 'We sent a link to verify your email.';
  static const String tickBoth = 'Tick both boxes to continue.';

  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  late final ConsentViewModel _viewModel = context.read<ConsentViewModel>();
  late final TapGestureRecognizer _termsTap = TapGestureRecognizer()
    ..onTap = () => context.pushNamed(AppRouteNames.legalTerms);
  late final TapGestureRecognizer _privacyTap = TapGestureRecognizer()
    ..onTap = () => context.pushNamed(AppRouteNames.legalPrivacy);

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  String get _subtitle => switch (_viewModel.consentCase) {
    ConsentCase.emailSignUp =>
      "Step 2 of 2 · Here's what we do with your data.",
    ConsentCase.newProfile => "Here's what we do with your data.",
    ConsentCase.newPolicy =>
      'We updated our Terms and Privacy Policy. Please review to continue.',
  };

  String get _buttonLabel => _viewModel.consentCase == ConsentCase.newPolicy
      ? 'Accept and continue'
      : 'Create account';

  Future<void> _back() async {
    if (_viewModel.consentCase == ConsentCase.emailSignUp) {
      // Draft kept: Sign up shows the same values again.
      if (context.canPop()) {
        context.pop();
      } else {
        context.goNamed(AppRouteNames.signUp);
      }
      return;
    }
    // b/c: no app without consent, so Back signs out; the guards then
    // show Log in (or Welcome on first launch).
    await _viewModel.signOut.execute();
  }

  Future<void> _submit() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await _viewModel.submit.execute();
    if (!mounted) return;
    final Result<ConsentDone>? result = _viewModel.submit.result;
    if (result is! Ok<ConsentDone>) return;

    final bool emailSignUp = _viewModel.consentCase == ConsentCase.emailSignUp;
    context.goNamed(switch (result.value) {
      ConsentDone.addPet => AppRouteNames.addPet,
      ConsentDone.home => AppRouteNames.home,
    });
    _viewModel.finishFlow();
    if (emailSignUp) {
      messenger.showSnackBar(
        const SnackBar(content: Text(ConsentScreen.verifySnack)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _viewModel,
        _viewModel.submit,
        _viewModel.signOut,
      ]),
      builder: (context, _) {
        final bool busy =
            _viewModel.submit.running || _viewModel.signOut.running;
        final String? error = _viewModel.error;
        return AuthScaffold(
          onBack: busy ? () {} : _back,
          children: [
            AuthHeader(title: 'Your privacy', subtitle: _subtitle),
            const SizedBox(height: AppSpacing.s24),
            const _NoticeRow(
              icon: Icons.mail_outline,
              lead: 'We collect',
              rest: ' your name, email, pet details, records and photos.',
            ),
            const _NoticeRow(
              icon: Icons.notifications_none,
              lead: 'To keep',
              rest:
                  ' your records and remind you. Your location stays on '
                  'your phone.',
            ),
            const _NoticeRow(
              icon: Icons.shield_outlined,
              lead: 'Stored',
              rest: ' securely on Firebase until you delete your account.',
            ),
            const _NoticeRow(
              icon: Icons.person_outline,
              lead: 'You can',
              rest: ' view, download or delete your data anytime.',
            ),
            const SizedBox(height: AppSpacing.s8),
            const Divider(color: AppColors.buttonGray, height: 1),
            const SizedBox(height: AppSpacing.s16),
            _CheckRow(
              value: _viewModel.terms,
              onChanged: busy ? null : _viewModel.setTerms,
              semanticLabel: 'I agree to the Terms and Privacy Policy.',
              text: TextSpan(
                children: [
                  const TextSpan(text: 'I agree to the '),
                  TextSpan(
                    text: 'Terms',
                    style: const TextStyle(
                      color: AppColors.teal700,
                      fontWeight: FontWeight.w700,
                    ),
                    recognizer: _termsTap,
                  ),
                  const TextSpan(text: ' and '),
                  TextSpan(
                    text: 'Privacy Policy',
                    style: const TextStyle(
                      color: AppColors.teal700,
                      fontWeight: FontWeight.w700,
                    ),
                    recognizer: _privacyTap,
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
            ),
            _CheckRow(
              value: _viewModel.dataProcessing,
              onChanged: busy ? null : _viewModel.setDataProcessing,
              semanticLabel:
                  'I consent to processing of my data under the Data '
                  'Privacy Act of 2012.',
              text: const TextSpan(
                text:
                    'I consent to processing of my data under the Data '
                    'Privacy Act of 2012.',
              ),
            ),
            const SizedBox(height: AppSpacing.s24),
            if (error != null) ...[
              InlineError(error),
              const SizedBox(height: AppSpacing.s16),
            ],
            PrimaryButton(
              label: _buttonLabel,
              busy: _viewModel.submit.running,
              onPressed: _viewModel.canSubmit ? _submit : null,
            ),
            if (!_viewModel.terms || !_viewModel.dataProcessing) ...[
              const SizedBox(height: AppSpacing.s8),
              Text(
                ConsentScreen.tickBoth,
                textAlign: TextAlign.center,
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({
    required this.icon,
    required this.lead,
    required this.rest,
  });

  final IconData icon;
  final String lead;
  final String rest;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: AppColors.teal),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: lead,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: rest),
                ],
              ),
              style: AppTextStyles.body,
            ),
          ),
        ],
      ),
    );
  }
}

/// A required box: the whole row toggles it; 44 px targets.
class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    required this.text,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String semanticLabel;
  final InlineSpan text;

  @override
  Widget build(BuildContext context) {
    final ValueChanged<bool>? changed = onChanged;
    return InkWell(
      onTap: changed == null ? null : () => changed(!value),
      borderRadius: BorderRadius.circular(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox.square(
              dimension: AppSpacing.minTouchTarget,
              child: Transform.scale(
                scale: 22 / 18, // Material's box is 18 px; the design is 22
                child: Checkbox(
                  value: value,
                  onChanged: changed == null ? null : (v) => changed(v!),
                  activeColor: AppColors.teal,
                  semanticLabel: semanticLabel,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                // The checkbox reads the whole sentence; the Terms and
                // Privacy Policy links in this text stay reachable.
                child: Text.rich(text, style: AppTextStyles.body),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
