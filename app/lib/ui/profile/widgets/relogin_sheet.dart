import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_radius.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/core/widgets/form_bits.dart';
import 'package:furkeeper/ui/core/widgets/google_button.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/profile/relogin_viewmodel.dart';
import 'package:furkeeper/utils/result.dart';

/// The re-login sheet (15.4 #4). Email accounts type their password;
/// Google-only accounts continue with Google. True = logged in again.
Future<bool> showReloginSheet(BuildContext context) async {
  final AuthRepository auth = context.read<AuthRepository>();
  final bool? ok = await showModalBottomSheet<bool>(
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
      create: (_) => ReloginViewModel(auth: auth),
      child: const ReloginSheet(),
    ),
  );
  return ok ?? false;
}

/// Runs [run]; when its result needs a re-login, asks for it and runs the
/// same action again (the C12 pattern for change email, change password,
/// Prepare my file and Delete my account).
Future<void> runWithRelogin(
  BuildContext context, {
  required Future<void> Function() run,
  required Result<Object?>? Function() result,
}) async {
  await run();
  if (!context.mounted) return;
  if (!needsRelogin(result())) return;
  final bool ok = await showReloginSheet(context);
  if (!ok || !context.mounted) return;
  await run();
}

/// Sheet content: title, the account email, one field (or Google).
class ReloginSheet extends StatefulWidget {
  const ReloginSheet({super.key});

  static const String title = 'Log in again';
  static const String body =
      'For your safety, please log in again to continue.';
  static const String passwordLabel = 'Password';
  static const String continueLabel = 'Continue';

  @override
  State<ReloginSheet> createState() => _ReloginSheetState();
}

class _ReloginSheetState extends State<ReloginSheet> {
  final TextEditingController _password = TextEditingController();

  /// Close once: a second rebuild before the pop would close the screen
  /// below the sheet too.
  bool _closing = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ReloginViewModel viewModel = context.watch<ReloginViewModel>();
    if (viewModel.done && !_closing) {
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop(true);
      });
    }
    final String? error = viewModel.error;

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
            Semantics(
              header: true,
              child: Text(ReloginSheet.title, style: AppTextStyles.headline),
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              ReloginSheet.body,
              style: AppTextStyles.body.copyWith(color: AppColors.gray),
            ),
            const SizedBox(height: AppSpacing.s16),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s16,
                vertical: 14,
              ),
              decoration: BoxDecoration(
                color: AppColors.cardGray,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                viewModel.email,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.body,
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            if (viewModel.googleOnly)
              GoogleButton(
                onPressed: viewModel.busy
                    ? null
                    : () => viewModel.withGoogle.execute(),
                busy: viewModel.busy,
              )
            else ...[
              AppTextField(
                label: ReloginSheet.passwordLabel,
                controller: _password,
                obscure: true,
                autofillHints: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) =>
                    viewModel.withPassword.execute(_password.text),
              ),
              const SizedBox(height: AppSpacing.s16),
              PrimaryButton(
                label: ReloginSheet.continueLabel,
                busy: viewModel.busy,
                onPressed: () => viewModel.withPassword.execute(_password.text),
              ),
            ],
            if (error != null) ...[
              const SizedBox(height: AppSpacing.s16),
              InlineError(error),
            ],
          ],
        ),
      ),
    );
  }
}
