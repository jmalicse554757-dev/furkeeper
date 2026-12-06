import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// What your Buddy does (screen 21, prototype v2): the user's Buddy's 4
/// states with their words. Tap it for a little hop (none with reduce
/// motion). P1c adds the other actions.
class BuddyPlaygroundScreen extends StatefulWidget {
  const BuddyPlaygroundScreen({super.key});

  static const String title = 'What your Buddy does';
  static const String subtitle = 'Your pet care assistant, and a pet too.';
  static String hint(String name) =>
      'Tip: tap $name to pet it. The state follows your pets: it reminds '
      'when something is due, celebrates when you finish, and sleeps in '
      'quiet hours.';

  /// The pet button's label for TalkBack (X5). The drawing itself is
  /// decoration, so without this the whole tap is invisible to a screen reader.
  static String petLabel(String name) => 'Pet $name';

  /// Shown instead of the words when the user chose "None".
  static const String noneText =
      'You chose no Buddy. Pick one on the last screen to see it here.';

  /// Chip labels, in order (prototype words).
  static const Map<BuddyState, String> labels = {
    BuddyState.idle: 'Say hi',
    BuddyState.remind: 'Reminder',
    BuddyState.party: 'Celebrate',
    BuddyState.sleep: 'Sleep',
  };

  @override
  State<BuddyPlaygroundScreen> createState() => _BuddyPlaygroundScreenState();
}

class _BuddyPlaygroundScreenState extends State<BuddyPlaygroundScreen>
    with SingleTickerProviderStateMixin {
  BuddyState _state = BuddyState.idle;

  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  void _pet() {
    final bool still =
        !BuddyImage.motion ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (!still) _hop.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final bool hidden = BuddyScope.hidden(context);
    final String name = BuddyChoice.nameOf(BuddyScope.of(context));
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
                          BuddyPlaygroundScreen.title,
                          style: AppTextStyles.display.copyWith(fontSize: 28),
                        ),
                      ),
                      const SizedBox(height: 2),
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
            const SizedBox(height: AppSpacing.s24),
            Container(
              padding: const EdgeInsets.all(AppSpacing.s16),
              decoration: BoxDecoration(
                color: AppColors.veryLightTeal,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(
                children: [
                  // The words are read out; the Buddy is decoration.
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.s16),
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: const [
                        BoxShadow(color: Color(0x14000000), blurRadius: 16),
                      ],
                    ),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        hidden
                            ? BuddyPlaygroundScreen.noneText
                            : BuddyMood.line(
                                _state,
                                buddy: BuddyScope.of(context),
                                settings: BuddyScope.settingsOf(context),
                              ),
                        style: AppTextStyles.title,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s24),
                  SizedBox(
                    height: 200,
                    child: Center(
                      child: Semantics(
                        container: true,
                        button: true,
                        label: BuddyPlaygroundScreen.petLabel(name),
                        onTap: _pet,
                        excludeSemantics: true,
                        child: GestureDetector(
                          onTap: _pet,
                          child: AnimatedBuilder(
                            animation: _hop,
                            builder: (context, child) => Transform.translate(
                              offset: Offset(
                                0,
                                -18 * (1 - (2 * _hop.value - 1).abs()),
                              ),
                              child: child,
                            ),
                            child: BuddyImage(
                              key: const Key('playgroundBuddy'),
                              height: 170,
                              state: _state,
                              animated: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.s24),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final MapEntry<BuddyState, String> e
                    in BuddyPlaygroundScreen.labels.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _state == e.key,
                    onSelected: (_) => setState(() => _state = e.key),
                    showCheckmark: false,
                    labelStyle: AppTextStyles.body.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                    selectedColor: AppColors.veryLightTeal,
                    backgroundColor: AppColors.white,
                    side: BorderSide(
                      color: _state == e.key
                          ? AppColors.teal700
                          : AppColors.divider,
                      width: 2,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.s16),
            Text(
              BuddyPlaygroundScreen.hint(name),
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
            ),
          ],
        ),
      ),
    );
  }
}
