import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_radius.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/profile/profile_viewmodel.dart';

/// \"8:00 AM\" for a time picker.
String _label(TimeOfDay time) {
  final int hour12 = time.hour % 12 == 0 ? 12 : time.hour % 12;
  return '$hour12:${time.minute.toString().padLeft(2, '0')} '
      '${time.hour < 12 ? 'AM' : 'PM'}';
}

/// "HH:MM" (24-hour, the Rules `isTime` form).
String _wire(TimeOfDay time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

TimeOfDay _parse(String hhmm) {
  final List<String> parts = hhmm.split(':');
  final int hour = int.tryParse(parts.first) ?? 8;
  final int minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return TimeOfDay(hour: hour, minute: minute);
}

/// Reminders row: the reminder time, and the quiet hours it already holds.
/// Null = cancelled.
Future<ReminderTimes?> showReminderTimesSheet(
  BuildContext context, {
  required String remindAt,
  required String quietFrom,
  required String quietTo,
}) {
  return showModalBottomSheet<ReminderTimes>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AppRadius.cardLarge),
      ),
    ),
    builder: (_) => ReminderTimesSheet(
      remindAt: remindAt,
      quietFrom: quietFrom,
      quietTo: quietTo,
    ),
  );
}

class ReminderTimesSheet extends StatefulWidget {
  const ReminderTimesSheet({
    super.key,
    required this.remindAt,
    required this.quietFrom,
    required this.quietTo,
  });

  static const String title = 'Reminders';
  static const String remindLabel = 'Reminder time';
  static const String quietFromLabel = 'Quiet hours from';
  static const String quietToLabel = 'Quiet hours to';
  static const String saveLabel = 'Save';

  final String remindAt;
  final String quietFrom;
  final String quietTo;

  @override
  State<ReminderTimesSheet> createState() => _ReminderTimesSheetState();
}

class _ReminderTimesSheetState extends State<ReminderTimesSheet> {
  late TimeOfDay _remind = _parse(widget.remindAt);
  late TimeOfDay _from = _parse(widget.quietFrom);
  late TimeOfDay _to = _parse(widget.quietTo);

  Future<void> _pick(TimeOfDay current, ValueChanged<TimeOfDay> set) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: current,
      helpText: ReminderTimesSheet.remindLabel,
    );
    if (picked != null) setState(() => set(picked));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.gutter,
          0,
          AppSpacing.gutter,
          AppSpacing.s24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                ReminderTimesSheet.title,
                style: AppTextStyles.headline,
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            _TimeRow(
              label: ReminderTimesSheet.remindLabel,
              value: _label(_remind),
              onTap: () => _pick(_remind, (t) => _remind = t),
            ),
            _TimeRow(
              label: ReminderTimesSheet.quietFromLabel,
              value: _label(_from),
              onTap: () => _pick(_from, (t) => _from = t),
            ),
            _TimeRow(
              label: ReminderTimesSheet.quietToLabel,
              value: _label(_to),
              onTap: () => _pick(_to, (t) => _to = t),
            ),
            const SizedBox(height: AppSpacing.s24),
            PrimaryButton(
              label: ReminderTimesSheet.saveLabel,
              onPressed: () => Navigator.of(context).pop((
                remindAt: _wire(_remind),
                quietFrom: _wire(_from),
                quietTo: _wire(_to),
              )),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$label, $value',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              Expanded(child: Text(label, style: AppTextStyles.body)),
              Text(
                value,
                style: AppTextStyles.body.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.teal700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
