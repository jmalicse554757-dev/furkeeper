import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_radius.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/user/profile_name.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/auth/forgot_password_screen.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/form_bits.dart';
import 'package:furkeeper/ui/core/widgets/form_widgets.dart';
import 'package:furkeeper/ui/core/widgets/password_checklist.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/core/widgets/responsive_text.dart';
import 'package:furkeeper/ui/profile/edit_profile_viewmodel.dart';
import 'package:furkeeper/ui/profile/widgets/city_picker_sheet.dart';
import 'package:furkeeper/ui/profile/widgets/phone_input.dart';
import 'package:furkeeper/ui/profile/widgets/photo_actions_sheet.dart';
import 'package:furkeeper/ui/profile/widgets/relogin_sheet.dart';
import 'package:furkeeper/utils/validators.dart';

/// Edit profile (screen 30).
class EditProfileScreen extends StatelessWidget {
  const EditProfileScreen({super.key});

  static const String title = 'Edit profile';

  /// Shown on the root messenger after a successful save (survives the pop).
  static const String savedMessage = 'Profile saved.';
  static const String coverLabel = 'Change cover';
  static const String photoLabel = 'Change profile photo';
  static const String nameLabel = 'Full name';
  static const String emailLabel = 'Email';
  static const String phoneLabel = 'Phone (optional)';
  static const String cityLabel = 'City';
  static const String phoneHelper =
      'Hidden on shared PDFs unless you turn it on.';
  static const String emailHelper =
      'Changing your email asks you to log in again.';
  static const String managedByGoogle = 'Managed by Google';
  static const String verified = 'Verified';
  static const String notVerified = 'Not verified';
  static const String passwordRow = 'Change password';
  static const String saveLabel = 'Save changes';
  static const String pickCity = 'Pick your city';
  static const String newEmailLabel = 'New email';
  static const String sendLink = 'Send link';
  static const String cancelLabel = 'Cancel';
  static const String newPasswordLabel = 'New password';
  static const String forgotPassword = 'Forgot password?';

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => EditProfileViewModel(
        auth: context.read<AuthRepository>(),
        users: context.read<UserRepository>(),
        picker: context.read<PetPhotoService>(),
        photos: context.read<ProfilePhotoService>(),
      ),
      child: const _EditProfileBody(),
    );
  }
}

class _EditProfileBody extends StatefulWidget {
  const _EditProfileBody();

  @override
  State<_EditProfileBody> createState() => _EditProfileBodyState();
}

class _EditProfileBodyState extends State<_EditProfileBody> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  bool _filled = false;

  EditProfileViewModel get _viewModel => context.read<EditProfileViewModel>();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _fillOnce(EditProfileViewModel viewModel) {
    if (_filled || viewModel.loading) return;
    _filled = true;
    _name.text = viewModel.name;
    _phone.text = viewModel.phone;
  }

  Future<void> _pickPhoto(ProfilePhotoKind kind) async {
    final EditProfileViewModel viewModel = _viewModel;
    final PhotoAction? action = await showPhotoActionsSheet(
      context,
      hasPhoto: viewModel.hasPhoto(kind),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case PhotoAction.remove:
        viewModel.removePhoto(kind);
      case PhotoAction.camera:
        await viewModel.pickPhoto.execute((
          kind: kind,
          source: PhotoSource.camera,
        ));
      case PhotoAction.gallery:
        await viewModel.pickPhoto.execute((
          kind: kind,
          source: PhotoSource.gallery,
        ));
    }
  }

  Future<void> _changeEmail() async {
    final EditProfileViewModel viewModel = _viewModel;
    final String? email = await showDialog<String>(
      context: context,
      builder: (_) => _EmailDialog(initial: viewModel.email),
    );
    if (email == null || email.isEmpty || !mounted) return;
    await runWithRelogin(
      context,
      run: () => viewModel.changeEmail.execute(email),
      result: () => viewModel.changeEmail.result,
    );
  }

  Future<void> _changePassword() async {
    final EditProfileViewModel viewModel = _viewModel;
    final Object? result = await showDialog<Object>(
      context: context,
      builder: (_) => _PasswordDialog(prefill: viewModel.forgotPasswordPrefill),
    );
    if (!mounted) return;
    if (result is ForgotPasswordPrefill) {
      context.pushNamed(AppRouteNames.forgotPassword, extra: result);
      return;
    }
    final String? password = result as String?;
    if (password == null || password.isEmpty) return;
    await runWithRelogin(
      context,
      run: () => viewModel.changePassword.execute(password),
      result: () => viewModel.changePassword.result,
    );
  }

  Future<void> _pickCity() async {
    final EditProfileViewModel viewModel = _viewModel;
    final CityChoice? choice = await showCityPickerSheet(
      context,
      options: viewModel.cityOptions,
      selected: viewModel.city,
    );
    if (choice == null || !mounted) return;
    viewModel.chooseCity(choice.city);
  }

  Future<void> _save() async {
    final EditProfileViewModel viewModel = _viewModel;
    await viewModel.save.execute();
    if (!mounted) return;
    if (viewModel.saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(EditProfileScreen.savedMessage)),
      );
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _onBack() async {
    final EditProfileViewModel viewModel = _viewModel;
    if (!viewModel.dirty) {
      Navigator.of(context).pop();
      return;
    }
    final bool discard = await confirmDiscardChanges(context);
    if (!discard || !mounted) return;
    await viewModel.discardChanges();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final EditProfileViewModel viewModel = context
        .watch<EditProfileViewModel>();
    _fillOnce(viewModel);
    final String? error = viewModel.error;
    final String? photoError = viewModel.photoError;
    final String? sentTo = viewModel.emailLinkSentTo;

    return PopScope(
      canPop: !viewModel.dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _onBack();
      },
      child: Scaffold(
        backgroundColor: AppColors.white,
        body: Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 200,
              child: _CoverBand(
                photo: viewModel.photoFor(ProfilePhotoKind.cover),
              ),
            ),
            SafeArea(
              bottom: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter,
                  AppSpacing.s8,
                  AppSpacing.gutter,
                  AppSpacing.s32,
                ),
                children: [
                  const SizedBox(height: 44),
                  Center(
                    child: _Avatar(
                      photo: viewModel.photoFor(ProfilePhotoKind.profile),
                      onTap: () => _pickPhoto(ProfilePhotoKind.profile),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  Center(
                    child: TextLink(
                      label: EditProfileScreen.photoLabel,
                      onPressed: () => _pickPhoto(ProfilePhotoKind.profile),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s16),
                  AppTextField(
                    label: EditProfileScreen.nameLabel,
                    controller: _name,
                    enabled: !viewModel.loading,
                    maxUtf16Units: maxProfileNameLength,
                    textCapitalization: TextCapitalization.words,
                    errorText: viewModel.nameError,
                    onChanged: viewModel.changeName,
                  ),
                  const SizedBox(height: AppSpacing.s16),
                  _EmailField(viewModel: viewModel, onChange: _changeEmail),
                  if (sentTo != null) ...[
                    const SizedBox(height: AppSpacing.s8),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        'We sent a link to $sentTo. Your email changes after '
                        'you open it.',
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.teal700,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.s16),
                  PhoneInput(
                    controller: _phone,
                    enabled: !viewModel.loading,
                    helper: EditProfileScreen.phoneHelper,
                    errorText: viewModel.phoneError,
                    onChanged: viewModel.changePhone,
                  ),
                  const SizedBox(height: AppSpacing.s16),
                  _CityField(
                    city: viewModel.city,
                    onTap: viewModel.loading ? null : _pickCity,
                  ),
                  if (!viewModel.googleOnly) ...[
                    const SizedBox(height: AppSpacing.s24),
                    _PasswordRow(onTap: _changePassword),
                    if (viewModel.passwordChanged) ...[
                      const SizedBox(height: AppSpacing.s8),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          'Your password is changed.',
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.teal700,
                          ),
                        ),
                      ),
                    ],
                  ],
                  if (photoError != null) ...[
                    const SizedBox(height: AppSpacing.s16),
                    InlineError(photoError),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: AppSpacing.s16),
                    InlineError(error),
                  ],
                  const SizedBox(height: AppSpacing.s32),
                  PrimaryButton(
                    label: EditProfileScreen.saveLabel,
                    busy: viewModel.save.running,
                    onPressed: viewModel.canSave ? _save : null,
                  ),
                ],
              ),
            ),
            // Above the list, so the back button and the cover pill can be
            // tapped (the list scrolls under them).
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.gutter,
                  AppSpacing.s8,
                  AppSpacing.gutter,
                  0,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _RoundButton(
                      label: 'Back',
                      icon: Icons.chevron_left_rounded,
                      onTap: _onBack,
                    ),
                    const SizedBox(width: AppSpacing.s16),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Semantics(
                          header: true,
                          // Scale down to one line so big text can't wrap the
                          // title down over the avatar (fix/small-screen-text).
                          child: FittedTitle(
                            EditProfileScreen.title,
                            style: AppTextStyles.headline.copyWith(
                              color: AppColors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    // Big text: the pill label wraps instead of pushing the
                    // row past the screen (AUDIT M2).
                    Flexible(
                      child: Semantics(
                        button: true,
                        label: EditProfileScreen.coverLabel,
                        onTap: () => _pickPhoto(ProfilePhotoKind.cover),
                        excludeSemantics: true,
                        child: Material(
                          color: AppColors.white,
                          shape: const StadiumBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _pickPhoto(ProfilePhotoKind.cover),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.photo_camera_outlined,
                                    size: 18,
                                    color: AppColors.ink,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      EditProfileScreen.coverLabel,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.bodySmall.copyWith(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The cover photo (or the teal gradient) behind everything.
class _CoverBand extends StatelessWidget {
  const _CoverBand({required this.photo});

  final File? photo;

  @override
  Widget build(BuildContext context) {
    final File? cover = photo;
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (cover == null)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.teal, AppColors.teal900],
                ),
              ),
            )
          else
            Image.file(
              cover,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const ColoredBox(color: AppColors.teal),
            ),
          Positioned(
            right: -20,
            top: -50,
            child: Container(
              width: 150,
              height: 150,
              decoration: const BoxDecoration(
                color: AppColors.coral,
                shape: BoxShape.circle,
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00000000), Color(0x33000000)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: AppColors.white,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: AppSpacing.roundButton,
            child: Icon(icon, color: AppColors.ink),
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.photo, required this.onTap});

  final File? photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final File? photoFile = photo;
    return SizedBox.square(
      dimension: 116,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 116,
            height: 116,
            padding: const EdgeInsets.all(4),
            decoration: const BoxDecoration(
              color: AppColors.white,
              shape: BoxShape.circle,
            ),
            child: ClipOval(
              child: photoFile == null
                  ? Container(
                      color: AppColors.veryLightTeal,
                      child: const Icon(
                        Icons.person,
                        size: 60,
                        color: AppColors.teal,
                      ),
                    )
                  : Image.file(
                      photoFile,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: AppColors.veryLightTeal,
                        child: Icon(
                          Icons.person,
                          size: 60,
                          color: AppColors.teal,
                        ),
                      ),
                    ),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 4,
            child: Semantics(
              button: true,
              label: EditProfileScreen.photoLabel,
              onTap: onTap,
              excludeSemantics: true,
              child: Material(
                color: AppColors.teal,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: const SizedBox.square(
                    dimension: AppSpacing.roundButton,
                    child: Icon(
                      Icons.photo_camera_outlined,
                      size: 20,
                      color: AppColors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmailField extends StatelessWidget {
  const _EmailField({required this.viewModel, required this.onChange});

  final EditProfileViewModel viewModel;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final bool googleOnly = viewModel.googleOnly;
    final String helper = googleOnly ? '' : EditProfileScreen.emailHelper;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: FieldLabel(EditProfileScreen.emailLabel)),
        const SizedBox(height: AppSpacing.s8),
        Semantics(
          button: !googleOnly,
          label: '${EditProfileScreen.emailLabel}, ${viewModel.email}',
          excludeSemantics: true,
          child: InkWell(
            onTap: googleOnly ? null : onChange,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.buttonHeight,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s16,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: AppColors.cardGray,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      viewModel.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.body.copyWith(
                        color: googleOnly ? AppColors.gray : AppColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  if (googleOnly)
                    Text(
                      EditProfileScreen.managedByGoogle,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.gray,
                        fontWeight: FontWeight.w700,
                      ),
                    )
                  else
                    _Pill(
                      text: viewModel.emailVerified
                          ? EditProfileScreen.verified
                          : EditProfileScreen.notVerified,
                      good: viewModel.emailVerified,
                    ),
                ],
              ),
            ),
          ),
        ),
        if (helper.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            helper,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
          ),
        ],
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.good});

  final String text;
  final bool good;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: good ? AppColors.veryLightTeal : AppColors.lightCoral,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: AppTextStyles.caption.copyWith(
          fontWeight: FontWeight.w700,
          color: good ? AppColors.teal700 : AppColors.amber,
        ),
      ),
    );
  }
}

class _CityField extends StatelessWidget {
  const _CityField({required this.city, required this.onTap});

  final String? city;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final String? value = city;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: FieldLabel(EditProfileScreen.cityLabel)),
        const SizedBox(height: AppSpacing.s8),
        Semantics(
          button: true,
          label:
              '${EditProfileScreen.cityLabel}, '
              '${value ?? EditProfileScreen.pickCity}',
          onTap: onTap,
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.buttonHeight,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s16,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: AppColors.cardGray,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value ?? EditProfileScreen.pickCity,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.body.copyWith(
                        color: value == null ? AppColors.gray : AppColors.ink,
                      ),
                    ),
                  ),
                  const Icon(Icons.expand_more_rounded, color: AppColors.gray),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The new email dialog; pops the address (the screen keeps the controller
/// alive until the dialog is gone).
class _EmailDialog extends StatefulWidget {
  const _EmailDialog({required this.initial});

  final String initial;

  @override
  State<_EmailDialog> createState() => _EmailDialogState();
}

class _EmailDialogState extends State<_EmailDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  /// Shown under the field; the dialog stays open until it's fixed
  /// (AUDIT M1).
  String? _error;

  void _send() {
    final String email = _controller.text.trim();
    final String? error = Validators.email(email);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(email);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(EditProfileScreen.emailLabel),
      content: AppTextField(
        label: EditProfileScreen.newEmailLabel,
        controller: _controller,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        maxUtf16Units: Validators.maxEmailLength,
        errorText: _error,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _send(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(EditProfileScreen.cancelLabel),
        ),
        TextButton(
          onPressed: _send,
          child: const Text(EditProfileScreen.sendLink),
        ),
      ],
    );
  }
}

/// The new password dialog: pops the password, or the prefill when the owner
/// picks "Forgot password?".
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.prefill});

  final ForgotPasswordPrefill prefill;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final TextEditingController _controller = TextEditingController();

  /// The policy message under the field until it's met (AUDIT M1).
  String? _error;

  void _save() {
    final String? error = Validators.newPassword(_controller.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(_controller.text);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(EditProfileScreen.passwordRow),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            label: EditProfileScreen.newPasswordLabel,
            controller: _controller,
            obscure: true,
            errorText: _error,
            maxUtf16Units: Validators.maxPasswordLength,
            autofillHints: const [AutofillHints.newPassword],
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _save(),
          ),
          // B2: ticks as the owner types.
          PasswordChecklist(controller: _controller),
          const SizedBox(height: AppSpacing.s8),
          Transform.translate(
            offset: const Offset(-AppSpacing.s8, 0),
            child: TextLink(
              label: EditProfileScreen.forgotPassword,
              onPressed: () => Navigator.of(context).pop(widget.prefill),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(EditProfileScreen.cancelLabel),
        ),
        TextButton(
          onPressed: _save,
          child: const Text(EditProfileScreen.saveLabel),
        ),
      ],
    );
  }
}

class _PasswordRow extends StatelessWidget {
  const _PasswordRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: EditProfileScreen.passwordRow,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          decoration: BoxDecoration(
            color: AppColors.cardGray,
            borderRadius: BorderRadius.circular(AppRadius.cardSmall),
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
          child: Row(
            children: [
              const Icon(Icons.lock_outline, size: 20, color: AppColors.ink),
              const SizedBox(width: AppSpacing.s16),
              Expanded(
                child: Text(
                  EditProfileScreen.passwordRow,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.gray),
            ],
          ),
        ),
      ),
    );
  }
}
