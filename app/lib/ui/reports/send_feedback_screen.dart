import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/user_feedback.dart';
import 'package:furkeeper/data/repositories/feedback/feedback_repository.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/form_widgets.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/reports/report_view_models.dart';
import 'package:furkeeper/ui/reports/report_widgets.dart';
import 'package:furkeeper/utils/buddy_mood.dart';
import 'package:furkeeper/utils/text_limits.dart';

class SendFeedbackScreen extends StatelessWidget {
  const SendFeedbackScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) =>
        SendFeedbackViewModel(context.read<FeedbackRepository>()),
    child: const _SendFeedbackBody(),
  );
}

class _SendFeedbackBody extends StatelessWidget {
  const _SendFeedbackBody();

  static const List<(FeedbackLike, String)> _likes = [
    (FeedbackLike.reminders, 'Reminders'),
    (FeedbackLike.vetMap, 'Vet map'),
    (FeedbackLike.buddies, 'Buddies'),
    (FeedbackLike.sharePdf, 'Share PDF'),
    (FeedbackLike.cleanDesign, 'Clean design'),
  ];
  static const List<(String, String, BuddyState, bool)> _faces = [
    ('Bad', '1', BuddyState.idle, true),
    ('Not great', '2', BuddyState.remind, false),
    ('Okay', '3', BuddyState.idle, false),
    ('Good', '4', BuddyState.party, false),
    ('Love it', '5', BuddyState.party, false),
  ];

  @override
  Widget build(BuildContext context) => Consumer<SendFeedbackViewModel>(
    builder: (context, vm, _) => ReportScaffold(
      title: 'Send feedback',
      child: Column(
        children: [
          Expanded(
            child: ListView(
              key: const ValueKey('feedback-content'),
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
              children: [
                Text(
                  'Help us make FurKeeper better',
                  style: AppTextStyles.title,
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const BuddyImage(height: 100),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.veryLightTeal,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Text(
                          'Hi! How was FurKeeper for you? Pick a face.',
                          style: AppTextStyles.bodySmall,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const ReportSectionLabel('HOW DO YOU LIKE FURKEEPER?'),
                Row(
                  children: [
                    for (int i = 0; i < _faces.length; i++)
                      Expanded(
                        child: _FaceCard(
                          key: ValueKey('feedback-rating-${i + 1}'),
                          rating: i + 1,
                          label: _faces[i].$1,
                          state: _faces[i].$3,
                          worried: _faces[i].$4,
                          selected: vm.rating == i + 1,
                          onTap: () => vm.chooseRating(i + 1),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                const ReportSectionLabel('WHAT DO YOU LIKE MOST?'),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final (FeedbackLike, String) like in _likes)
                      ToggleChip(
                        label: like.$2,
                        selected: vm.likes.contains(like.$1),
                        onChanged: (_) => vm.toggleLike(like.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                const ReportSectionLabel('ANYTHING ELSE?'),
                TextField(
                  key: const ValueKey('feedback-text'),
                  minLines: 3,
                  maxLines: 6,
                  inputFormatters: const [
                    Utf16LengthLimitingFormatter(feedbackTextLimit),
                  ],
                  onChanged: vm.changeText,
                  textCapitalization: TextCapitalization.sentences,
                  style: AppTextStyles.body,
                  decoration: InputDecoration(
                    hintText: 'Share anything else…',
                    filled: true,
                    fillColor: AppColors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Semantics(
                  label: 'You can email me about this',
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'You can email me about this',
                      style: AppTextStyles.bodySmall,
                    ),
                    value: vm.canEmail,
                    onChanged: vm.setCanEmail,
                    activeThumbColor: AppColors.teal700,
                    minTileHeight: 48,
                  ),
                ),
                if (vm.error != null) ...[
                  const SizedBox(height: 12),
                  ReportMessage(vm.error!.message, error: true),
                ],
                if (vm.sent != null) ...[
                  const SizedBox(height: 12),
                  ReportMessage(
                    vm.sent!.pendingSync
                        ? 'Saved on this phone. We’ll send it when you’re back online.'
                        : 'Thanks for helping us improve FurKeeper!',
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: PrimaryButton(
              label: 'Send feedback',
              busy: vm.busy,
              onPressed: vm.canSend
                  ? () async {
                      await vm.send();
                      if (!context.mounted) return;
                      if (vm.sent case final sent?) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              sent.pendingSync
                                  ? 'Saved on this phone. We’ll send it when you’re back online.'
                                  : 'Thanks for helping us improve FurKeeper!',
                            ),
                          ),
                        );
                        if (GoRouter.of(context).canPop()) {
                          context.pop();
                        } else {
                          context.go(AppPaths.home);
                        }
                      }
                    }
                  : null,
            ),
          ),
        ],
      ),
    ),
  );
}

class _FaceCard extends StatelessWidget {
  const _FaceCard({
    super.key,
    required this.rating,
    required this.label,
    required this.state,
    required this.worried,
    required this.selected,
    required this.onTap,
  });
  final int rating;
  final String label;
  final BuddyState state;
  final bool worried;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    inMutuallyExclusiveGroup: true,
    label: '$rating out of 5, $label',
    onTap: onTap,
    excludeSemantics: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 92),
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        decoration: BoxDecoration(
          color: selected ? AppColors.veryLightTeal : AppColors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.teal700 : AppColors.divider,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            BuddyImage(height: 42, state: state, worried: worried),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(
                fontSize: 10,
                color: AppColors.ink,
              ),
            ),
            if (rating == 5)
              const Icon(Icons.favorite, size: 12, color: AppColors.coral),
          ],
        ),
      ),
    ),
  );
}
