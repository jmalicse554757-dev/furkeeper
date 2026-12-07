import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_radius.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/repositories/sync/connection_status.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/form_bits.dart';
import 'package:furkeeper/ui/profile/delete_account_viewmodel.dart';
import 'package:furkeeper/ui/profile/widgets/relogin_sheet.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// Delete account (screen 25, BR-36). No reason chips (decided).
class DeleteAccountScreen extends StatelessWidget {
  const DeleteAccountScreen({super.key});

  static const String title = 'Delete account';

  /// P1: names the user's Buddy; "None" → neutral words.
  static String mochiLine(String? buddy) => BuddyChoice.words(
    buddy,
    (n) => "$n will miss you. Before you go, here's what happens.",
    none: "We'll miss you. Before you go, here's what happens.",
  );
  static const String willDeleteHeading = 'WE WILL DELETE';
  static const String willDeleteAccount = 'Your account and login';
  static const String willDeletePets =
      'All pets, records, photos and reminders';
  static const String willDeleteReports =
      'Your account is removed from your reports and feedback. What you '
      'wrote in them is kept to help improve the app.';
  static const String graceTitle = 'You have ';
  static const String graceDays = '30 days';
  static const String graceBody =
      ' to change your mind. Just log in again. After that, it\'s gone for '
      'good, as required by the Data Privacy Act (RA 10173).';
  static const String photosNote =
      "Photos on this phone are deleted now and can't be recovered, even if "
      'you cancel.';
  static const String downloadFirst = 'Download my data first';
  static const String tickLabel =
      "I understand this deletes all my pets' records";
  static const String deleteLabel = 'Delete my account';
  static const String keepLabel = 'Keep my account';

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => DeleteAccountViewModel(
        account: context.read<AccountRepository>(),
        connection: context.read<ConnectionStatus>(),
        notices: context.read<AccountNotices>(),
      ),
      child: const _DeleteAccountBody(),
    );
  }
}

class _DeleteAccountBody extends StatelessWidget {
  const _DeleteAccountBody();

  Future<void> _delete(BuildContext context) async {
    final DeleteAccountViewModel viewModel = context
        .read<DeleteAccountViewModel>();
    await runWithRelogin(
      context,
      run: viewModel.delete.execute,
      result: () => viewModel.delete.result,
    );
  }

  @override
  Widget build(BuildContext context) {
    final DeleteAccountViewModel viewModel = context
        .watch<DeleteAccountViewModel>();
    final String? error = viewModel.error;
    final bool canDelete = viewModel.canDelete;

    return AuthScaffold(
      onBack: () => Navigator.of(context).pop(),
      children: [
        const AuthHeader(title: DeleteAccountScreen.title),
        const SizedBox(height: AppSpacing.s24),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const BuddyImage(height: 64, worried: true, brand: true),
            const SizedBox(width: AppSpacing.s16),
            Expanded(
              child: Text(
                DeleteAccountScreen.mochiLine(BuddyScope.of(context)),
                style: AppTextStyles.body.copyWith(color: AppColors.ink),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s24),
        Text(
          DeleteAccountScreen.willDeleteHeading,
          style: AppTextStyles.caption.copyWith(
            letterSpacing: 0.8,
            fontWeight: FontWeight.w800,
            color: AppColors.gray,
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        const _DeleteLine(DeleteAccountScreen.willDeleteAccount),
        const _DeleteLine(DeleteAccountScreen.willDeletePets),
        const _DeleteLine(DeleteAccountScreen.willDeleteReports),
        const SizedBox(height: AppSpacing.s16),
        Container(
          padding: const EdgeInsets.all(AppSpacing.s16),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(AppRadius.cardSmall),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: DeleteAccountScreen.graceTitle),
                TextSpan(
                  text: DeleteAccountScreen.graceDays,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const TextSpan(text: DeleteAccountScreen.graceBody),
              ],
            ),
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.ink),
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        Text(
          DeleteAccountScreen.photosNote,
          style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
        ),
        const SizedBox(height: AppSpacing.s8),
        Transform.translate(
          offset: const Offset(-AppSpacing.s8, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextLink(
              label: DeleteAccountScreen.downloadFirst,
              onPressed: () => context.pushNamed(AppRouteNames.privacyData),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.s16),
        Semantics(
          checked: viewModel.understood,
          label: DeleteAccountScreen.tickLabel,
          // One TalkBack item (Nov 17 rule): own tap, inner Checkbox hidden.
          onTap: () => viewModel.setUnderstood(!viewModel.understood),
          excludeSemantics: true,
          child: InkWell(
            onTap: () => viewModel.setUnderstood(!viewModel.understood),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                children: [
                  Checkbox(
                    value: viewModel.understood,
                    onChanged: (value) =>
                        viewModel.setUnderstood(value ?? false),
                    activeColor: AppColors.teal700,
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  Expanded(
                    child: Text(
                      DeleteAccountScreen.tickLabel,
                      style: AppTextStyles.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: AppSpacing.s8),
          InlineError(error),
        ],
        const SizedBox(height: AppSpacing.s32),
        SizedBox(
          width: double.infinity,
          height: AppSpacing.buttonHeight,
          child: FilledButton(
            onPressed: canDelete ? () => _delete(context) : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.red,
              disabledBackgroundColor: AppColors.buttonGray,
              foregroundColor: AppColors.white,
              disabledForegroundColor: AppColors.gray,
              shape: const StadiumBorder(),
              textStyle: AppTextStyles.button,
            ),
            child: viewModel.busy
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.white,
                    ),
                  )
                : const Text(DeleteAccountScreen.deleteLabel),
          ),
        ),
        const SizedBox(height: AppSpacing.s16),
        SizedBox(
          width: double.infinity,
          height: AppSpacing.buttonHeight,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.buttonGray,
              foregroundColor: AppColors.ink,
              shape: const StadiumBorder(),
              textStyle: AppTextStyles.button,
            ),
            child: const Text(DeleteAccountScreen.keepLabel),
          ),
        ),
      ],
    );
  }
}

class _DeleteLine extends StatelessWidget {
  const _DeleteLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.close_rounded, size: 18, color: AppColors.red),
          ),
          const SizedBox(width: AppSpacing.s8),
          Expanded(child: Text(text, style: AppTextStyles.bodySmall)),
        ],
      ),
    );
  }
}
