import 'dart:async';

import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/streams.dart';

/// Keeps the onboarding flag on the phone. It is never synced.
class OnboardingRepositoryLocal implements OnboardingRepository {
  OnboardingRepositoryLocal({required this._prefs});

  static const String onboardingSeenKey = 'onboardingSeen';

  final LocalPrefsService _prefs;
  final StreamController<bool> _changes = StreamController.broadcast();

  @override
  Future<Result<bool>> isOnboardingSeen() async {
    try {
      final bool? seen = await _prefs.getBool(onboardingSeenKey);
      return Result.ok(seen ?? false);
    } on Exception catch (error) {
      return Result.error(error);
    }
  }

  @override
  Future<Result<void>> markOnboardingSeen() async {
    try {
      await _prefs.setBool(onboardingSeenKey, true);
      _changes.add(true);
      return const Result.ok(null);
    } on Exception catch (error) {
      return Result.error(error);
    }
  }

  @override
  Stream<bool> watchOnboardingSeen() => currentThenChanges(() async {
    final Result<bool> current = await isOnboardingSeen();
    return current is Ok<bool> && current.value;
  }, _changes.stream);
}
