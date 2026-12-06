import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/buddy/buddy_playground_viewmodel.dart';
import 'package:furkeeper/ui/buddy/buddy_quick_answers_sheet.dart';
import 'package:furkeeper/ui/buddy/widgets/buddy_action_picker.dart';
import 'package:furkeeper/ui/buddy/widgets/buddy_bottom_bar.dart';
import 'package:furkeeper/ui/buddy/widgets/buddy_help_tour.dart';
import 'package:furkeeper/ui/buddy/widgets/buddy_picker.dart';
import 'package:furkeeper/ui/buddy/widgets/buddy_speech_bubble.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// What your Buddy does (screen 21): preview actions and your Buddy's words.
class BuddyPlaygroundScreen extends StatefulWidget {
  const BuddyPlaygroundScreen({super.key});

  static const String title = 'What your Buddy does';
  static const String subtitle = 'Your pet care assistant, and a pet too.';
  static const String addRecordLabel = 'Add record';
  static const String quickAnswersLabel = 'Quick answers';
  static const String reportProblemLabel = 'Report a problem';

  /// Shown when the saved choice is None. Previewing here does not save it.
  static const String noneText =
      'You chose no Buddy. Pick one on the last screen to see it here.';

  static String hint(String name) =>
      'Tip: tap $name to pet it. The state follows your pets: it reminds '
      'when something is due, celebrates when you finish, and sleeps in '
      'quiet hours.';

  static String petLabel(String name) => 'Pet $name';

  @override
  State<BuddyPlaygroundScreen> createState() => _BuddyPlaygroundScreenState();
}

class _BuddyPlaygroundScreenState extends State<BuddyPlaygroundScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncReduceMotion();
  }

  void _syncReduceMotion() {
    final BuddyPlaygroundViewModel vm = context
        .read<BuddyPlaygroundViewModel>();
    final bool reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (vm.reduceMotion == reduceMotion) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final BuddyPlaygroundViewModel current = context
          .read<BuddyPlaygroundViewModel>();
      if (current.reduceMotion != reduceMotion) {
        current.reduceMotion = reduceMotion;
      }
    });
  }

  Future<void> _showQuickAnswers(BuddyPlaygroundViewModel vm) async {
    final QuickAnswer? answer = await showModalBottomSheet<QuickAnswer>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext sheetContext) => BuddyQuickAnswersSheet(
        title: BuddyPlaygroundScreen.quickAnswersLabel,
        answers: vm.quickAnswers,
        onOpenAnswer: (QuickAnswer selected) =>
            Navigator.of(sheetContext).pop(selected),
      ),
    );
    if (!mounted || answer?.routeName == null) return;
    await context.pushNamed(answer!.routeName!);
  }

  BuddyState _artState(BuddyPlaygroundViewModel vm) {
    if (vm.action == BuddyAction.hello || vm.action == BuddyAction.walk) {
      return vm.mood;
    }
    return switch (vm.face) {
      BuddyFace.happy =>
        vm.action == BuddyAction.party ? BuddyState.party : BuddyState.idle,
      BuddyFace.normal =>
        vm.action == BuddyAction.remind ? BuddyState.remind : BuddyState.idle,
      BuddyFace.worried => BuddyState.remind,
      BuddyFace.sleepy => BuddyState.sleep,
    };
  }

  void _pet(BuddyPlaygroundViewModel vm) {
    vm.petBuddy();
    final bool still =
        !BuddyImage.motion ||
        vm.reduceMotion ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (!still) _hop.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final BuddyPlaygroundViewModel vm = context
        .watch<BuddyPlaygroundViewModel>();
    final double contentWidth =
        MediaQuery.sizeOf(context).width - AppSpacing.gutter * 2;
    final int ringIndex = vm.tourStep.clamp(0, 2).toInt();
    final double ringLeft = contentWidth * (ringIndex + 0.5) / 3 - 24;

    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter,
            AppSpacing.s24,
            AppSpacing.gutter,
            AppSpacing.s24,
          ),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RoundBackButton(onPressed: () => context.pop()),
                const SizedBox(width: AppSpacing.s16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          BuddyPlaygroundScreen.title,
                          style: AppTextStyles.display.copyWith(fontSize: 28),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        BuddyPlaygroundScreen.subtitle,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.gray,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),
            _stage(vm),
            if (vm.userChoseNone) ...[
              const SizedBox(height: AppSpacing.s8),
              Text(
                BuddyPlaygroundScreen.noneText,
                style: AppTextStyles.caption.copyWith(color: AppColors.gray),
              ),
            ],
            if (vm.showDemoNotice) ...[
              const SizedBox(height: AppSpacing.s8),
              Container(
                key: const Key('buddyDemoNotice'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.veryLightTeal,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  BuddyPlaygroundViewModel.demoNotice,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.teal700,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.s16),
            BuddyPicker(
              buddies: BuddyProfile.all,
              selectedId: vm.buddy.id,
              onSelected: vm.previewBuddy,
            ),
            const SizedBox(height: AppSpacing.s16),
            BuddyActionPicker<BuddyAction>(
              actions: [
                for (final MapEntry<BuddyAction, String> entry
                    in BuddyPlaygroundViewModel.actionLabels.entries)
                  BuddyActionOption<BuddyAction>(
                    value: entry.key,
                    label: entry.value,
                  ),
              ],
              selected: vm.action,
              onSelected: vm.selectAction,
            ),
            const SizedBox(height: AppSpacing.s16),
            if (vm.action == BuddyAction.help)
              BuddyHelpTour(
                step: vm.tourStep,
                text: BuddyPlaygroundViewModel.tour[vm.tourStep],
                nextLabel: vm.ctaLabel!,
                skipLabel: vm.ctaLaterLabel!,
                gotItLabel: vm.ctaLabel!,
                ringLeft: ringLeft,
                onNext: vm.ctaMain,
                onSkip: vm.ctaLater,
                onGotIt: vm.ctaMain,
              )
            else ...[
              BuddySpeechBubble(text: vm.bubbleText),
              if (vm.hasCta) ...[
                const SizedBox(height: AppSpacing.s8),
                Row(
                  children: [
                    if (vm.ctaLaterLabel case final String laterLabel) ...[
                      Expanded(
                        child: TextButton(
                          onPressed: vm.ctaLater,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            foregroundColor: AppColors.teal700,
                            textStyle: AppTextStyles.body.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: Text(laterLabel),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.s8),
                    ],
                    Expanded(
                      child: PrimaryButton(
                        label: vm.ctaLabel!,
                        onPressed: vm.ctaMain,
                      ),
                    ),
                  ],
                ),
              ],
            ],
            if (vm.loading) ...[
              const SizedBox(height: 12),
              const Center(child: CircularProgressIndicator()),
            ],
            if (vm.error != null) ...[
              const SizedBox(height: 12),
              Container(
                key: const Key('buddyDataError'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.lightCoral,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      BuddyPlaygroundViewModel.errorText,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.red,
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: IconButton(
                        key: const Key('buddyDataRetry'),
                        tooltip: BuddyPlaygroundViewModel.errorText,
                        onPressed: vm.retry.running
                            ? null
                            : () => vm.retry.execute(),
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.s16),
            BuddyBottomBar(
              addRecordLabel: BuddyPlaygroundScreen.addRecordLabel,
              quickAnswersLabel: BuddyPlaygroundScreen.quickAnswersLabel,
              reportProblemLabel: BuddyPlaygroundScreen.reportProblemLabel,
              onAddRecord: () => context.pushNamed(AppRouteNames.addRecord),
              onQuickAnswers: () => _showQuickAnswers(vm),
              onReportProblem: () =>
                  context.pushNamed(AppRouteNames.reportProblem),
            ),
            const SizedBox(height: AppSpacing.s8),
            Text(
              BuddyPlaygroundScreen.hint(vm.name),
              style: AppTextStyles.caption.copyWith(color: AppColors.gray),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stage(BuddyPlaygroundViewModel vm) => Container(
    key: const Key('buddyPlaygroundStage'),
    padding: const EdgeInsets.all(AppSpacing.s16),
    decoration: BoxDecoration(
      color: AppColors.veryLightTeal,
      borderRadius: BorderRadius.circular(28),
    ),
    child: Column(
      children: [
        Semantics(
          container: true,
          button: true,
          label: BuddyPlaygroundScreen.petLabel(vm.name),
          onTap: () => _pet(vm),
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () => _pet(vm),
            child: SizedBox(
              height: 196,
              child: Center(
                child: AnimatedBuilder(
                  animation: _hop,
                  builder: (BuildContext context, Widget? child) =>
                      Transform.translate(
                        offset: Offset(
                          0,
                          -18 * (1 - (2 * _hop.value - 1).abs()),
                        ),
                        child: child,
                      ),
                  child: BuddyImage(
                    key: const Key('playgroundBuddy'),
                    height: 174,
                    state: _artState(vm),
                    worried: vm.face == BuddyFace.worried,
                    animated: !vm.reduceMotion,
                    buddy: vm.buddy.id,
                  ),
                ),
              ),
            ),
          ),
        ),
        Text(
          vm.name,
          style: AppTextStyles.title.copyWith(color: AppColors.ink),
        ),
        const SizedBox(height: AppSpacing.s8),
        Text(
          vm.sound,
          style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
        ),
      ],
    ),
  );
}
