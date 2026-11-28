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
import 'package:furkeeper/ui/reports/report_view_models.dart';
import 'package:furkeeper/ui/reports/report_widgets.dart';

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
          _ReportCard(report: reports[i], expanded: i == 0),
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

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report, required this.expanded});
  final Report report;
  final bool expanded;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.divider),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${report.ref ?? 'Reference pending'} · ${_date(report.createdAt)}',
                style: AppTextStyles.bodySmall.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _StatusPill(report.status),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          report.text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.bodySmall,
        ),
        if (expanded) ...[const Divider(height: 24), _Timeline(report: report)],
      ],
    ),
  );

  String _date(DateTime? value) {
    if (value == null) return 'Date pending';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[value.month - 1]} ${value.day}';
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.status);
  final ReportStatus status;
  @override
  Widget build(BuildContext context) {
    final Color color = switch (status) {
      ReportStatus.inReview => AppColors.amber,
      ReportStatus.fixed => AppColors.teal700,
      _ => AppColors.gray,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: AppTextStyles.caption.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.report});
  final Report report;
  @override
  Widget build(BuildContext context) {
    final items = <(String, DateTime?)>[
      ('Sent', report.createdAt),
      for (final entry in report.history) (entry.status.label, entry.at),
    ];
    final bool terminal =
        report.status == ReportStatus.fixed ||
        report.status == ReportStatus.couldNotReproduce ||
        report.status == ReportStatus.closed;
    if (!terminal) items.add(('Fixed — We’ll tell you when it’s fixed.', null));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  i == 0 ? Icons.check_circle : Icons.circle_outlined,
                  size: 18,
                  color: i == items.length - 1 && !terminal
                      ? AppColors.gray
                      : AppColors.teal700,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        items[i].$1 == 'Sent' && items[i].$2 != null
                            ? 'Sent · ${_sentDate(items[i].$2!)}'
                            : items[i].$1,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: i == items.length - 1 && !terminal
                              ? AppColors.gray
                              : AppColors.ink,
                        ),
                      ),
                      if (items[i].$2 != null)
                        Text(
                          _timelineDate(items[i].$2!),
                          style: AppTextStyles.caption,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  String _timelineDate(DateTime value) => _shortDate(value);

  String _sentDate(DateTime value) => '${_shortDate(value)}, ${_time(value)}';

  String _shortDate(DateTime value) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[value.month - 1]} ${value.day}';
  }

  String _time(DateTime value) {
    final int hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    final String minute = value.minute.toString().padLeft(2, '0');
    return '$hour:$minute ${value.hour < 12 ? 'AM' : 'PM'}';
  }
}
