import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/ui/core/auth_scaffold.dart';
import 'package:furkeeper/ui/core/pet_avatar.dart';
import 'package:furkeeper/ui/pets/edit_pet_screen.dart';
import 'package:furkeeper/ui/home/loading_skeleton_view.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/ui/pets/pet_details_viewmodel.dart';
import 'package:furkeeper/ui/pets/pet_form_viewmodel.dart';
import 'package:furkeeper/ui/records/add_record_screen.dart';
import 'package:furkeeper/ui/records/record_details_screen.dart';
import 'package:furkeeper/ui/records/widgets/record_tab_view.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/date_text.dart';
import 'package:furkeeper/utils/pet_summary.dart';
import 'package:furkeeper/utils/result.dart';

enum _MenuAction { edit, moveToMemorial, removeFromMemorial, delete }

/// Pet details (screen 7, prototype v2 page 8). Plain white page inside
/// the tabs. Share (PDF) comes Dec 3–5.
class PetDetailsScreen extends StatelessWidget {
  const PetDetailsScreen({super.key});

  static const List<String> tabs = ['Care', 'Meds', 'Visits', 'Weight', 'Info'];

  /// The record tab behind each tab label (Info has none).
  static const List<RecordTab?> recordTabs = [
    RecordTab.care,
    RecordTab.meds,
    RecordTab.visits,
    RecordTab.weight,
    null,
  ];

  static const String addRecordLabel = 'Add record';

  /// The empty text of each record tab.
  static const Map<String, String> emptyTexts = {
    'Care': 'No care records yet.',
    'Meds': 'No medicines yet.',
    'Visits': 'No vet visits yet.',
    'Weight': 'No weight entries yet.',
  };

  static void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRouteNames.pets);
    }
  }

  @override
  Widget build(BuildContext context) {
    final PetDetailsViewModel vm = context.read<PetDetailsViewModel>();
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        final Pet? pet = vm.pet;
        if (pet != null) return _Details(pet: pet, vm: vm);
        if (vm.loading) {
          return const Scaffold(
            backgroundColor: AppColors.white,
            body: LoadingSkeletonView(
              layout: SkeletonLayout.details,
              background: false,
            ),
          );
        }
        return AuthScaffold(
          onBack: () => _back(context),
          children: [
            Text(
              vm.error?.error.message ?? EditPetScreen.goneMessage,
              style: AppTextStyles.body.copyWith(color: AppColors.gray),
            ),
          ],
        );
      },
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.pet, required this.vm});

  final Pet pet;
  final PetDetailsViewModel vm;

  Future<void> _onMenu(BuildContext context, _MenuAction action) async {
    switch (action) {
      case _MenuAction.edit:
        context.pushNamed(
          AppRouteNames.editPet,
          pathParameters: {AppRouteParams.petId: pet.id},
        );
      case _MenuAction.moveToMemorial:
        if (await _confirmPassedAway(context) && context.mounted) {
          await _run(context, vm.markPassedAway);
        }
      case _MenuAction.removeFromMemorial:
        // Restoring needs no dialog (planner, Nov 17).
        await _run(
          context,
          vm.undoPassedAway,
          done: '${pet.name} is back with your pets.',
        );
      case _MenuAction.delete:
        if (await _confirmDelete(context) && context.mounted) {
          final ScaffoldMessengerState messenger = ScaffoldMessenger.of(
            context,
          );
          final PetDeleteQueue queue = context.read<PetDeleteQueue>();
          vm.delete();
          PetDetailsScreen._back(context);
          showPetDeletedSnackBar(messenger, queue, pet);
        }
    }
  }

  Future<void> _run(
    BuildContext context,
    Command0<PetWrite> command, {
    String? done,
  }) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await command.execute();
    final String? text = switch (command.result) {
      Ok(:final PetWrite value) when value.pendingSync =>
        PetFormViewModel.pendingSyncMessage,
      Ok() => done,
      Error(error: final PetException e) => e.error.message,
      Error() => PetError.unknown.message,
      null => null,
    };
    if (text != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<bool> _confirmPassedAway(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Move ${pet.name} to memorial?'),
          content: Text(
            "${pet.name}'s records stay here, read-only. You won't get "
            'reminders for ${pet.name}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Move to memorial'),
            ),
          ],
        ),
      ) ??
      false;

  Future<bool> _confirmDelete(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Delete ${pet.name}?'),
          content: Text(
            "This also deletes ${pet.name}'s records. You can undo for 10 "
            'seconds.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(foregroundColor: AppColors.red),
              child: const Text('Delete'),
            ),
          ],
        ),
      ) ??
      false;

  Widget _menu(BuildContext context) {
    return Material(
      color: AppColors.buttonGray,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: PopupMenuButton<_MenuAction>(
        tooltip: 'More options',
        icon: const Icon(Icons.more_vert_rounded, color: AppColors.ink),
        onSelected: (action) => _onMenu(context, action),
        itemBuilder: (context) => [
          // BR-10: a passed-away pet can only be un-marked or deleted.
          if (!pet.passedAway) ...[
            const PopupMenuItem(
              value: _MenuAction.edit,
              child: Text('Edit pet'),
            ),
            const PopupMenuItem(
              value: _MenuAction.moveToMemorial,
              child: Text('Move to memorial'),
            ),
          ] else
            const PopupMenuItem(
              value: _MenuAction.removeFromMemorial,
              child: Text('Remove from memorial'),
            ),
          const PopupMenuItem(
            value: _MenuAction.delete,
            child: Text('Delete pet', style: TextStyle(color: AppColors.red)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final DateTime now = DateTime.now();
    return DefaultTabController(
      length: PetDetailsScreen.tabs.length,
      child: Scaffold(
        backgroundColor: AppColors.white,
        // BR-10: a pet in the memorial gets no new records.
        floatingActionButton: pet.passedAway
            ? null
            : Builder(
                builder: (context) => FloatingActionButton(
                  tooltip: PetDetailsScreen.addRecordLabel,
                  backgroundColor: AppColors.teal700,
                  foregroundColor: AppColors.white,
                  shape: const CircleBorder(),
                  onPressed: () {
                    final int index = DefaultTabController.of(context).index;
                    openRecordForm(
                      context,
                      pet,
                      type: vm.fabType(PetDetailsScreen.recordTabs[index]),
                    );
                  },
                  child: const Icon(Icons.add_rounded, size: 30),
                ),
              ),
        body: SafeArea(
          bottom: false,
          child: NestedScrollView(
            headerSliverBuilder: (context, _) => [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.gutter,
                    AppSpacing.s24,
                    AppSpacing.gutter,
                    0,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          RoundBackButton(
                            onPressed: () => PetDetailsScreen._back(context),
                          ),
                          const Spacer(),
                          _menu(context),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.s8),
                      PetAvatar(pet: pet, size: 96, ring: true),
                      const SizedBox(height: 12),
                      Semantics(
                        header: true,
                        child: Text(
                          pet.name,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.display.copyWith(fontSize: 26),
                        ),
                      ),
                      if (pet.passedAway) ...[
                        const SizedBox(height: 12),
                        MemorialBanner(pet: pet),
                        const SizedBox(height: 4),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        detailsLine(pet, now),
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodySmall.copyWith(
                          color: AppColors.gray,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s24),
                      _Stats(
                        weightKg: vm.latestWeight,
                        upToDate: vm.upToDate,
                        allergies: pet.allergies,
                      ),
                      const SizedBox(height: AppSpacing.s16),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.gutter,
                  ),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: AppColors.buttonGray),
                      ),
                    ),
                    child: TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 14),
                      labelColor: AppColors.ink,
                      unselectedLabelColor: AppColors.gray,
                      labelStyle: AppTextStyles.body.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                      unselectedLabelStyle: AppTextStyles.body.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      indicator: const UnderlineTabIndicator(
                        borderSide: BorderSide(color: AppColors.teal, width: 2),
                      ),
                      dividerHeight: 0,
                      tabs: [
                        for (final String tab in PetDetailsScreen.tabs)
                          Tab(height: 42, text: tab),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            body: TabBarView(
              children: [
                for (int i = 0; i < PetDetailsScreen.tabs.length; i++)
                  if (PetDetailsScreen.recordTabs[i] case final RecordTab t)
                    RecordTabView(
                      tab: t,
                      vm: vm,
                      emptyText: PetDetailsScreen
                          .emptyTexts[PetDetailsScreen.tabs[i]]!,
                      onOpen: (record) => openRecordDetails(context, record),
                      onAddRabies: pet.passedAway
                          ? null
                          : () => openRecordForm(
                              context,
                              pet,
                              type: RecordType.vaccine,
                              title: 'Anti-rabies',
                            ),
                    )
                  else
                    _InfoTab(pet: pet),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The memorial banner under the name (BR-10): coral heart, "In loving
/// memory of {name}" and, with a birthday, "{born} – {memorial year}".
class MemorialBanner extends StatelessWidget {
  const MemorialBanner({super.key, required this.pet});

  final Pet pet;

  /// "2019 – 2026"; null without a birthday. The memorial year comes from
  /// passedAwayAt (now, while that server time is still pending).
  static String? years(Pet pet) {
    final DateTime? born = pet.birthday;
    if (born == null) return null;
    final int memorial = (pet.passedAwayAt ?? DateTime.now()).year;
    return '${born.year} – $memorial';
  }

  @override
  Widget build(BuildContext context) {
    final String? span = years(pet);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.buttonGray,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const ExcludeSemantics(
            child: Icon(
              Icons.favorite_rounded,
              size: 18,
              color: AppColors.coral,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'In loving memory of ${pet.name}',
                  style: AppTextStyles.bodySmall.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.fieldLabel,
                  ),
                ),
                if (span != null)
                  Text(
                    span,
                    style: AppTextStyles.bodySmall.copyWith(
                      fontSize: 13,
                      color: AppColors.gray,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Weight | Up to date | Allergies (#F9FAFB, radius 18).
class _Stats extends StatelessWidget {
  const _Stats({
    required this.weightKg,
    required this.upToDate,
    required this.allergies,
  });

  /// The newest weight entry, else the pet's weight.
  final double? weightKg;

  /// Null shows "—" (no open care records).
  final int? upToDate;
  final String? allergies;

  @override
  Widget build(BuildContext context) {
    final double? kg = weightKg;
    final int? percent = upToDate;
    Widget stat(String value, String label, {Color color = AppColors.ink}) =>
        Expanded(
          child: Semantics(
            label: '$label: $value',
            excludeSemantics: true,
            child: Column(
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.title.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: AppTextStyles.bodySmall.copyWith(
                    fontSize: 13,
                    color: AppColors.gray,
                  ),
                ),
              ],
            ),
          ),
        );
    Widget divider() =>
        Container(width: 1, height: 36, color: AppColors.divider);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          stat(kg == null ? '—' : weightText(kg), 'Weight'),
          divider(),
          stat(
            percent == null ? '—' : '$percent%',
            'Up to date',
            color: percent != null && percent < 100
                ? AppColors.amber
                : AppColors.teal700,
          ),
          divider(),
          stat(allergies ?? 'None', 'Allergies'),
        ],
      ),
    );
  }
}

/// Birthday | Mother's + Father's breed | Allergies and conditions.
class _InfoTab extends StatelessWidget {
  const _InfoTab({required this.pet});

  final Pet pet;

  @override
  Widget build(BuildContext context) {
    final DateTime? birthday = pet.birthday;
    Widget item(String label, String value) => Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTextStyles.bodySmall.copyWith(
              fontSize: 13,
              color: AppColors.gray,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTextStyles.body.copyWith(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.s24,
        AppSpacing.gutter,
        AppSpacing.s32,
      ),
      children: [
        item('Birthday', birthday == null ? 'Not set' : shortDate(birthday)),
        const SizedBox(height: AppSpacing.s16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: item("Mother's breed", pet.motherBreed ?? 'Not sure'),
            ),
            const SizedBox(width: AppSpacing.s16),
            Expanded(
              child: item("Father's breed", pet.fatherBreed ?? 'Not sure'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.s16),
        item('Allergies and conditions', pet.allergies ?? 'None recorded'),
      ],
    );
  }
}
