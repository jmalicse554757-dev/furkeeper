import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_radius.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/form_bits.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/core/widgets/secondary_button.dart';
import 'package:furkeeper/ui/share/share_pdf_viewmodel.dart';
import 'package:furkeeper/ui/share/widgets/pdf_preview.dart';
import 'package:furkeeper/utils/share_pdf_content.dart';

/// Share with vet (screen 24, BR-04/25/26). The router provides the
/// [SharePdfViewModel]; every choice goes through it.
class ShareRecordScreen extends StatelessWidget {
  const ShareRecordScreen({super.key});

  static const String title = 'Share with your vet';
  static const String includeHeading = 'WHAT TO INCLUDE';
  static const String emojiNote = "Emoji aren't printed in the PDF.";
  static const String phoneHelper = 'Hidden unless you turn it on.';
  static const String verifyText =
      'Verify your email to share PDFs and download your data.';
  static const String resendLabel = 'Resend link';
  static const String shareLabel = 'Share PDF';
  static const String sharedMessage = 'PDF ready to send.';
  static const String missingText = 'This pet is no longer here.';
  static const String backLabel = 'Back';

  Future<void> _share(BuildContext context, SharePdfViewModel viewModel) async {
    await viewModel.share.execute();
    if (!context.mounted || !viewModel.shared) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(sharedMessage)));
  }

  @override
  Widget build(BuildContext context) {
    final SharePdfViewModel viewModel = context.watch<SharePdfViewModel>();

    if (viewModel.missing) {
      return AuthScaffold(
        onBack: () => Navigator.of(context).pop(),
        children: [
          const AuthHeader(title: title),
          const SizedBox(height: AppSpacing.s24),
          const Text(missingText, style: AppTextStyles.body),
          const SizedBox(height: AppSpacing.s16),
          SecondaryButton(
            label: backLabel,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      );
    }

    final SharePdfContent? preview = viewModel.preview;
    final String? error = viewModel.error;
    final String status = viewModel.shared ? sharedMessage : '';

    return AuthScaffold(
      onBack: () => Navigator.of(context).pop(),
      children: [
        AuthHeader(
          title: title,
          subtitle: viewModel.loading
              ? null
              : "${viewModel.petName}'s health record",
        ),
        if (viewModel.loading) ...[
          const SizedBox(height: AppSpacing.s48),
          Center(
            child: Semantics(
              label: 'Loading the preview',
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ),
        ] else ...[
          const SizedBox(height: AppSpacing.s24),
          if (preview != null) PdfPreview(content: preview),
          if (!viewModel.emailVerified) ...[
            const SizedBox(height: AppSpacing.s16),
            _VerifyNotice(viewModel: viewModel),
          ],
          const SizedBox(height: AppSpacing.s24),
          Text(
            includeHeading,
            style: AppTextStyles.caption.copyWith(
              letterSpacing: 0.8,
              fontWeight: FontWeight.w800,
              color: AppColors.gray,
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          Wrap(
            spacing: AppSpacing.s8,
            runSpacing: AppSpacing.s8,
            children: [
              for (final SharePdfPart part in viewModel.parts)
                if (part != SharePdfPart.ownerPhone)
                  _PartChip(
                    label: part == SharePdfPart.petInfo
                        ? part.label
                        : '${part.label} · ${viewModel.countFor(part)}',
                    selected: viewModel.isOn(part),
                    onChanged: (on) => viewModel.setPart(part, on),
                  ),
            ],
          ),
          if (viewModel.hasPhone) ...[
            const SizedBox(height: AppSpacing.s16),
            _PhoneRow(viewModel: viewModel),
          ],
          const SizedBox(height: AppSpacing.s16),
          Text(
            emojiNote,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
          ),
          if (status.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.s8),
            Semantics(
              liveRegion: true,
              child: Text(
                status,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.teal700,
                ),
              ),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: AppSpacing.s16),
            InlineError(error),
          ],
          const SizedBox(height: AppSpacing.s24),
          PrimaryButton(
            label: shareLabel,
            icon: Icons.ios_share,
            busy: viewModel.share.running,
            onPressed: viewModel.canShare
                ? () => _share(context, viewModel)
                : null,
          ),
        ],
      ],
    );
  }
}

class _VerifyNotice extends StatelessWidget {
  const _VerifyNotice({required this.viewModel});

  final SharePdfViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.s16),
      decoration: BoxDecoration(
        color: AppColors.veryLightTeal,
        borderRadius: BorderRadius.circular(AppRadius.cardSmall),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.mark_email_unread_outlined, color: AppColors.teal),
          const SizedBox(width: AppSpacing.s8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ShareRecordScreen.verifyText, style: AppTextStyles.bodySmall),
                Transform.translate(
                  offset: const Offset(-AppSpacing.s8, 0),
                  child: TextLink(
                    label: ShareRecordScreen.resendLabel,
                    onPressed: viewModel.resendVerification.execute,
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

/// A "what to include" chip: 44 px tall, teal outline + check when on.
class _PartChip extends StatelessWidget {
  const _PartChip({
    required this.label,
    required this.selected,
    required this.onChanged,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: selected,
      label: '$label, ${selected ? 'included' : 'left out'}',
      onTap: () => onChanged(!selected),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onChanged(!selected),
        borderRadius: BorderRadius.circular(24),
        child: Container(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.veryLightTeal : AppColors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selected ? AppColors.teal700 : AppColors.divider,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: AppColors.teal700,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: AppTextStyles.bodySmall.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected ? AppColors.teal700 : AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhoneRow extends StatelessWidget {
  const _PhoneRow({required this.viewModel});

  final SharePdfViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final bool on = viewModel.isOn(SharePdfPart.ownerPhone);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                SharePdfPart.ownerPhone.label,
                style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(
                ShareRecordScreen.phoneHelper,
                style: AppTextStyles.caption.copyWith(color: AppColors.gray),
              ),
            ],
          ),
        ),
        Semantics(
          label: SharePdfPart.ownerPhone.label,
          child: Switch.adaptive(
            value: on,
            onChanged: (value) =>
                viewModel.setPart(SharePdfPart.ownerPhone, value),
            activeTrackColor: AppColors.teal700,
          ),
        ),
      ],
    );
  }
}
