import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/utils/care_status.dart';

/// The icon of a record type (decoration; the text says the type).
IconData recordTypeIcon(RecordType type) => switch (type) {
  RecordType.vaccine => Icons.vaccines_outlined,
  RecordType.deworming => Icons.medication_outlined,
  RecordType.fleaTick => Icons.pest_control_outlined,
  RecordType.heartworm => Icons.favorite_outline_rounded,
  RecordType.medication => Icons.medication_liquid_outlined,
  RecordType.vetVisit => Icons.local_hospital_outlined,
  RecordType.weight => Icons.monitor_weight_outlined,
};

/// A rounded tile with the type icon (status card, record rows).
class RecordTypeTile extends StatelessWidget {
  const RecordTypeTile({
    super.key,
    required this.type,
    this.size = 48,
    this.color = const Color(0xFFCCFBF1),
  });

  final RecordType type;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(
          recordTypeIcon(type),
          color: AppColors.teal700,
          size: size * 0.5,
        ),
      ),
    );
  }
}

/// Text and colors of a BR-13 status.
({String label, Color color, Color tint}) statusStyle(CareStatus status) =>
    switch (status) {
      CareStatus.overdue => (
        label: 'Overdue',
        color: AppColors.red,
        tint: AppColors.lightCoral,
      ),
      CareStatus.dueSoon => (
        label: 'Due soon',
        color: AppColors.amber,
        tint: const Color(0xFFFFFBEB),
      ),
      CareStatus.upcoming => (
        label: 'Up to date',
        color: AppColors.teal700,
        tint: AppColors.veryLightTeal,
      ),
      CareStatus.done => (
        label: 'Done',
        color: AppColors.teal700,
        tint: AppColors.veryLightTeal,
      ),
    };

/// A small status pill ("Overdue" red, "Due soon" amber, "Up to date" /
/// "Done" teal), for record rows.
class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key, this.text});

  final CareStatus status;

  /// Overrides the label (e.g. "Due Fri").
  final String? text;

  @override
  Widget build(BuildContext context) {
    final style = statusStyle(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: style.tint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text ?? style.label,
        style: AppTextStyles.caption.copyWith(
          color: style.color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
