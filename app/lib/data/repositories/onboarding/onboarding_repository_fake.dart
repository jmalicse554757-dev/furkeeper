import 'dart:async';

import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/streams.dart';

/// In-memory onboarding flag, for tests.
class OnboardingRepositoryFake implements OnboardingRepository {
  OnboardingRepositoryFake({this._seen = false});

  bool _seen;
  final StreamController<bool> _changes = StreamController.broadcast();

  bool get seen => _seen;

  @override
  Future<Result<bool>> isOnboardingSeen() async => Result.ok(_seen);

  @override
  Future<Result<void>> markOnboardingSeen() async {
    _seen = true;
    _changes.add(true);
    return const Result.ok(null);
  }

  @override
  Stream<bool> watchOnboardingSeen() =>
      currentThenChanges(() => _seen, _changes.stream);
}
