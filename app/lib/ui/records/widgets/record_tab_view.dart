import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/ui/core/widgets/form_widgets.dart';
import 'package:furkeeper/ui/core/widgets/secondary_button.dart';
import 'package:furkeeper/ui/pets/pet_details_viewmodel.dart';
import 'package:furkeeper/ui/records/widgets/record_row.dart';
import 'package:furkeeper/ui/records/widgets/weight_chart.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/date_text.dart';
import 'package:furkeeper/utils/pet_summary.dart';

/// One record tab of Pet details (Care, Meds, Visits or Weight).
/// Care tab chips: All · Vaccines · Deworming. Single choice, 48 dp tap
/// areas, one line that scrolls sideways at big text sizes.
class CareFilterChips extends StatelessWidget {
  const CareFilterChips({super.key, required this.vm});

  final PetDetailsViewModel vm;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ChoicePills<CareFilter>(
        options: CareFilter.values,
        labelOf: (f) => f.label,
        selected: vm.careFilter,
        onSelected: vm.setCareFilter,
      ),
    );
  }
}

class RecordTabView extends StatelessWidget {
  const RecordTabView({
    super.key,
    required this.tab,
    required this.vm,
    required this.emptyText,
    required this.onOpen,
    required this.onAddRabies,
    this.onAddType,
  });

  static const String rabiesTitle = 'Anti-rabies vaccine';
  static const String rabiesSubtitle = 'Add a record · required by law';

  final RecordTab tab;
  final PetDetailsViewModel vm;
  final String emptyText;
  final ValueChanged<PetRecord> onOpen;

  /// BR-15 row tap (null hides it, e.g. in the memorial).
  final VoidCallback? onAddRabies;

  /// Care chips' empty state: Add with that type (null hides it, e.g. in
  /// the memorial).
  final ValueChanged<RecordType>? onAddType;

  @override
  Widget build(BuildContext context) {
    final List<Widget> children = switch (tab) {
      RecordTab.weight => _weight(),
      _ => _records(),
    };
    return ListView(
      // Room for the FAB.
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.s8,
        AppSpacing.gutter,
        96,
      ),
      children: children,
    );
  }

  Widget _message(String text) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.s24),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: AppTextStyles.body.copyWith(color: AppColors.gray),
    ),
  );

  List<Widget> _status() {
    final error = vm.recordsError;
    if (error != null) return [_message(error.error.message)];
    if (vm.recordsLoading) {
      return [
        const Padding(
          padding: EdgeInsets.only(top: AppSpacing.s32),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    return const [];
  }

  List<Widget> _records() {
    final List<Widget> status = _status();
    if (status.isNotEmpty) return status;
    final RecordTabData data = vm.tab(tab);
    final VoidCallback? addRabies = onAddRabies;
    final bool care = tab == RecordTab.care;
    final CareFilter filter = care ? vm.careFilter : CareFilter.all;
    return [
      if (care) CareFilterChips(vm: vm),
      if (care &&
          filter != CareFilter.deworming &&
          vm.needsRabies &&
          addRabies != null)
        RecordRow(
          title: rabiesTitle,
          subtitle: rabiesSubtitle,
          status: CareStatus.overdue,
          onTap: addRabies,
        ),
      for (final RecordRowData row in data.current) _row(row),
      if (data.earlier.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.s24),
        Semantics(
          header: true,
          child: Text(
            'EARLIER',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.gray,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
        ),
        for (final RecordRowData row in data.earlier) _row(row),
      ],
      if (data.isEmpty)
        if (filter.type case final RecordType type)
          ..._filterEmpty(filter, type)
        else
          _message(emptyText),
    ];
  }

  /// "No vaccine records yet" + "Add vaccine" (that type preselected).
  List<Widget> _filterEmpty(CareFilter filter, RecordType type) {
    final ValueChanged<RecordType>? add = onAddType;
    return [
      _message(filter.emptyText),
      if (add != null) ...[
        const SizedBox(height: AppSpacing.s16),
        Center(
          child: SecondaryButton(
            label: filter.addLabel!,
            icon: Icons.add_rounded,
            expand: false,
            onPressed: () => add(type),
          ),
        ),
      ],
    ];
  }

  Widget _row(RecordRowData row) => RecordRow(
    title: row.record.title,
    subtitle: rowSubtitle(row.record, row.status, vm.today),
    status: row.status,
    onTap: () => onOpen(row.record),
  );

  List<Widget> _weight() {
    final List<Widget> status = _status();
    if (status.isNotEmpty) return status;
    final List<PetRecord> entries = vm.weightEntries;
    if (entries.isEmpty) return [_message(emptyText)];
    final points = vm.weightPoints;
    return [
      if (points.length >= 2) ...[
        const SizedBox(height: AppSpacing.s16),
        WeightChart(points: points),
        const SizedBox(height: AppSpacing.s8),
      ],
      for (final PetRecord r in entries)
        RecordRow(
          title: weightText(r.weightKg!),
          subtitle: r.type == RecordType.weight
              ? shortDate(r.dateGiven)
              : '${shortDate(r.dateGiven)} · ${r.title}',
          status: null,
          onTap: () => onOpen(r),
        ),
    ];
  }
}
