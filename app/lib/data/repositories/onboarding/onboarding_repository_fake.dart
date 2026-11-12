import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/utils/result.dart';

/// In-memory onboarding flag, for tests.
class OnboardingRepositoryFake implements OnboardingRepository {
  OnboardingRepositoryFake({this._seen = false});

  bool _seen;

  bool get seen => _seen;

  @override
  Future<Result<bool>> isOnboardingSeen() async => Result.ok(_seen);

  @override
  Future<Result<void>> markOnboardingSeen() async {
    _seen = true;
    return const Result.ok(null);
  }
}
