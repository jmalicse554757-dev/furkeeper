import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_radius.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/repositories/account/account_repository.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/data/repositories/notification/notification_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/data/repositories/user/user_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/core/session/account_notices.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/form_bits.dart';
import 'package:furkeeper/ui/reminders/notification_feed.dart';
import 'package:furkeeper/ui/profile/profile_viewmodel.dart';
import 'package:furkeeper/ui/profile/widgets/photo_cache.dart';
import 'package:furkeeper/ui/profile/widgets/reminder_times_sheet.dart';
import 'package:furkeeper/utils/buddy_help.dart';
import 'package:furkeeper/ui/core/widgets/buddy_help_button.dart';

/// Profile (screen 11), the Profile tab.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  static const String title = 'Profile';
  static const String editLabel = 'Edit profile';
  static const String settingsHeading = 'SETTINGS';
  static const String helpHeading = 'HELP';
  static const String accountHeading = 'ACCOUNT';

  static const String upToDateLabel = 'Up to date';
  static const String tasksDoneLabel = 'Tasks done';
  static const String petsLabel = 'Pets';

  static const String remindersRow = 'Reminders';
  static const String buddyRow = 'Your Buddy';
  static const String privacyRow = 'Privacy and your data';
  static const String reportRow = 'Report a problem';
  static const String myReportsRow = 'My reports';
  static const String feedbackRow = 'Send feedback';
  static const String signOutAllRow = 'Sign out of all devices';
  static const String logOutRow = 'Log out';

  static const String verifyText =
      'Verify your email to share PDFs and download your data.';
  static const String resendLabel = 'Resend link';

  static const String logOutTitle = 'Log out of FurKeeper?';
  static const String logOutBody = "You'll need to log in again.";
  static const String logOutConfirm = 'Log out';
  static const String signOutAllTitle = 'Sign out of all devices?';
  static const String signOutAllBody =
      "You'll need to log in again on every phone, including this one.";
  static const String signOutAllConfirm = 'Sign out all';
  static const String cancelLabel = 'Cancel';

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => ProfileViewModel(
        auth: context.read<AuthRepository>(),
        users: context.read<UserRepository>(),
        pets: context.read<PetRepository>(),
        records: context.read<RecordRepository>(),
        reports: context.read<ReportRepository>(),
        photos: context.read<ProfilePhotoService>(),
        account: context.read<AccountRepository>(),
        notices: context.read<AccountNotices>(),
        feed: NotificationFeed(
          pets: context.read<PetRepository>(),
          records: context.read<RecordRepository>(),
          users: context.read<UserRepository>(),
          auth: context.read<AuthRepository>(),
          notifications: context.read<NotificationRepository>(),
        ),
      ),
      child: const _ProfileBody(),
    );
  }
}

class _ProfileBody extends StatelessWidget {
  const _ProfileBody();

  Future<void> _openProfile(BuildContext context) async {
    final ProfileViewModel viewModel = context.read<ProfileViewModel>();
    await context.pushNamed(AppRouteNames.editProfile);
    if (!context.mounted) return;
    // B7: Edit profile saves over the same files, and Flutter keeps decoded
    // images by path: drop them so the new photos show right away.
    await evictPhotoCache([viewModel.photo, viewModel.cover]);
    if (context.mounted) unawaited(viewModel.reloadPhotos());
  }

  Future<void> _openReminders(BuildContext context) async {
    final ProfileViewModel viewModel = context.read<ProfileViewModel>();
    final ReminderTimes? times = await showReminderTimesSheet(
      context,
      remindAt: viewModel.remindAt,
      quietFrom: viewModel.quietFrom,
      quietTo: viewModel.quietTo,
    );
    if (times == null || !context.mounted) return;
    await viewModel.setReminderTimes.execute(times);
  }

  Future<void> _confirmSignOut(
    BuildContext context, {
    required String title,
    required String body,
    required String confirm,
    required Future<void> Function() run,
  }) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(ProfileScreen.cancelLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirm),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await run();
  }

  @override
  Widget build(BuildContext context) {
    final ProfileViewModel viewModel = context.watch<ProfileViewModel>();
    final String? error = viewModel.error;

    return Scaffold(
      backgroundColor: AppColors.cardGray,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 220,
            child: _HeaderBand(
              cover: viewModel.cover,
              version: viewModel.photosVersion,
            ),
          ),
          SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.gutter,
                AppSpacing.s16,
                AppSpacing.gutter,
                AppSpacing.s32,
              ),
              children: [
                _TopBar(unread: viewModel.hasUnreadNotifications),
                const SizedBox(height: AppSpacing.s16),
                _ProfileCard(
                  viewModel: viewModel,
                  onEdit: () => _openProfile(context),
                ),
                if (!viewModel.emailVerified) ...[
                  const SizedBox(height: AppSpacing.s16),
                  _VerifyCard(viewModel: viewModel),
                ],
                if (error != null) ...[
                  const SizedBox(height: AppSpacing.s16),
                  InlineError(error),
                ],
                const SizedBox(height: AppSpacing.s24),
                const _Heading(ProfileScreen.settingsHeading),
                const SizedBox(height: AppSpacing.s8),
                _Rows(
                  children: [
                    _Row(
                      icon: Icons.notifications_none_rounded,
                      label: ProfileScreen.remindersRow,
                      value: viewModel.reminderTimeLabel,
                      onTap: () => _openReminders(context),
                    ),
                    _Row(
                      icon: Icons.sentiment_satisfied_alt_outlined,
                      label: ProfileScreen.buddyRow,
                      value: viewModel.buddyLabel,
                      onTap: () => context.pushNamed(AppRouteNames.chooseBuddy),
                    ),
                    _Row(
                      icon: Icons.shield_outlined,
                      label: ProfileScreen.privacyRow,
                      onTap: () => context.pushNamed(AppRouteNames.privacyData),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s24),
                const _Heading(ProfileScreen.helpHeading),
                const SizedBox(height: AppSpacing.s8),
                _Rows(
                  children: [
                    _Row(
                      icon: Icons.warning_amber_rounded,
                      label: ProfileScreen.reportRow,
                      onTap: () =>
                          context.pushNamed(AppRouteNames.reportProblem),
                    ),
                    _Row(
                      icon: Icons.list_alt_rounded,
                      label: ProfileScreen.myReportsRow,
                      pill: viewModel.reportsInReview > 0
                          ? '${viewModel.reportsInReview} in review'
                          : null,
                      onTap: () => context.pushNamed(AppRouteNames.myReports),
                    ),
                    _Row(
                      icon: Icons.chat_bubble_outline_rounded,
                      label: ProfileScreen.feedbackRow,
                      onTap: () =>
                          context.pushNamed(AppRouteNames.sendFeedback),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.s24),
                const _Heading(ProfileScreen.accountHeading),
                const SizedBox(height: AppSpacing.s8),
                _Rows(
                  children: [
                    _Row(
                      icon: Icons.phonelink_erase_rounded,
                      label: ProfileScreen.signOutAllRow,
                      onTap: () => _confirmSignOut(
                        context,
                        title: ProfileScreen.signOutAllTitle,
                        body: ProfileScreen.signOutAllBody,
                        confirm: ProfileScreen.signOutAllConfirm,
                        run: viewModel.signOutAllDevices.execute,
                      ),
                    ),
                    _Row(
                      icon: Icons.logout_rounded,
                      label: ProfileScreen.logOutRow,
                      onTap: () => _confirmSignOut(
                        context,
                        title: ProfileScreen.logOutTitle,
                        body: ProfileScreen.logOutBody,
                        confirm: ProfileScreen.logOutConfirm,
                        run: viewModel.signOut.execute,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Teal band with paw marks and the coral circle (prototype 11), or the
/// owner's cover photo (B5) under a dark shade so the white title and bell
/// stay readable.
class _HeaderBand extends StatelessWidget {
  const _HeaderBand({required this.cover, required this.version});

  final File? cover;
  final int version;

  @override
  Widget build(BuildContext context) {
    final File? photo = cover;
    if (photo != null) {
      return ExcludeSemantics(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.file(
              photo,
              key: ValueKey('cover-$version'),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const _PlainBand(),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99000000), Color(0x33000000)],
                ),
              ),
            ),
          ],
        ),
      );
    }
    return const _PlainBand();
  }
}

class _PlainBand extends StatelessWidget {
  const _PlainBand();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.teal, AppColors.teal900],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            right: -30,
            top: -40,
            child: Container(
              width: 170,
              height: 170,
              decoration: const BoxDecoration(
                color: AppColors.coral,
                shape: BoxShape.circle,
              ),
            ),
          ),
          for (final (double x, double y, double size) in const [
            (36.0, 92.0, 34.0),
            (92.0, 60.0, 24.0),
            (150.0, 150.0, 30.0),
            (280.0, 96.0, 36.0),
          ])
            Positioned(
              left: x,
              top: y,
              child: Icon(
                Icons.pets,
                size: size,
                color: AppColors.white.withValues(alpha: 0.10),
              ),
            ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.unread});

  final bool unread;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              ProfileScreen.title,
              style: AppTextStyles.headline.copyWith(color: AppColors.white),
            ),
          ),
        ),
        const BuddyHelpButton(screen: HelpScreen.profile, onDark: true),
        const SizedBox(width: 4),
        Semantics(
          button: true,
          label: unread ? 'Notifications, unread' : 'Notifications',
          onTap: () => context.pushNamed(AppRouteNames.notifications),
          excludeSemantics: true,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Material(
                color: AppColors.white.withValues(alpha: 0.16),
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.pushNamed(AppRouteNames.notifications),
                  child: const SizedBox.square(
                    dimension: AppSpacing.roundButton,
                    child: Icon(
                      Icons.notifications_none_rounded,
                      color: AppColors.white,
                    ),
                  ),
                ),
              ),
              if (unread)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: AppColors.coral,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.viewModel, required this.onEdit});

  final ProfileViewModel viewModel;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final File? photo = viewModel.photo;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s24,
        AppSpacing.s16,
        AppSpacing.s16,
      ),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadius.cardLarge),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          SizedBox.square(
            dimension: 104,
            child: ClipOval(
              child: photo == null
                  ? Container(
                      color: AppColors.veryLightTeal,
                      child: const Icon(
                        Icons.person,
                        size: 56,
                        color: AppColors.teal,
                      ),
                    )
                  : Image.file(
                      photo,
                      key: ValueKey('photo-${viewModel.photosVersion}'),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: AppColors.veryLightTeal,
                        child: Icon(
                          Icons.person,
                          size: 56,
                          color: AppColors.teal,
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: AppSpacing.s16),
          if (viewModel.loading)
            Semantics(
              label: 'Loading your profile',
              child: const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            )
          else
            Text(
              viewModel.name,
              textAlign: TextAlign.center,
              style: AppTextStyles.headline,
            ),
          const SizedBox(height: 4),
          Text(
            viewModel.subtitle,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
          ),
          const SizedBox(height: AppSpacing.s16),
          OutlinedButton.icon(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text(ProfileScreen.editLabel),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.teal700,
              side: const BorderSide(color: AppColors.teal),
              shape: const StadiumBorder(),
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              textStyle: AppTextStyles.button.copyWith(fontSize: 15),
            ),
          ),
          const SizedBox(height: AppSpacing.s16),
          const Divider(height: 1, color: AppColors.divider),
          const SizedBox(height: AppSpacing.s16),
          Row(
            children: [
              _Stat(
                value: viewModel.upToDateLabel,
                label: ProfileScreen.upToDateLabel,
              ),
              const _StatDivider(),
              _Stat(
                value: '${viewModel.tasksDone}',
                label: ProfileScreen.tasksDoneLabel,
              ),
              const _StatDivider(),
              _Stat(
                value: '${viewModel.petCount}',
                label: ProfileScreen.petsLabel,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        label: '$label, $value',
        excludeSemantics: true,
        child: Column(
          children: [
            Text(value, style: AppTextStyles.title),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(color: AppColors.gray),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 36, color: AppColors.divider);
}

class _VerifyCard extends StatelessWidget {
  const _VerifyCard({required this.viewModel});

  final ProfileViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final String status = viewModel.resendStatus;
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
                Text(
                  ProfileScreen.verifyText,
                  style: AppTextStyles.bodySmall.copyWith(color: AppColors.ink),
                ),
                Transform.translate(
                  offset: const Offset(-AppSpacing.s8, 0),
                  child: TextLink(
                    label: ProfileScreen.resendLabel,
                    onPressed: viewModel.resendSecondsLeft > 0
                        ? null
                        : viewModel.resendVerification.execute,
                  ),
                ),
                if (status.isNotEmpty)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      status,
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.gray,
                      ),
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

class _Rows extends StatelessWidget {
  const _Rows({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppRadius.cardMedium),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 1,
                indent: AppSpacing.s48,
                color: AppColors.divider,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.onTap,
    this.value,
    this.pill,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? value;
  final String? pill;

  @override
  Widget build(BuildContext context) {
    final String? trailing = value ?? pill;
    final bool isPill = value == null && pill != null;
    return Semantics(
      button: true,
      label: trailing == null ? label : '$label, $trailing',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            children: [
              const SizedBox(width: AppSpacing.s16),
              Icon(icon, size: 22, color: AppColors.teal),
              const SizedBox(width: AppSpacing.s16),
              Expanded(
                child: Text(
                  label,
                  style: AppTextStyles.body.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (trailing != null)
                Container(
                  padding: isPill
                      ? const EdgeInsets.symmetric(horizontal: 10, vertical: 4)
                      : EdgeInsets.zero,
                  decoration: isPill
                      ? BoxDecoration(
                          color: AppColors.lightCoral,
                          borderRadius: BorderRadius.circular(999),
                        )
                      : null,
                  child: Text(
                    trailing,
                    style: AppTextStyles.bodySmall.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.amber,
                    ),
                  ),
                ),
              const SizedBox(width: AppSpacing.s8),
              const Icon(Icons.chevron_right_rounded, color: AppColors.gray),
              const SizedBox(width: AppSpacing.s8),
            ],
          ),
        ),
      ),
    );
  }
}
