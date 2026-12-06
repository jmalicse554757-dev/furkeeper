import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/buddy/buddy_playground_viewmodel.dart';

/// Read-only answers and links supplied by the Playground ViewModel.
class BuddyQuickAnswersSheet extends StatelessWidget {
  const BuddyQuickAnswersSheet({
    super.key,
    required this.title,
    required this.answers,
    required this.onOpenAnswer,
  });

  final String title;
  final List<QuickAnswer> answers;
  final ValueChanged<QuickAnswer> onOpenAnswer;

  @override
  Widget build(BuildContext context) {
    final double height = MediaQuery.sizeOf(context).height * 0.72;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter,
            AppSpacing.s16,
            AppSpacing.gutter,
            AppSpacing.s16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: AppTextStyles.title),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  key: const Key('buddyQuickAnswersList'),
                  itemCount: answers.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: AppSpacing.s8),
                  itemBuilder: (context, index) => _QuickAnswerRow(
                    answer: answers[index],
                    onTap: answers[index].routeName == null
                        ? null
                        : () => onOpenAnswer(answers[index]),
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

class _QuickAnswerRow extends StatelessWidget {
  const _QuickAnswerRow({required this.answer, required this.onTap});

  final QuickAnswer answer;
  final VoidCallback? onTap;

  String? _suggestionLabel() {
    if (!answer.suggested) return null;
    for (final String part in answer.subtitle.split(' · ')) {
      if (part.toLowerCase() == 'suggested') return part;
    }
    return null;
  }

  String _subtitleWithoutSuggestion() {
    if (!answer.suggested) return answer.subtitle;
    return answer.subtitle
        .split(' · ')
        .where((String part) => part.toLowerCase() != 'suggested')
        .join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final String? suggestionLabel = _suggestionLabel();
    return Semantics(
      button: onTap != null,
      label: '${answer.title}. ${answer.subtitle}',
      onTap: onTap,
      child: ExcludeSemantics(
        child: Material(
          color: answer.lawRequired ? const Color(0xFFFFF7ED) : AppColors.white,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            key: Key('quickAnswer-${answer.kind.name}-${answer.title}'),
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.s16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: answer.lawRequired
                      ? AppColors.red.withValues(alpha: 0.55)
                      : AppColors.divider,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (answer.lawRequired) ...[
                    const Icon(
                      Icons.gavel_rounded,
                      key: Key('quickAnswerRequiredByLaw'),
                      color: AppColors.red,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpacing.s8),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          answer.title,
                          style: AppTextStyles.body.copyWith(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (suggestionLabel case final String label) ...[
                          const SizedBox(height: 4),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.veryLightTeal,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.s8,
                                vertical: 4,
                              ),
                              child: Text(
                                label,
                                style: AppTextStyles.caption.copyWith(
                                  color: AppColors.teal700,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          _subtitleWithoutSuggestion(),
                          style: AppTextStyles.bodySmall.copyWith(
                            color: AppColors.gray,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onTap != null)
                    const Padding(
                      padding: EdgeInsets.only(left: AppSpacing.s8),
                      child: Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 16,
                        color: AppColors.teal700,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
