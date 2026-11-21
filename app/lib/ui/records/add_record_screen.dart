import 'dart:async';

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
import 'package:furkeeper/data/repositories/pet/pet_error.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/data/repositories/record/record_repository.dart';
import 'package:furkeeper/data/services/pet_photo_service.dart';
import 'package:furkeeper/ui/core/widgets/auth_scaffold.dart';
import 'package:furkeeper/ui/records/record_form_screen.dart';
import 'package:furkeeper/ui/records/record_form_viewmodel.dart';

/// Opens Add record for [pet] (or Edit record for [record]).
void openRecordForm(
  BuildContext context,
  Pet pet, {
  PetRecord? record,
  RecordType? type,
  String? title,
}) {
  context.pushNamed(
    AppRouteNames.addRecord,
    queryParameters: {
      AppRouteParams.petQuery: pet.id,
      AppRouteParams.recordQuery: ?record?.id,
      AppRouteParams.typeQuery: ?type?.wire,
      AppRouteParams.titleQuery: ?title,
    },
  );
}

/// Add / Edit record (`/add-record?pet=…&record=…&type=…`). Finds the pet
/// (and the record when editing) in the repositories' streams, then shows
/// the form. A pet in the memorial is read-only (BR-10).
class AddRecordScreen extends StatefulWidget {
  const AddRecordScreen({
    super.key,
    this.petId,
    this.recordId,
    this.initialType,
    this.initialTitle,
  });

  final String? petId;
  final String? recordId;
  final RecordType? initialType;
  final String? initialTitle;

  static const String goneMessage = 'This record is no longer here.';

  @override
  State<AddRecordScreen> createState() => _AddRecordScreenState();
}

class _AddRecordScreenState extends State<AddRecordScreen> {
  late final PetRepository _pets = context.read<PetRepository>();
  late final RecordRepository _records = context.read<RecordRepository>();
  StreamSubscription<PetsState>? _petSub;
  StreamSubscription<RecordsState>? _recordSub;

  PetsState _petsState = const PetsLoading();
  RecordsState _recordsState = const RecordsLoading();

  /// Made once, when everything is found; later changes don't reset what
  /// the user is typing.
  RecordFormViewModel? _form;

  bool get _editing => widget.recordId != null;

  @override
  void initState() {
    super.initState();
    final String? petId = widget.petId;
    if (petId == null) return;
    _petSub = _pets.watchPets().listen((state) {
      _petsState = state;
      _tryBuild();
    });
    if (_editing) {
      _recordSub = _records.watchRecords({petId}).listen((state) {
        _recordsState = state;
        _tryBuild();
      });
    }
  }

  Pet? get _pet {
    final PetsState state = _petsState;
    if (state is! PetsReady) return null;
    for (final Pet pet in state.pets) {
      if (pet.id == widget.petId) return pet;
    }
    return null;
  }

  PetRecord? get _record {
    final RecordsState state = _recordsState;
    if (state is! RecordsReady) return null;
    for (final PetRecord r in state.of(widget.petId!)) {
      if (r.id == widget.recordId) return r;
    }
    return null;
  }

  void _tryBuild() {
    if (_form != null || !mounted) return;
    final Pet? pet = _pet;
    final PetRecord? record = _record;
    if (pet != null && !pet.passedAway && (!_editing || record != null)) {
      _form = RecordFormViewModel(
        records: _records,
        photos: context.read<PetPhotoService>(),
        pet: pet,
        record: record,
        initialType: widget.initialType,
        initialTitle: widget.initialTitle,
      );
      unawaited(_petSub?.cancel());
      unawaited(_recordSub?.cancel());
    }
    setState(() {});
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.goNamed(AppRouteNames.home);
    }
  }

  @override
  void dispose() {
    _petSub?.cancel();
    _recordSub?.cancel();
    _form?.dispose();
    super.dispose();
  }

  bool _waiting(Object state) => switch (state) {
    PetsLoading() || PetsReady(fromCache: true) => true,
    RecordsLoading() || RecordsReady(fromCache: true) => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    final RecordFormViewModel? form = _form;
    if (form != null) {
      return ChangeNotifierProvider<RecordFormViewModel>.value(
        value: form,
        child: const RecordFormScreen(),
      );
    }
    final String title = _editing ? 'Edit record' : 'New record';
    if (widget.petId == null) {
      return _Frame(title: title, onBack: _back, message: PetGoneText.message);
    }
    final PetsState pets = _petsState;
    final RecordsState records = _recordsState;
    if (pets is PetsFailed) {
      return _Frame(
        title: title,
        onBack: _back,
        message: pets.error.error.message,
      );
    }
    if (records is RecordsFailed) {
      return _Frame(
        title: title,
        onBack: _back,
        message: records.error.error.message,
      );
    }
    final Pet? pet = _pet;
    if (pet != null && pet.passedAway) {
      return _Frame(
        title: title,
        onBack: _back,
        message: PetError.passedAway.message,
      );
    }
    // An empty cache isn't proof that it's gone: wait for the server.
    if (_waiting(pets) || (_editing && _waiting(records))) {
      return _Frame(
        title: title,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    return _Frame(
      title: title,
      onBack: _back,
      message: pet == null ? PetGoneText.message : AddRecordScreen.goneMessage,
    );
  }
}

abstract final class PetGoneText {
  static const String message = 'This pet is no longer here.';
}

class _Frame extends StatelessWidget {
  const _Frame({required this.title, this.onBack, this.message, this.child});

  final String title;
  final VoidCallback? onBack;
  final String? message;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final String? text = message;
    return AuthScaffold(
      onBack: onBack,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: AppTextStyles.display.copyWith(fontSize: 28),
          ),
        ),
        const SizedBox(height: AppSpacing.s24),
        if (text != null)
          Semantics(
            liveRegion: true,
            child: Text(
              text,
              style: AppTextStyles.body.copyWith(color: AppColors.gray),
            ),
          ),
        ?child,
      ],
    );
  }
}
