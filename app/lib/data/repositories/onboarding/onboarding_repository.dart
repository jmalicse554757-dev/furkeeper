import 'package:furkeeper/utils/result.dart';

/// Whether the Welcome slides were already shown on this phone (M1).
abstract class OnboardingRepository {
  /// False on first launch.
  Future<Result<bool>> isOnboardingSeen();

  Future<Result<void>> markOnboardingSeen();
}
