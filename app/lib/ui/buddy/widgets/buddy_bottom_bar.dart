import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';

/// The Playground's three shortcuts. Navigation is supplied by the caller.
class BuddyBottomBar extends StatelessWidget {
  const BuddyBottomBar({
    super.key,
    required this.addRecordLabel,
    required this.quickAnswersLabel,
    required this.reportProblemLabel,
    required this.onAddRecord,
    required this.onQuickAnswers,
    required this.onReportProblem,
  });

  final String addRecordLabel;
  final String quickAnswersLabel;
  final String reportProblemLabel;
  final VoidCallback onAddRecord;
  final VoidCallback onQuickAnswers;
  final VoidCallback onReportProblem;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('buddyBottomBar'),
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(22),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14111827),
          blurRadius: 16,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: Row(
      children: [
        Expanded(
          child: _ShortcutButton(
            label: addRecordLabel,
            icon: Icons.add,
            onPressed: onAddRecord,
          ),
        ),
        Expanded(
          child: _ShortcutButton(
            label: quickAnswersLabel,
            icon: Icons.help_outline,
            onPressed: onQuickAnswers,
          ),
        ),
        Expanded(
          child: _ShortcutButton(
            label: reportProblemLabel,
            icon: Icons.outlined_flag,
            onPressed: onReportProblem,
          ),
        ),
      ],
    ),
  );
}

class _ShortcutButton extends StatelessWidget {
  const _ShortcutButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    onTap: onPressed,
    child: ExcludeSemantics(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('buddyShortcut-${label.toLowerCase().replaceAll(' ', '-')}'),
          onTap: onPressed,
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            height: 48,
            child: Center(child: Icon(icon, size: 20, color: AppColors.ink)),
          ),
        ),
      ),
    ),
  );
}
