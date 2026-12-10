import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/record_type.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/core/widgets/buddy_tip.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/form_bits.dart';
import 'package:furkeeper/ui/core/widgets/form_widgets.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/records/record_form_viewmodel.dart';
import 'package:furkeeper/ui/records/widgets/record_photo_field.dart';
import 'package:furkeeper/utils/date_text.dart';
import 'package:furkeeper/utils/record_validators.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/decimal_input.dart';

/// Add / Edit record (prototype v2 page 10).
class RecordFormScreen extends StatefulWidget {
  const RecordFormScreen({super.key});

  static const String productHint = 'As written in the vet booklet';
  static const String moreLabel = 'More details';

  @override
  State<RecordFormScreen> createState() => _RecordFormScreenState();
}

enum _PhotoAction { camera, gallery }

class _RecordFormScreenState extends State<RecordFormScreen> {
  late final RecordFormViewModel _vm = context.read<RecordFormViewModel>();

  late final TextEditingController _title = TextEditingController(
    text: _vm.title,
  );
  late final TextEditingController _product = TextEditingController(
    text: _vm.product,
  );
  late final TextEditingController _weight = TextEditingController(
    text: _vm.weight,
  );
  late final TextEditingController _clinic = TextEditingController(
    text: _vm.clinic,
  );
  late final TextEditingController _vet = TextEditingController(text: _vm.vet);
  late final TextEditingController _lotNo = TextEditingController(
    text: _vm.lotNo,
  );
  late final TextEditingController _notes = TextEditingController(
    text: _vm.notes,
  );

  @override
  void dispose() {
    for (final TextEditingController c in [
      _title,
      _product,
      _weight,
      _clinic,
      _vet,
      _lotNo,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _exit() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(
        AppRouteNames.petDetails,
        pathParameters: {AppRouteParams.petId: _vm.pet.id},
      );
    }
  }

  Future<void> _leave() async {
    if (_vm.isDirty) {
      final bool discard = await confirmDiscardChanges(context);
      if (!discard || !mounted) return;
      await _vm.discardChanges();
      if (!mounted) return;
    }
    _exit();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    await _vm.save.execute();
    if (!mounted) return;
    final Result<RecordWrite>? result = _vm.save.result;
    if (result is! Ok<RecordWrite>) return;
    // Offline shows the pending-sync note instead; never both.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.value.pendingSync
              ? RecordFormViewModel.pendingSyncMessage
              : RecordFormViewModel.savedMessage,
        ),
      ),
    );
    _exit();
  }

  Future<void> _pickDateGiven() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _clamp(_vm.dateGiven, _vm.dateGivenFirst, _vm.dateGivenLast),
      firstDate: _vm.dateGivenFirst,
      lastDate: _vm.dateGivenLast,
      helpText: 'Date given',
    );
    if (picked != null) _vm.setDateGiven(picked);
  }

  Future<void> _pickNextDue() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _clamp(
        _vm.nextDue ?? _vm.nextDueFirst,
        _vm.nextDueFirst,
        _vm.nextDueLast,
      ),
      firstDate: _vm.nextDueFirst,
      lastDate: _vm.nextDueLast,
      helpText: 'Next due',
    );
    if (picked != null) _vm.setNextDue(picked);
  }

  static DateTime _clamp(DateTime d, DateTime first, DateTime last) =>
      d.isBefore(first) ? first : (d.isAfter(last) ? last : d);

  Future<void> _photoSheet() async {
    final _PhotoAction? action = await showModalBottomSheet<_PhotoAction>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take photo'),
              onTap: () => Navigator.of(context).pop(_PhotoAction.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.of(context).pop(_PhotoAction.gallery),
            ),
          ],
        ),
      ),
    );
    switch (action) {
      case _PhotoAction.camera:
        await _vm.pickPhoto.execute(PhotoSource.camera);
      case _PhotoAction.gallery:
        await _vm.pickPhoto.execute(PhotoSource.gallery);
      case null:
        break;
    }
  }

  void _useSuggestion(String title) {
    _title.text = title;
    _vm.setTitle(title);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: AppColors.white,
        body: SafeArea(
          child: ListenableBuilder(
            listenable: Listenable.merge([_vm, _vm.save, _vm.pickPhoto]),
            builder: (context, _) => Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.gutter,
                      AppSpacing.s24,
                      AppSpacing.gutter,
                      AppSpacing.s24,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _header(),
                        if (!_vm.isEdit)
                          const BuddyTip(
                            screen: BuddyTips.addRecord,
                            padding: EdgeInsets.only(top: AppSpacing.s16),
                          ),
                        const SizedBox(height: AppSpacing.s24),
                        _typeChips(),
                        const SizedBox(height: AppSpacing.s24),
                        ..._mainFields(),
                        const SizedBox(height: AppSpacing.s24),
                        ..._dates(),
                        const SizedBox(height: AppSpacing.s24),
                        RecordPhotoField(
                          photos: [for (final p in _vm.photos) p.image],
                          canAdd: _vm.canAddPhoto,
                          onAdd: _photoSheet,
                          onRemove: (i) => _vm.removePhoto(_vm.photos[i]),
                        ),
                        if (_vm.photoError != null) ...[
                          const SizedBox(height: AppSpacing.s8),
                          InlineError(_vm.photoError!),
                        ],
                        const SizedBox(height: AppSpacing.s16),
                        ..._moreDetails(),
                      ],
                    ),
                  ),
                ),
                _saveArea(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() => Row(
    children: [
      RoundBackButton(onPressed: _leave),
      const SizedBox(width: AppSpacing.s16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                _vm.isEdit ? 'Edit record' : 'New record',
                style: AppTextStyles.display.copyWith(fontSize: 28),
              ),
            ),
            Text(
              'for ${_vm.pet.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.body.copyWith(color: AppColors.gray),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _typeChips() => Semantics(
    container: true,
    label: 'Record type',
    child: ChoicePills<RecordType>(
      options: RecordType.values,
      labelOf: (t) => t.label,
      selected: _vm.type,
      onSelected: _vm.setType,
    ),
  );

  List<Widget> _mainFields() => [
    if (_vm.showsTitle) ...[
      AppTextField(
        label: _vm.titleLabel,
        controller: _title,
        hint: _vm.titleHint,
        errorText: _vm.titleError,
        maxUtf16Units: RecordLimits.title,
        textCapitalization: TextCapitalization.sentences,
        onChanged: _vm.setTitle,
      ),
      if (_vm.titleSuggestions.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.s8),
        Wrap(
          spacing: AppSpacing.s8,
          children: [
            for (final String s in _vm.titleSuggestions)
              ToggleChip(
                label: s,
                selected: _vm.title.trim() == s,
                onChanged: (_) => _useSuggestion(s),
              ),
          ],
        ),
      ],
      const SizedBox(height: AppSpacing.s16),
    ],
    if (_vm.showsProduct)
      AppTextField(
        label: 'Product name',
        controller: _product,
        hint: RecordFormScreen.productHint,
        maxUtf16Units: RecordLimits.product,
        onChanged: _vm.setProduct,
      ),
    if (_vm.isWeight)
      AppTextField(
        label: 'Weight (kg)',
        controller: _weight,
        hint: 'e.g. 12.5',
        errorText: _vm.weightError,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: const [DecimalInputFormatter()],
        onChanged: _vm.setWeight,
      ),
  ];

  List<Widget> _dates() {
    final suggestion = _vm.suggestion;
    final DateTime today = _vm.today;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: DateField(
              label: _vm.isWeight ? 'Date' : 'Date given',
              value: _vm.dateGiven,
              errorText: _vm.dateGivenError,
              clearable: false,
              textOf: (d) => givenDateText(d, today),
              onTap: _pickDateGiven,
              onClear: () {},
            ),
          ),
          if (_vm.showsNextDue) ...[
            const SizedBox(width: AppSpacing.s16),
            Expanded(
              child: DateField(
                label: 'Next due',
                value: _vm.nextDue,
                placeholder: 'None',
                errorText: _vm.nextDueError,
                fillColor: AppColors.veryLightTeal,
                onTap: _pickNextDue,
                onClear: () => _vm.setNextDue(null),
              ),
            ),
          ],
        ],
      ),
      if (suggestion != null) ...[
        const SizedBox(height: AppSpacing.s16),
        Text(
          suggestion.text,
          style: AppTextStyles.body.copyWith(color: AppColors.teal700),
        ),
      ],
    ];
  }

  List<Widget> _moreDetails() => [
    Semantics(
      button: true,
      expanded: _vm.moreOpen,
      label: RecordFormScreen.moreLabel,
      onTap: _vm.toggleMore,
      excludeSemantics: true,
      child: InkWell(
        onTap: _vm.toggleMore,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: AppSpacing.minTouchTarget,
          child: Row(
            children: [
              Text(
                RecordFormScreen.moreLabel,
                style: AppTextStyles.body.copyWith(
                  color: AppColors.teal700,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                _vm.moreOpen
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                color: AppColors.teal700,
              ),
            ],
          ),
        ),
      ),
    ),
    if (_vm.moreOpen) ...[
      const SizedBox(height: AppSpacing.s8),
      AppTextField(
        label: 'Clinic',
        labelSuffix: '(optional)',
        controller: _clinic,
        hint: 'e.g. Happy Paws Vet Clinic',
        maxUtf16Units: RecordLimits.clinicName,
        textCapitalization: TextCapitalization.words,
        onChanged: _vm.setClinic,
      ),
      const SizedBox(height: AppSpacing.s16),
      AppTextField(
        label: 'Vet',
        labelSuffix: '(optional)',
        controller: _vet,
        hint: 'e.g. Dr. Santos',
        maxUtf16Units: RecordLimits.vetName,
        textCapitalization: TextCapitalization.words,
        onChanged: _vm.setVet,
      ),
      if (_vm.showsProduct) ...[
        const SizedBox(height: AppSpacing.s16),
        AppTextField(
          label: 'Lot no.',
          labelSuffix: '(optional)',
          controller: _lotNo,
          hint: 'From the sticker',
          maxUtf16Units: RecordLimits.lotNo,
          onChanged: _vm.setLotNo,
        ),
      ],
      if (!_vm.isWeight) ...[
        const SizedBox(height: AppSpacing.s16),
        AppTextField(
          label: 'Weight that day (kg)',
          labelSuffix: '(optional)',
          controller: _weight,
          hint: 'e.g. 12.5',
          errorText: _vm.weightError,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: const [DecimalInputFormatter()],
          onChanged: _vm.setWeight,
        ),
      ],
      const SizedBox(height: AppSpacing.s16),
      AppTextField(
        label: 'Notes',
        labelSuffix: '(optional)',
        controller: _notes,
        hint: 'How did it go?',
        maxLines: 4,
        maxUtf16Units: RecordLimits.notes,
        textCapitalization: TextCapitalization.sentences,
        onChanged: _vm.setNotes,
      ),
    ],
  ];

  Widget _saveArea() {
    final String? error = _vm.saveError;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.s8,
        AppSpacing.gutter,
        AppSpacing.s24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null) ...[
            InlineError(error),
            const SizedBox(height: AppSpacing.s16),
          ],
          SizedBox(
            height: 56,
            child: PrimaryButton(
              label: _vm.isEdit ? 'Save changes' : 'Save record',
              busy: _vm.save.running,
              onPressed: _vm.canSave ? _save : null,
            ),
          ),
        ],
      ),
    );
  }
}
