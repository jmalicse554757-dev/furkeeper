import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:furkeeper/app/config/policy.dart';
import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_radius.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/export/data_export_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/form_bits.dart';
import 'package:furkeeper/ui/core/widgets/secondary_button.dart';
import 'package:furkeeper/ui/profile/privacy_data_viewmodel.dart';
import 'package:furkeeper/ui/profile/widgets/relogin_sheet.dart';

/// Privacy and your data (screen 28).
class PrivacyDataScreen extends StatelessWidget {
  const PrivacyDataScreen({super.key});

  static const String title = 'Privacy and your data';
  static const String subtitle = 'Data Privacy Act of 2012 (RA 10173)';
  static const String agreedHeading = 'WHAT YOU AGREED TO';
  static const String dataHeading = 'YOUR DATA';

  static const String accountRow = 'Account and pet records';
  static const String accountNote = 'Needed for the app to work.';
  static const String requiredPill = 'Required';
  static const String crashRow = 'Crash reports';
  static const String crashNote = 'Sends error details when the app crashes.';
  static const String tipsRow = 'Tips and news by email';
  static const String tipsNote = 'About once a month. No ads.';

  static const String downloadRow = 'Download a copy';
  static const String downloadNote =
      'All your pets, records, reminders, notifications and problem reports '
      'in one file you can keep.';
  static const String prepareLabel = 'Prepare my file';
  static const String preparingLabel = 'Preparing your file…';
  static const String photosNote =
      'Photos stay on your phone and are not in the file.';
  // X8: feedback is write-only, so it isn't in the file (BR-35).
  static const String feedbackNote =
      "Feedback you sent isn't in this file. To get a copy, email "
      '$privacyOfficerEmail.';
  static const String verifyFirst = 'Verify your email to prepare your file.';
  static const String readyNote = 'Your file is ready. Pick where to keep it.';

  static const String policyRow = 'Read the privacy policy';
  static const String officerRow = 'Contact our privacy officer';
  static const String deleteRow = 'Delete my account';

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => PrivacyDataViewModel(
        auth: context.read<AuthRepository>(),
        users: context.read<UserRepository>(),
        export: context.read<DataExportRepository>(),
      ),
      child: const _PrivacyDataBody(),
    );
  }
}

class _PrivacyDataBody extends StatelessWidget {
  const _PrivacyDataBody();

  Future<void> _prepare(BuildContext context) async {
    final PrivacyDataViewModel viewModel = context.read<PrivacyDataViewModel>();
    await runWithRelogin(
      context,
      run: viewModel.download.execute,
      result: () => viewModel.download.result,
    );
  }

  Future<void> _contactOfficer(BuildContext context, Uri mailto) async {
    try {
      await launchUrl(mailto);
    } on Object {
      // No mail app: nothing else to do here.
    }
  }

  @override
  Widget build(BuildContext context) {
    final PrivacyDataViewModel viewModel = context.watch<PrivacyDataViewModel>();
    final String agreed = viewModel.agreedLabel;
    final String? error = viewModel.error;

    return AuthScaffold(
      onBack: () => Navigator.of(context).pop(),
      children: [
        AuthHeader(
          title: PrivacyDataScreen.title,
          subtitle: PrivacyDataScreen.subtitle,
        ),
        const SizedBox(height: AppSpacing.s24),
        const _Heading(PrivacyDataScreen.agreedHeading),
        const SizedBox(height: AppSpacing.s8),
        Container(
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(AppRadius.cardMedium),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s16,
            vertical: AppSpacing.s8,
          ),
          child: Column(
            children: [
              _SwitchRow(
                title: PrivacyDataScreen.accountRow,
                note: agreed.isEmpty
                    ? PrivacyDataScreen.accountNote
                    : '${PrivacyDataScreen.accountNote} $agreed',
                trailing: const _RequiredPill(),
              ),
              const Divider(height: 1, color: AppColors.divider),
              _SwitchRow(
                title: PrivacyDataScreen.crashRow,
                note: PrivacyDataScreen.crashNote,
                value: viewModel.crash,
                onChanged: (value) => viewModel.setCrash.execute(value),
              ),
              const Divider(height: 1, color: AppColors.divider),
              _SwitchRow(
                title: PrivacyDataScreen.tipsRow,
                note: PrivacyDataScreen.tipsNote,
                value: viewModel.tips,
                onChanged: (value) => viewModel.setTips.execute(value),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s24),
        const _Heading(PrivacyDataScreen.dataHeading),
        const SizedBox(height: AppSpacing.s8),
        Container(
          padding: const EdgeInsets.all(AppSpacing.s16),
          decoration: BoxDecoration(
            color: AppColors.cardGray,
            borderRadius: BorderRadius.circular(AppRadius.cardMedium),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                PrivacyDataScreen.downloadRow,
                style: AppTextStyles.title.copyWith(fontSize: 18),
              ),
              const SizedBox(height: AppSpacing.s8),
              Text(
                PrivacyDataScreen.downloadNote,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.gray,
                ),
              ),
              if (!viewModel.emailVerified) ...[
                const SizedBox(height: AppSpacing.s8),
                Text(
                  PrivacyDataScreen.verifyFirst,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.amber,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.s16),
              SecondaryButton(
                label: viewModel.download.running
                    ? PrivacyDataScreen.preparingLabel
                    : PrivacyDataScreen.prepareLabel,
                onPressed: viewModel.download.running
                    ? null
                    : () => _prepare(context),
              ),
              const SizedBox(height: AppSpacing.s8),
              Text(
                PrivacyDataScreen.photosNote,
                style: AppTextStyles.caption.copyWith(color: AppColors.gray),
              ),
              const SizedBox(height: AppSpacing.s8),
              Text(
                PrivacyDataScreen.feedbackNote,
                style: AppTextStyles.caption.copyWith(color: AppColors.gray),
              ),
              if (viewModel.downloaded) ...[
                const SizedBox(height: AppSpacing.s8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    PrivacyDataScreen.readyNote,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.teal700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: AppSpacing.s16),
          InlineError(error),
        ],
        const SizedBox(height: AppSpacing.s24),
        _LinkRow(
          label: PrivacyDataScreen.policyRow,
          onTap: () => context.pushNamed(AppRouteNames.legalPrivacy),
        ),
        _LinkRow(
          label: PrivacyDataScreen.officerRow,
          onTap: () => _contactOfficer(context, viewModel.privacyOfficerMailto),
        ),
        _LinkRow(
          label: PrivacyDataScreen.deleteRow,
          color: AppColors.red,
          onTap: () => context.pushNamed(AppRouteNames.deleteAccount),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTextStyles.caption.copyWith(
        letterSpacing: 0.8,
        fontWeight: FontWeight.w800,
        color: AppColors.gray,
      ),
    );
  }
}

class _RequiredPill extends StatelessWidget {
  const _RequiredPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.buttonGray,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        PrivacyDataScreen.requiredPill,
        style: AppTextStyles.caption.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.gray,
        ),
      ),
    );
  }
}

/// Title + note, with a switch on the right (or another trailing widget).
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.note,
    this.value,
    this.onChanged,
    this.trailing,
  });

  final String title;
  final String note;
  final bool? value;
  final ValueChanged<bool>? onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final bool? switchValue = value;
    final Widget? end = trailing;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  note,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.gray,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s8),
          if (switchValue != null && onChanged != null)
            Semantics(
              label: title,
              child: Switch.adaptive(
                value: switchValue,
                onChanged: onChanged,
                activeTrackColor: AppColors.teal700,
              ),
            )
          else if (end != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: end,
            ),
        ],
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.label,
    required this.onTap,
    this.color = AppColors.ink,
  });

  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.divider)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
              if (color != AppColors.red)
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.gray,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
