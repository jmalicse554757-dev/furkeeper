import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/reports/report_problem_viewmodel.dart';
import 'package:furkeeper/ui/reports/widgets/report_widgets.dart';
import 'package:furkeeper/utils/text_limits.dart';
import 'package:furkeeper/utils/buddy_mood.dart';

/// `extra` for /report-problem: open it with a category already picked
/// (e.g. the Vet map's "missing clinic / map problem" → clinicInfo). Wrong
/// details on one clinic use the clinic's own flag sheet (BR-24) instead.
class ReportProblemArgs {
  const ReportProblemArgs({this.category});
  final ReportCategory? category;
}

class ReportProblemScreen extends StatelessWidget {
  /// P1: names the user's Buddy; "None" → neutral words.
  static String tellText(String? buddy) => BuddyChoice.words(
    buddy,
    (n) => 'Tell $n what happened. $n will pass it to the team right away.',
    none: "Tell us what happened. We'll pass it to the team right away.",
  );

  const ReportProblemScreen({super.key, this.initialCategory});
  final ReportCategory? initialCategory;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => ReportProblemViewModel(
      repository: context.read<ReportRepository>(),
      category: initialCategory,
    ),
    child: const _ReportProblemBody(),
  );
}

class _ReportProblemBody extends StatelessWidget {
  const _ReportProblemBody();

  static const List<(ReportCategory, String)> _categories = [
    (ReportCategory.crash, 'App crashed'),
    (ReportCategory.reminders, 'Reminder'),
    (ReportCategory.wrongData, 'Wrong data'),
    (ReportCategory.clinicInfo, 'Clinic info'),
    (ReportCategory.login, 'Account'),
    (ReportCategory.other, 'Other'),
  ];

  @override
  Widget build(BuildContext context) => Consumer<ReportProblemViewModel>(
    builder: (context, vm, _) => ReportScaffold(
      title: 'Report a problem',
      accent: AppColors.red,
      headerColor: const Color(0xFFFFF1F2),
      child: Column(
        children: [
          Expanded(
            child: ListView(
              key: const ValueKey('report-content'),
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const BuddyImage(height: 112, worried: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x12000000),
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '⚠ Something went wrong?',
                              style: AppTextStyles.title,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              ReportProblemScreen.tellText(
                                BuddyScope.of(context),
                              ),
                              style: AppTextStyles.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const ReportSectionLabel('WHAT KIND OF PROBLEM?'),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final (ReportCategory, String) choice in _categories)
                      ReportChoiceChip(
                        label: choice.$2,
                        selected: vm.category == choice.$1,
                        selectedColor: AppColors.red,
                        onTap: () => vm.chooseCategory(choice.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                const ReportSectionLabel('WHAT HAPPENED?'),
                TextField(
                  key: const ValueKey('report-text'),
                  minLines: 5,
                  maxLines: 8,
                  maxLength: null,
                  inputFormatters: const [
                    Utf16LengthLimitingFormatter(reportTextLimit),
                  ],
                  onChanged: vm.changeText,
                  textCapitalization: TextCapitalization.sentences,
                  style: AppTextStyles.body,
                  decoration: InputDecoration(
                    hintText: 'Tell us what happened…',
                    alignLabelWithHint: true,
                    filled: true,
                    fillColor: AppColors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.divider),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.divider),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AppColors.red,
                        width: 2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'We attach only the app version, Android version and phone model.',
                  style: AppTextStyles.caption,
                ),
                if (vm.error != null) ...[
                  const SizedBox(height: 16),
                  ReportMessage(vm.error!.message, error: true),
                ],
                const SizedBox(height: 22),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
            child: PrimaryButton(
              label: 'Send report',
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
                                  : 'Report sent. Your reference number comes soon.',
                            ),
                          ),
                        );
                        context.pushReplacement(AppPaths.myReports);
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
