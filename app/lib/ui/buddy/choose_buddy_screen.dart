import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/buddy/choose_buddy_viewmodel.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// Choose your Buddy (screen 20, prototype v2): the 5 Buddies or None
/// (BR-27). Selecting saves `settings.buddy`.
/// How much bigger than normal the phone's text is (1 at 100 %, up to 2).
double _textGrowth(BuildContext context) =>
    (MediaQuery.textScalerOf(context).scale(100) / 100).clamp(1.0, 2.0);

class ChooseBuddyScreen extends StatelessWidget {
  const ChooseBuddyScreen({super.key});

  static const String title = 'Your Buddy';
  static const String subtitle = 'Guides you, reminds you, and cheers you on.';
  static const String tipsLabel = 'Tips for new users';
  static const String voiceLabel = 'Buddy speaks my reminders';
  static const String voiceHint =
      'When you open a reminder. Offline voice only; quiet in quiet hours, '
      'on silent and in Do Not Disturb.';
  static const String playgroundLabel = 'See what your Buddy can do';

  @override
  Widget build(BuildContext context) {
    final ChooseBuddyViewModel vm = context.watch<ChooseBuddyViewModel>();
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter,
            AppSpacing.s24,
            AppSpacing.gutter,
            AppSpacing.s32,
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
                          title,
                          style: AppTextStyles.display.copyWith(fontSize: 28),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.gray,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.s24),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              // Taller cards with bigger text, so name + line always fit
              // (AUDIT M2); unchanged at 100 %.
              childAspectRatio: 0.8 / _textGrowth(context),
              children: [
                for (final BuddyProfile b in BuddyProfile.all)
                  _BuddyCard(
                    key: Key('buddyCard_${b.id}'),
                    name: b.name,
                    line: b.cardLine,
                    art: BuddyImage(height: 62, brand: true, buddy: b.id),
                    selected: vm.selected == b.id,
                    onTap: () => vm.choose.execute(b.id),
                  ),
                _BuddyCard(
                  key: const Key('buddyCard_none'),
                  name: 'None',
                  line: 'Just the essentials',
                  art: const Icon(
                    Icons.block_rounded,
                    size: 48,
                    color: AppColors.gray,
                  ),
                  selected: vm.selected == BuddyChoice.none,
                  onTap: () => vm.choose.execute(BuddyChoice.none),
                ),
              ],
            ),
            if (vm.errorText case final String error) ...[
              const SizedBox(height: AppSpacing.s16),
              Text(
                error,
                style: AppTextStyles.bodySmall.copyWith(color: AppColors.red),
              ),
            ],
            const SizedBox(height: AppSpacing.s24),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tipsLabel, style: AppTextStyles.title),
              value: vm.tipsOn,
              onChanged: vm.setTipsOn,
            ),
            if (vm.showVoiceSwitch)
              SwitchListTile(
                key: const Key('buddyVoiceSwitch'),
                contentPadding: EdgeInsets.zero,
                title: Text(voiceLabel, style: AppTextStyles.title),
                subtitle: Text(
                  voiceHint,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.gray,
                  ),
                ),
                value: vm.voiceOn,
                onChanged: vm.setVoiceOn,
              ),
            const Divider(color: AppColors.divider),
            const SizedBox(height: AppSpacing.s16),
            Material(
              color: AppColors.buttonGray,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => context.pushNamed(AppRouteNames.buddyPlayground),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Center(
                    child: Text(
                      playgroundLabel,
                      style: AppTextStyles.title.copyWith(
                        color: AppColors.teal700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One Buddy card. No [onTap] = not selectable.
class _BuddyCard extends StatelessWidget {
  const _BuddyCard({
    super.key,
    required this.name,
    required this.line,
    required this.art,
    this.selected = false,
    this.onTap,
  });

  final String name;
  final String line;
  final Widget art;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onTap != null;
    return Semantics(
      button: enabled,
      selected: selected,
      inMutuallyExclusiveGroup: enabled,
      enabled: enabled,
      label: '$name. $line',
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? AppColors.veryLightTeal : AppColors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: selected ? AppColors.teal700 : AppColors.divider,
            width: selected ? 2.5 : 1.5,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(height: 64, child: Center(child: art)),
                    const SizedBox(height: 8),
                    Text(
                      name,
                      style: AppTextStyles.title.copyWith(
                        color: enabled ? AppColors.ink : AppColors.gray,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      line,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.gray,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                const Positioned(
                  top: 10,
                  right: 10,
                  child: CircleAvatar(
                    radius: 13,
                    backgroundColor: AppColors.teal700,
                    child: Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: AppColors.white,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
