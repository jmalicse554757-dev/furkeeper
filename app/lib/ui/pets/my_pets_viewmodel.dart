import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/models/pet.dart';
import 'package:furkeeper/data/repositories/pet/pet_repository.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

class MyPetsViewModel extends ChangeNotifier {
  MyPetsViewModel({required this._petRepository}) {
    load = Command0<void>(_load)..execute();
  }

  final PetRepository _petRepository;

  /// Screens listen to this for the loading, error and loaded states.
  late final Command0<void> load;

  List<Pet> _pets = const [];

  List<Pet> get pets => _pets;

  Future<Result<void>> _load() async {
    final Result<List<Pet>> result = await _petRepository.getPets();

    switch (result) {
      case Ok(:final value):
        _pets = value;
        return const Result.ok(null);
      case Error(:final error):
        return Result.error(error);
    }
  }

  @override
  void dispose() {
    load.dispose();
    super.dispose();
  }
}
