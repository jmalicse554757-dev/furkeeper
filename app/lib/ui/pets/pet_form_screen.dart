import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:furkeeper/app/router/app_routes.dart';
import 'package:furkeeper/app/theme/app_colors.dart';
import 'package:furkeeper/app/theme/app_spacing.dart';
import 'package:furkeeper/app/theme/app_text_styles.dart';
import 'package:furkeeper/data/models/sex.dart';
import 'package:furkeeper/data/models/species.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/core/widgets/app_text_field.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/core/widgets/form_bits.dart';
import 'package:furkeeper/ui/core/widgets/form_widgets.dart';
import 'package:furkeeper/ui/core/widgets/primary_button.dart';
import 'package:furkeeper/ui/pets/pet_form_viewmodel.dart';
import 'package:furkeeper/utils/pet_validators.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/ui/pets/widgets/pet_form_widgets.dart';
import 'package:furkeeper/utils/decimal_input.dart';

/// The Add pet / Edit pet form (prototype 5; Edit pet from the M3 plan).
/// The mode comes from [PetFormViewModel.mode].
class PetFormScreen extends StatefulWidget {
  const PetFormScreen({super.key});

  static const String skipLabel = 'Skip';
  static const String bubbleText = "Let's meet your pet!";
  static const String photoHelp = 'Photos are saved on this phone.';
  static const String removePhotoLabel = 'Remove photo';
  static const String notSureNote =
      'No problem. You can add it later from the pet\'s Info tab.';

  @override
  State<PetFormScreen> createState() => _PetFormScreenState();
}

enum _PhotoAction { camera, gallery }

class _PetFormScreenState extends State<PetFormScreen> {
  late final PetFormViewModel _vm = context.read<PetFormViewModel>();

  late final TextEditingController _name = TextEditingController(
    text: _vm.name,
  );
  late final TextEditingController _otherSpecies = TextEditingController(
    text: _vm.otherSpecies,
  );
  late final TextEditingController _breed = TextEditingController(
    text: _vm.breed,
  );
  late final TextEditingController _weight = TextEditingController(
    text: _vm.weight,
  );
  late final TextEditingController _mother = TextEditingController(
    text: _vm.motherBreed,
  );
  late final TextEditingController _father = TextEditingController(
    text: _vm.fatherBreed,
  );
  late final TextEditingController _allergies = TextEditingController(
    text: _vm.allergies,
  );

  @override
  void dispose() {
    for (final TextEditingController c in [
      _name,
      _otherSpecies,
      _breed,
      _weight,
      _mother,
      _father,
      _allergies,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _title => switch (_vm.mode) {
    PetFormMode.addFirstTime => 'Add your first pet',
    PetFormMode.add => 'Add a pet',
    PetFormMode.edit => 'Edit pet',
  };

  /// Leaves the form: first-time → Home; otherwise back to where it was
  /// opened, or Home when nothing is behind (e.g. after an app restart).
  void _exit() {
    if (_vm.mode != PetFormMode.addFirstTime && context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRouteNames.home);
    }
  }

  /// Back, system back and Skip: ask first when something was entered.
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
    final Result<PetWrite>? result = _vm.save.result;
    if (result is! Ok<PetWrite>) return;
    final File? stale = _vm.staleImage;
    if (stale != null) await FileImage(stale).evict();
    if (!mounted) return;
    // The first pet routes to Allow notifications (15), which is its own
    // confirmation; a snackbar there would cover its buttons. Elsewhere the
    // root messenger keeps the note on screen after pop / go(home). Offline
    // shows the pending-sync note instead of "added."; never both.
    if (await _vm.askForReminders()) {
      if (mounted) context.goNamed(AppRouteNames.allowNotifications);
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.value.pendingSync
              ? PetFormViewModel.pendingSyncMessage
              : _vm.savedMessage,
        ),
      ),
    );
    _exit();
  }

  Future<void> _pickBirthday() async {
    DateTime initial = _vm.birthdayInitialDate;
    if (initial.isBefore(_vm.birthdayFirstDate)) {
      initial = _vm.birthdayFirstDate;
    }
    if (initial.isAfter(_vm.birthdayLastDate)) initial = _vm.birthdayLastDate;
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: _vm.birthdayFirstDate,
      lastDate: _vm.birthdayLastDate,
      // Owners usually know the year first; open on the year grid.
      initialDatePickerMode: DatePickerMode.year,
      helpText: 'Birthday',
    );
    if (picked != null) _vm.setBirthday(picked);
  }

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
            builder: (context, _) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.gutter,
                AppSpacing.s24,
                AppSpacing.gutter,
                AppSpacing.s32,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ..._header(),
                  const SizedBox(height: AppSpacing.s24),
                  ..._photoAndName(),
                  const SizedBox(height: AppSpacing.s24),
                  ..._species(),
                  const SizedBox(height: AppSpacing.s16),
                  _breedAndBirthday(),
                  const SizedBox(height: AppSpacing.s16),
                  _sexAndWeight(),
                  const SizedBox(height: AppSpacing.s24),
                  ..._parents(),
                  if (_vm.mode == PetFormMode.edit) ...[
                    const SizedBox(height: AppSpacing.s24),
                    AppTextField(
                      label: 'Allergies and conditions',
                      labelSuffix: '(optional)',
                      controller: _allergies,
                      hint: 'e.g. chicken, skin allergy',
                      maxLines: 4,
                      maxUtf16Units: PetLimits.allergies,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: _vm.setAllergies,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.s32),
                  ..._saveArea(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _titleText() => Semantics(
    header: true,
    child: Text(_title, style: AppTextStyles.display.copyWith(fontSize: 28)),
  );

  /// First-time: Mochi bubble + Skip, title below (prototype 5). Otherwise
  /// Back and the title on one row (prototype v2 page 9).
  List<Widget> _header() {
    if (_vm.mode != PetFormMode.addFirstTime) {
      return [
        Row(
          children: [
            RoundBackButton(onPressed: _leave),
            const SizedBox(width: AppSpacing.s16),
            Expanded(child: _titleText()),
          ],
        ),
      ];
    }
    return [
      Row(
        children: [
          const Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: MochiBubble(PetFormScreen.bubbleText),
            ),
          ),
          TextButton(
            onPressed: _leave,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.gray,
              minimumSize: const Size(
                AppSpacing.minTouchTarget,
                AppSpacing.minTouchTarget,
              ),
              textStyle: AppTextStyles.body.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text(PetFormScreen.skipLabel),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s16),
      _titleText(),
    ];
  }

  List<Widget> _photoAndName() {
    final String? photoError = _vm.photoError;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              PhotoCircle(
                image: _vm.photoFile == null ? null : FileImage(_vm.photoFile!),
                onTap: _photoSheet,
              ),
              // Prototype v2 page 9: a red link under the photo.
              if (_vm.canRemovePhoto)
                TextButton(
                  onPressed: _vm.removePhoto,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.red,
                    minimumSize: const Size(
                      AppSpacing.minTouchTarget,
                      AppSpacing.minTouchTarget,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    textStyle: AppTextStyles.caption.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text(PetFormScreen.removePhotoLabel),
                ),
            ],
          ),
          const SizedBox(width: AppSpacing.s16),
          Expanded(
            child: AppTextField(
              label: 'Name',
              controller: _name,
              hint: "Your pet's name",
              errorText: _vm.nameError,
              maxUtf16Units: PetLimits.name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              onChanged: _vm.setName,
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.s8),
      Text(
        PetFormScreen.photoHelp,
        style: AppTextStyles.caption.copyWith(color: AppColors.gray),
      ),
      if (photoError != null) ...[
        const SizedBox(height: AppSpacing.s8),
        InlineError(photoError),
      ],
    ];
  }

  /// Keep the hidden text field empty when the species changes away from
  /// "Other" (the ViewModel clears its own copy too).
  void _onSpeciesSelected(Species value) {
    if (value != Species.other) _otherSpecies.clear();
    _vm.setSpecies(value);
  }

  List<Widget> _species() => [
    const ExcludeSemantics(child: FieldLabel('Species')),
    const SizedBox(height: 4),
    Semantics(
      container: true,
      label: 'Species',
      child: ChoicePills<Species>(
        options: Species.values,
        labelOf: (s) => s.label,
        selected: _vm.species,
        onSelected: _onSpeciesSelected,
      ),
    ),
    if (_vm.species == Species.other) ...[
      const SizedBox(height: AppSpacing.s16),
      AppTextField(
        label: 'What kind of pet?',
        controller: _otherSpecies,
        hint: 'e.g. Guinea pig',
        errorText: _vm.otherSpeciesError,
        maxUtf16Units: PetLimits.otherSpecies,
        textCapitalization: TextCapitalization.words,
        onChanged: _vm.setOtherSpecies,
      ),
    ],
  ];

  Widget _breedAndBirthday() {
    final Widget breed = AppTextField(
      label: 'Breed',
      controller: _breed,
      hint: 'e.g. Aspin',
      maxUtf16Units: PetLimits.breed,
      textCapitalization: TextCapitalization.words,
      onChanged: _vm.setBreed,
    );
    final Widget birthday = DateField(
      label: 'Birthday',
      labelSuffix: '(optional)',
      value: _vm.birthday,
      errorText: _vm.birthdayError,
      onTap: _pickBirthday,
      onClear: () => _vm.setBirthday(null),
    );
    // At big text the half-width columns squeeze the date; stack them full
    // width so the date shows at full size (fix/small-screen-text).
    final double scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    if (scale > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          breed,
          const SizedBox(height: AppSpacing.s16),
          birthday,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: breed),
        const SizedBox(width: AppSpacing.s16),
        Expanded(child: birthday),
      ],
    );
  }

  Widget _sexAndWeight() => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ExcludeSemantics(child: FieldLabel('Sex')),
            const SizedBox(height: AppSpacing.s8),
            Semantics(
              container: true,
              label: 'Sex',
              child: SegmentedToggle<Sex>(
                options: Sex.values,
                labelOf: (s) => s.label,
                selected: _vm.sex,
                onChanged: _vm.setSex,
                styleOf: sexStyle,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: AppSpacing.s16),
      Expanded(
        child: AppTextField(
          label: 'Weight (kg)',
          controller: _weight,
          hint: 'e.g. 12.5',
          errorText: _vm.weightError,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: const [DecimalInputFormatter()],
          onChanged: _vm.setWeight,
        ),
      ),
    ],
  );

  List<Widget> _parents() => [
    Row(
      children: [
        const Expanded(
          child: FieldLabel("Parents' breed", suffix: '(vets often ask)'),
        ),
        ToggleChip(
          label: 'Not sure',
          selected: _vm.parentsNotSure,
          onChanged: _vm.setParentsNotSure,
        ),
      ],
    ),
    const SizedBox(height: AppSpacing.s8),
    if (_vm.parentsNotSure)
      Text(
        PetFormScreen.notSureNote,
        style: AppTextStyles.bodySmall.copyWith(color: AppColors.gray),
      )
    else
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AppTextField(
              label: 'Mother',
              smallLabel: true,
              controller: _mother,
              hint: 'e.g. Shih Tzu',
              minHeight: 46,
              maxUtf16Units: PetLimits.breed,
              textCapitalization: TextCapitalization.words,
              onChanged: _vm.setMotherBreed,
            ),
          ),
          const SizedBox(width: AppSpacing.s16),
          Expanded(
            child: AppTextField(
              label: 'Father',
              smallLabel: true,
              controller: _father,
              hint: 'e.g. Shih Tzu',
              minHeight: 46,
              maxUtf16Units: PetLimits.breed,
              textCapitalization: TextCapitalization.words,
              onChanged: _vm.setFatherBreed,
            ),
          ),
        ],
      ),
  ];

  List<Widget> _saveArea() {
    final String? error = _vm.saveError;
    return [
      if (error != null) ...[
        InlineError(error),
        const SizedBox(height: AppSpacing.s16),
      ],
      SizedBox(
        height: 56,
        child: PrimaryButton(
          label: _vm.mode == PetFormMode.edit ? 'Save changes' : 'Save pet',
          busy: _vm.save.running,
          onPressed: _vm.canSave ? _save : null,
        ),
      ),
    ];
  }
}
