import 'package:flutter/material.dart';

import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/ui/home/home_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/ui/records/add_record_screen.dart';
import 'package:furkeeper/ui/records/record_details_screen.dart';
import 'package:furkeeper/ui/records/widgets/record_row.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/date_text.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/ui/pets/widgets/my_pet_card.dart';

// Home's care parts (prototype v2 page 6): the Next up card and Today.

/// BR-14 from Home: marks [item] done and says what's next.
Future<void> markItemDone(
  BuildContext context,
  HomeViewModel vm,
  CareItem item,
) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  await vm.markDone.execute(item);
  final DoneUndo? undo = vm.undoFor(item);
  if (undo == null) {
    final String text = switch (vm.markDone.result) {
      Error(error: final PetException e) => e.error.message,
      _ => PetError.unknown.message,
    };
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    return;
  }
  // Same look as the delete-pet undo (UndoCountdown), 5 s. Works offline:
  // the undo batch queues on the phone like Done did.
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        padding: EdgeInsets.zero,
        duration: HomeViewModel.undoWindow,
        persist: false,
        content: UndoCountdown(
          message: '${item.title} done for ${item.pet.name}.',
          window: HomeViewModel.undoWindow,
          onUndo: () {
            messenger.hideCurrentSnackBar();
            vm.undoDone.execute(undo).then((_) {
              final Result<RecordWrite>? result = vm.undoDone.result;
              if (result case Error(error: final PetException e)) {
                messenger.showSnackBar(
                  SnackBar(content: Text(e.error.message)),
                );
              }
            });
          },
        ),
      ),
    );
}

/// Opens what a care item points to: Record details, or (BR-15) Add
/// record with "Anti-rabies" filled in.
void openCareItem(BuildContext context, CareItem item) {
  final PetRecord? record = item.record;
  if (record == null) {
    openRecordForm(
      context,
      item.pet,
      type: RecordType.vaccine,
      title: 'Anti-rabies',
    );
  } else {
    openRecordDetails(context, record);
  }
}

String _itemTitle(CareItem item) =>
    item.isRabiesPrompt ? 'Add anti-rabies record' : item.title;

String _itemLine(CareItem item, DateTime today) =>
    '${item.pet.name} · ${homeDueText(item, today)}';

/// Next up: white card, radius 24, soft shadow; the most urgent item with
/// Done, then "x of y care tasks done this month".
class NextUpCard extends StatelessWidget {
  const NextUpCard({super.key, required this.vm});

  final HomeViewModel vm;

  static const String checking = 'Checking your records…';

  @override
  Widget build(BuildContext context) {
    final CareItem? item = vm.nextUp;
    final progress = vm.progress;
    final String? error = vm.recordsError?.error.message;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: MyPetCard.shadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              'NEXT UP',
              style: AppTextStyles.bodySmall.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: AppColors.gray,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s8),
          if (error != null)
            Text(
              error,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
            )
          else if (vm.recordsLoading)
            Text(
              checking,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
            )
          else if (item == null) ...[
            Text(
              HomeViewModel.nothingDueTitle,
              style: AppTextStyles.title.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              HomeViewModel.nothingDueBody,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
            ),
          ] else
            _item(context, item),
          if (progress.total > 0) ...[
            const SizedBox(height: AppSpacing.s16),
            Semantics(
              label:
                  '${progress.done} of ${progress.total} care tasks done '
                  'this month',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress.done / progress.total,
                      minHeight: 6,
                      color: AppColors.teal700,
                      backgroundColor: AppColors.divider,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s8),
                  Text(
                    '${progress.done} of ${progress.total} care tasks done '
                    'this month',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.gray,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _item(BuildContext context, CareItem item) {
    final Color lineColor = statusTextColor(item.status);
    final Widget text = Semantics(
      button: true,
      label: '${_itemTitle(item)}, ${_itemLine(item, vm.today)}',
      onTap: () => openCareItem(context, item),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openCareItem(context, item),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _itemTitle(item),
              style: AppTextStyles.title.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _itemLine(item, vm.today),
              style: AppTextStyles.bodySmall.copyWith(
                fontSize: 15,
                color: lineColor,
              ),
            ),
          ],
        ),
      ),
    );
    final Widget button = item.isRabiesPrompt
        ? _PillButton(
            label: 'Add record',
            onPressed: () => openCareItem(context, item),
          )
        : _PillButton(
            label: 'Done',
            busy: vm.markDone.running,
            semanticsLabel: 'Done: ${item.title} for ${item.pet.name}',
            onPressed: () => markItemDone(context, vm, item),
          );
    // Big text: the button goes under the words (no overflow at 200%).
    if (MediaQuery.textScalerOf(context).scale(10) > 13) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [text, const SizedBox(height: 12), button],
      );
    }
    return Row(
      children: [
        Expanded(child: text),
        const SizedBox(width: AppSpacing.s16),
        button,
      ],
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.semanticsLabel,
  });

  final String label;
  final VoidCallback onPressed;
  final bool busy;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticsLabel ?? label,
      onTap: busy ? null : onPressed,
      excludeSemantics: true,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.teal700,
          foregroundColor: AppColors.white,
          minimumSize: const Size(84, 48),
          shape: const StadiumBorder(),
          textStyle: AppTextStyles.button.copyWith(fontSize: 17),
        ),
        child: Text(label),
      ),
    );
  }
}

/// "Today": up to 5 open items with a circle to mark each done (BR-14).
/// The BR-15 item has a coral circle and a chevron instead.
class TodayList extends StatelessWidget {
  const TodayList({super.key, required this.vm});

  final HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    final List<CareItem> items = vm.todayItems;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Today',
            style: AppTextStyles.headline.copyWith(fontSize: 22),
          ),
        ),
        const SizedBox(height: AppSpacing.s8),
        for (final CareItem item in items) _row(context, item),
      ],
    );
  }

  Widget _row(BuildContext context, CareItem item) {
    final String title = _itemTitle(item);
    final String line = _itemLine(item, vm.today);
    final DateTime? due = item.due;
    return Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          if (item.isRabiesPrompt)
            const ExcludeSemantics(
              child: SizedBox.square(
                dimension: 48,
                child: Center(child: _Circle(color: AppColors.coral)),
              ),
            )
          else
            Semantics(
              button: true,
              label: 'Mark done: $title for ${item.pet.name}',
              onTap: vm.markDone.running
                  ? null
                  : () => markItemDone(context, vm, item),
              excludeSemantics: true,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: vm.markDone.running
                    ? null
                    : () => markItemDone(context, vm, item),
                child: const SizedBox.square(
                  dimension: 48,
                  child: Center(child: _Circle(color: AppColors.dotGray)),
                ),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              button: true,
              label: [
                title,
                line,
                if (due != null && item.status == CareStatus.upcoming)
                  shortDate(due),
              ].join(', '),
              onTap: () => openCareItem(context, item),
              excludeSemantics: true,
              child: InkWell(
                onTap: () => openCareItem(context, item),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: AppTextStyles.title.copyWith(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              line,
                              style: AppTextStyles.bodySmall.copyWith(
                                fontSize: 15,
                                color: statusTextColor(item.status),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (item.isRabiesPrompt)
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.gray,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Circle extends StatelessWidget {
  const _Circle({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2.5),
      ),
    );
  }
}
