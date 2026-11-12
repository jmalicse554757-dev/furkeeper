import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/data/services/local_prefs_service.dart';
import 'package:furkeeper/utils/result.dart';

/// Keeps the onboarding flag on the phone. It is never synced.
class OnboardingRepositoryLocal implements OnboardingRepository {
  OnboardingRepositoryLocal({required this._prefs});

  static const String onboardingSeenKey = 'onboardingSeen';

  final LocalPrefsService _prefs;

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
      return const Result.ok(null);
    } on Exception catch (error) {
      return Result.error(error);
    }
  }
}
