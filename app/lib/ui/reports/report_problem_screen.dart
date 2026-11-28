import 'package:flutter/material.dart';

import 'package:furkeeper/data/models/report.dart';
import 'package:furkeeper/ui/core/widgets/placeholder_screen.dart';

/// `extra` for /report-problem: open it with a category already picked
/// (e.g. the Vet map's "missing clinic / map problem" → clinicInfo). Wrong
/// details on one clinic use the clinic's own flag sheet (BR-24) instead.
class ReportProblemArgs {
  const ReportProblemArgs({this.category});

  final ReportCategory? category;
}

/// Screen 12. Placeholder until Codex C8 builds it (M9 part 2).
class ReportProblemScreen extends StatelessWidget {
  const ReportProblemScreen({super.key, this.initialCategory});

  final ReportCategory? initialCategory;

  @override
  Widget build(BuildContext context) {
    return const PlaceholderScreen(number: 12, name: 'Report a problem');
  }
}
