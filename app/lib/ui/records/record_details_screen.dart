import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/models/pet_record.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/models/user_settings.dart';
import 'package:furkeeper/data/repositories/buddy/buddy_voice_repository.dart';
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/form_bits.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/core/widgets/responsive_text.dart';
import 'package:furkeeper/ui/core/widgets/secondary_button.dart';
import 'package:furkeeper/ui/pets/pet_delete_queue.dart';
import 'package:furkeeper/ui/records/add_record_screen.dart';
import 'package:furkeeper/ui/records/record_details_viewmodel.dart';
import 'package:furkeeper/ui/records/widgets/record_visuals.dart';
import 'package:furkeeper/utils/care_schedule.dart';
import 'package:furkeeper/utils/care_status.dart';
import 'package:furkeeper/utils/date_text.dart';
import 'package:furkeeper/utils/pet_summary.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/ui/pets/widgets/memorial.dart';

/// Opens Record details.
void openRecordDetails(BuildContext context, PetRecord record) {
  context.pushNamed(
    AppRouteNames.recordDetails,
    pathParameters: {
      AppRouteParams.petId: record.petId,
      AppRouteParams.recordId: record.id,
    },
  );
}

/// Record details (`/records/:petId/:recordId`, prototype v2 page 25).
/// "Share with my vet" opens Share with vet (24) for this pet.
/// Route `extra` for Record details (P1d: opened from a reminder tap).
class RecordDetailsArgs {
  const RecordDetailsArgs({this.fromReminder = false});

  final bool fromReminder;
}

class RecordDetailsScreen extends StatefulWidget {
  const RecordDetailsScreen({
    super.key,
    required this.petId,
    required this.recordId,
    this.fromReminder = false,
    this.settings,
  });

  final String petId;
  final String recordId;

  /// P1d: opened by a reminder tap (the Buddy may speak; 🔊 button).
  final bool fromReminder;

  /// The user's settings (quiet hours, Buddy) for the voice.
  final UserSettings? Function()? settings;

  static const String speakLabel = 'Hear the reminder';

  static const String goneMessage = 'This record is no longer here.';
  static const String markDoneLabel = 'Mark as done';

  /// How long the "Undo" shows after Mark as done (same as Home, BR-14).
  static const Duration undoWindow = Duration(seconds: 5);
  static const String deleteLabel = 'Delete this record';
  static const String shareLabel = 'Share with my vet';
  static const String rabiesLaw = 'Required yearly by law (RA 9482)';

  @override
  State<RecordDetailsScreen> createState() => _RecordDetailsScreenState();
}

class _RecordDetailsScreenState extends State<RecordDetailsScreen> {
  late final RecordDetailsViewModel _vm = RecordDetailsViewModel(
    petId: widget.petId,
    recordId: widget.recordId,
    pets: context.read<PetRepository>(),
    records: context.read<RecordRepository>(),
    fromReminder: widget.fromReminder,
    voice: widget.fromReminder ? context.read<BuddyVoiceRepository>() : null,
    settings: widget.settings,
    // Unknown (null) is not "in front": wait for resumed.
    appInFront:
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
  );

  /// P1d: the voice follows the app (stops when it leaves the front).
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    if (widget.fromReminder) {
      _lifecycle = AppLifecycleListener(onStateChange: _vm.appLifecycleChanged);
    }
  }

  bool _deleting = false;

  @override
  void dispose() {
    _lifecycle?.dispose();
    _vm.dispose();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(
        AppRouteNames.petDetails,
        pathParameters: {AppRouteParams.petId: widget.petId},
      );
    }
  }

  Future<void> _edit(Pet pet, PetRecord record) async {
    openRecordForm(context, pet, record: record);
  }

  /// BR-14: marks done, then a 5 s "Undo" (same as Home). The record stays
  /// on screen as "Marked done"; Undo brings it back.
  Future<void> _markDone(Pet pet, PetRecord record) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await _vm.markDone.execute();
    if (!mounted) return;
    final String? nextId = _vm.doneNextId;
    if (nextId == null) {
      final String text = switch (_vm.markDone.result) {
        Error(error: final PetException e) => e.error.message,
        _ => PetError.unknown.message,
      };
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          padding: EdgeInsets.zero,
          duration: RecordDetailsScreen.undoWindow,
          persist: false,
          content: UndoCountdown(
            message: '${record.title} done for ${pet.name}.',
            window: RecordDetailsScreen.undoWindow,
            onUndo: () {
              messenger.hideCurrentSnackBar();
              _vm.undoDone.execute(nextId).then((_) {
                final Result<RecordWrite>? result = _vm.undoDone.result;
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

  Future<void> _confirmDelete() async {
    final bool? yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this record?'),
        content: const Text('This also removes its photos from this phone.'),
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
    );
    if (yes != true || !mounted) return;
    _deleting = true;
    await _vm.delete.execute();
    if (!mounted) return;
    final Result<RecordWrite>? result = _vm.delete.result;
    if (result is Ok<RecordWrite>) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.value.pendingSync
                ? "Deleted on this phone. It will sync when you're back online."
                : 'Record deleted.',
          ),
        ),
      );
      _back();
    } else {
      setState(() => _deleting = false);
    }
  }

  void _openPhoto(File file) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(child: Center(child: Image.file(file))),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.s16),
                child: IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_vm, _vm.toggleRemind, _vm.delete]),
      builder: (context, _) {
        final Pet? pet = _vm.pet;
        final PetRecord? record = _vm.record;
        if (pet == null || record == null) {
          // While deleting, the record vanishes before the page closes.
          if (_vm.loading || _deleting) {
            return const Scaffold(
              backgroundColor: AppColors.white,
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return AuthScaffold(
            onBack: _back,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  _vm.error?.error.message ?? RecordDetailsScreen.goneMessage,
                  style: AppTextStyles.body.copyWith(color: AppColors.gray),
                ),
              ),
            ],
          );
        }
        return _page(pet, record);
      },
    );
  }

  Widget _page(Pet pet, PetRecord record) {
    final String? error = _vm.actionError;
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.gutter,
            AppSpacing.s24,
            AppSpacing.gutter,
            AppSpacing.s32,
          ),
          children: [
            _header(pet, record),
            if (pet.passedAway) ...[
              const SizedBox(height: AppSpacing.s16),
              MemorialBanner(pet: pet),
            ],
            const SizedBox(height: AppSpacing.s24),
            _StatusCard(record: record, status: _vm.status),
            if (_vm.showSpeakButton) ...[
              const SizedBox(height: AppSpacing.s16),
              SecondaryButton(
                label: RecordDetailsScreen.speakLabel,
                icon: Icons.volume_up_rounded,
                onPressed: _vm.speak.running ? null : _vm.speak.execute,
              ),
              if (_vm.voiceNote case final String note) ...[
                const SizedBox(height: AppSpacing.s8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    note,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.gray,
                    ),
                  ),
                ),
              ],
            ],
            const SizedBox(height: AppSpacing.s32),
            const _SectionLabel('Details'),
            ..._details(record),
            if (_vm.photos.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s32),
              _SectionLabel(
                _vm.photos.length == 1 ? 'Photo of vet card' : 'Photos',
              ),
              const SizedBox(height: AppSpacing.s8),
              _photos(),
            ],
            if (_vm.showsReminders) ...[
              const SizedBox(height: AppSpacing.s32),
              const _SectionLabel('Remind me'),
              const SizedBox(height: AppSpacing.s8),
              _reminders(),
            ],
            if (error != null) ...[
              const SizedBox(height: AppSpacing.s16),
              InlineError(error),
            ],
            if (_vm.canMarkDone) ...[
              const SizedBox(height: AppSpacing.s32),
              PrimaryButton(
                label: RecordDetailsScreen.markDoneLabel,
                icon: Icons.check_rounded,
                busy: _vm.markDone.running,
                onPressed: () => _markDone(pet, record),
              ),
            ],
            const SizedBox(height: AppSpacing.s32),
            SecondaryButton(
              label: RecordDetailsScreen.shareLabel,
              icon: Icons.ios_share_rounded,
              onPressed: () => context.pushNamed(
                AppRouteNames.shareRecord,
                pathParameters: {
                  AppRouteParams.petId: pet.id,
                  AppRouteParams.recordId: record.id,
                },
              ),
            ),
            if (!_vm.readOnly) ...[
              const SizedBox(height: AppSpacing.s32),
              Center(
                child: TextButton(
                  onPressed: _vm.delete.running ? null : _confirmDelete,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.red,
                    minimumSize: const Size(
                      AppSpacing.minTouchTarget,
                      AppSpacing.minTouchTarget,
                    ),
                    textStyle: AppTextStyles.body.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text(RecordDetailsScreen.deleteLabel),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header(Pet pet, PetRecord record) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      RoundBackButton(onPressed: _back),
      const SizedBox(width: AppSpacing.s16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: MaxTextScale(
                child: Text(
                  record.title,
                  style: AppTextStyles.display.copyWith(fontSize: 26),
                ),
              ),
            ),
            Text(
              '${pet.name} · ${detailsLine(pet, _vm.today)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.body.copyWith(color: AppColors.gray),
            ),
          ],
        ),
      ),
      if (!_vm.readOnly)
        TextLink(label: 'Edit', onPressed: () => _edit(pet, record)),
    ],
  );

  List<Widget> _details(PetRecord record) {
    final String? productLot = [
      ?record.product,
      ?record.lotNo,
    ].join(' · ').nullIfEmpty;
    final double? kg = record.weightKg;
    final List<(String, String)> rows = [
      // A guide suggestion was never given: no date given (BR-43).
      if (!record.suggested)
        (
          record.type == RecordType.weight ? 'Date' : 'Date given',
          shortDate(record.dateGiven),
        ),
      if (record.isDone) ('Marked done', shortDate(record.doneAt!)),
      if (record.clinicName != null) ('Clinic', record.clinicName!),
      if (record.vetName != null) ('Vet', record.vetName!),
      if (productLot != null)
        (
          record.type == RecordType.vaccine
              ? 'Vaccine / lot no.'
              : 'Product / lot no.',
          productLot,
        ),
      if (kg != null && record.type != RecordType.weight)
        ('Weight that day', weightText(kg)),
    ];
    return [
      for (final (String label, String value) in rows) _DetailRow(label, value),
      if (record.notes != null) _NotesRow(record.notes!),
    ];
  }

  Widget _photos() => Wrap(
    spacing: AppSpacing.s8,
    runSpacing: AppSpacing.s8,
    children: [
      for (int i = 0; i < _vm.photos.length; i++)
        Semantics(
          button: true,
          label: 'Photo ${i + 1}, open',
          onTap: () => _openPhoto(_vm.photos[i]),
          excludeSemantics: true,
          child: GestureDetector(
            onTap: () => _openPhoto(_vm.photos[i]),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.file(
                _vm.photos[i],
                width: _vm.photos.length == 1 ? double.infinity : 100,
                height: _vm.photos.length == 1 ? 180 : 100,
                fit: BoxFit.cover,
                cacheWidth: 600,
                errorBuilder: (_, _, _) => const SizedBox(
                  width: 100,
                  height: 100,
                  child: ColoredBox(color: AppColors.cardGray),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  Widget _reminders() => Row(
    children: [
      for (final (RemindWhen remind, String label) in const [
        (RemindWhen.d3, '3 days before'),
        (RemindWhen.d1, '1 day before'),
        (RemindWhen.d0, 'On the day'),
      ]) ...[
        if (remind != RemindWhen.d3) const SizedBox(width: AppSpacing.s8),
        Expanded(
          child: _RemindChip(
            label: label,
            selected: _vm.remindOn(remind),
            onTap: _vm.toggleRemind.running
                ? null
                : () => _vm.toggleRemind.execute(remind),
          ),
        ),
      ],
    ],
  );
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.record, required this.status});

  final PetRecord record;
  final CareStatus? status;

  @override
  Widget build(BuildContext context) {
    final CareStatus? s = status;
    final style = s == null ? null : statusStyle(s);
    final DateTime? due = record.nextDue;
    final double? kg = record.weightKg;
    final bool isWeight = record.type == RecordType.weight && kg != null;

    final String main;
    final String? sub;
    if (record.suggested) {
      main = due != null ? 'Next due ${shortDate(due)}' : suggestedText;
      sub = s == CareStatus.done
          ? (record.isDone
                ? 'Marked done ${shortDate(record.doneAt!)}'
                : "Replaced by your vet's record")
          : suggestedText;
    } else if (isWeight) {
      main = weightText(kg);
      sub = 'Weighed ${shortDate(record.dateGiven)}';
    } else if (s == CareStatus.done) {
      main = 'Given ${shortDate(record.dateGiven)}';
      sub = record.isDone
          ? 'Marked done ${shortDate(record.doneAt!)}'
          : 'A newer record replaced this one';
    } else if (due != null) {
      main = 'Next due ${shortDate(due)}';
      sub = record.suggested
          ? suggestedText
          : CareSchedule.isRabies(record)
          ? RecordDetailsScreen.rabiesLaw
          : 'Given ${shortDate(record.dateGiven)}';
    } else {
      main = 'Given ${shortDate(record.dateGiven)}';
      sub = null;
    }

    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.s24),
        decoration: BoxDecoration(
          color: style?.tint ?? AppColors.veryLightTeal,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            RecordTypeTile(type: record.type, size: 60),
            const SizedBox(width: AppSpacing.s16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (style != null)
                    Text(
                      style.label.toUpperCase(),
                      style: AppTextStyles.bodySmall.copyWith(
                        color: style.color,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  Text(
                    main,
                    style: AppTextStyles.title.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (sub != null)
                    Text(
                      sub,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: AppColors.gray,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: AppTextStyles.bodySmall.copyWith(
          color: AppColors.gray,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final double scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final Text labelText = Text(
      label,
      style: AppTextStyles.body.copyWith(color: AppColors.gray),
    );
    final TextStyle valueStyle = AppTextStyles.body.copyWith(
      fontWeight: FontWeight.w700,
    );
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        // When the text is large the side-by-side row leaves the value column
        // too narrow and a lot number breaks one letter per line; stack the
        // value under the label so it gets the full width (fix/small-screen-text).
        child: scale > 1.3
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  labelText,
                  const SizedBox(height: 4),
                  Text(value, style: valueStyle),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Flexible so a long label at big text wraps instead of
                  // pushing the row off-screen (fix/small-screen-text).
                  Flexible(child: labelText),
                  const SizedBox(width: AppSpacing.s16),
                  Expanded(
                    child: Text(
                      value,
                      textAlign: TextAlign.end,
                      style: valueStyle,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _NotesRow extends StatelessWidget {
  const _NotesRow(this.notes);

  final String notes;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.divider)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Notes',
              style: AppTextStyles.body.copyWith(color: AppColors.gray),
            ),
            const SizedBox(height: 4),
            Text(notes, style: AppTextStyles.body),
          ],
        ),
      ),
    );
  }
}

/// A "Remind me" chip: Teal 700 outline; filled very light teal when on.
class _RemindChip extends StatelessWidget {
  const _RemindChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? AppColors.veryLightTeal : AppColors.white,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? AppColors.teal700 : AppColors.dotGray,
            width: 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 48,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: AppTextStyles.bodySmall.copyWith(
                      color: selected ? AppColors.teal700 : AppColors.gray,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
