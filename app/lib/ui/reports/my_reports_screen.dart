import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/data/repositories/report/report_repository.dart';
import 'package:furkeeper/ui/core/widgets/buddy_image.dart';
import 'package:furkeeper/ui/reports/my_reports_viewmodel.dart';
import 'package:furkeeper/ui/reports/widgets/report_card.dart';
import 'package:furkeeper/ui/reports/widgets/report_widgets.dart';

class MyReportsScreen extends StatelessWidget {
  const MyReportsScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (context) => MyReportsViewModel(context.read<ReportRepository>()),
    child: const _MyReportsBody(),
  );
}

class _MyReportsBody extends StatelessWidget {
  const _MyReportsBody();

  @override
  Widget build(BuildContext context) => Consumer<MyReportsViewModel>(
    builder: (context, vm, _) => ReportScaffold(
      title: 'My reports',
      circleBackground: true,
      child: switch (vm.state) {
        ReportsLoading() => const Center(child: CircularProgressIndicator()),
        ReportsFailed(:final error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BuddyImage(height: 120, worried: true),
                const SizedBox(height: 12),
                ReportMessage(error.error.message, error: true),
                const SizedBox(height: 12),
                TextButton(onPressed: vm.retry, child: const Text('Try again')),
              ],
            ),
          ),
        ),
        ReportsReady(:final reports) => _reports(context, reports),
      },
    ),
  );

  Widget _reports(BuildContext context, List<Report> reports) {
    if (reports.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 50),
          const BuddyImage(height: 150),
          const SizedBox(height: 16),
          Text(
            'No reports yet.',
            textAlign: TextAlign.center,
            style: AppTextStyles.title,
          ),
          const SizedBox(height: 28),
          _actions(context),
          const SizedBox(height: 20),
          const Text(
            'We reply within 3 working days. You’ll get a notification when the status changes.',
            style: AppTextStyles.caption,
            textAlign: TextAlign.center,
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        for (int i = 0; i < reports.length; i++) ...[
          ReportCard(report: reports[i], expanded: i == 0),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 12),
        const Text(
          'We reply within 3 working days. You’ll get a notification when the status changes.',
          style: AppTextStyles.caption,
        ),
        const SizedBox(height: 20),
        _actions(context),
      ],
    );
  }

  Widget _actions(BuildContext context) => Column(
    children: [
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: () => context.pushReplacement(AppPaths.reportProblem),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.teal700,
            minimumSize: const Size(44, 52),
          ),
          child: const Text('Report a new problem'),
        ),
      ),
      const SizedBox(height: AppSpacing.s8),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: () => context.pushReplacement(AppPaths.sendFeedback),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.gray,
            minimumSize: const Size(44, 52),
          ),
          child: const Text('Send feedback instead'),
        ),
      ),
    ],
  );
}
