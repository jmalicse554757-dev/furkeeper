import 'dart:async';

import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/utils/result.dart';

/// Every call fails.
class FailingOnboardingRepository implements OnboardingRepository {
  @override
  Future<Result<bool>> isOnboardingSeen() async =>
      Result.error(Exception('read failed'));

  @override
  Future<Result<void>> markOnboardingSeen() async =>
      Result.error(Exception('write failed'));

  @override
  Stream<bool> watchOnboardingSeen() => Stream.error(Exception('read failed'));
}

/// The read never finishes, like a stuck plugin.
class HangingOnboardingRepository implements OnboardingRepository {
  @override
  Future<Result<bool>> isOnboardingSeen() => Completer<Result<bool>>().future;

  @override
  Future<Result<void>> markOnboardingSeen() => Completer<Result<void>>().future;

  @override
  Stream<bool> watchOnboardingSeen() => const Stream.empty();
}
