import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/report.dart';

class ReportCard extends StatelessWidget {
  const ReportCard({super.key, required this.report, required this.expanded});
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
        if (expanded) ...[
          const Divider(height: 24),
          ReportTimeline(report: report),
        ],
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

class ReportTimeline extends StatelessWidget {
  const ReportTimeline({super.key, required this.report});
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
                  items[i].$2 == null
                      ? Icons.circle_outlined
                      : Icons.check_circle,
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
                      if (items[i].$2 != null && items[i].$1 != 'Sent')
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
