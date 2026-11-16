import 'package:furkeeper/utils/result.dart';

/// Whether the Welcome slides were already shown on this phone (M1).
abstract class OnboardingRepository {
  /// False on first launch.
  Future<Result<bool>> isOnboardingSeen();

  Future<Result<void>> markOnboardingSeen();

  /// The current value (false if it can't be read), then every change.
  /// The session uses it to pick Welcome or Log in for signed-out users.
  Stream<bool> watchOnboardingSeen();
}
