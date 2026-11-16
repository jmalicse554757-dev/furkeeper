import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

/// The 3 Welcome slides (M1). Shown on first launch only.
class WelcomeViewModel extends ChangeNotifier {
  WelcomeViewModel({required this._onboardingRepository}) {
    finish = Command0<void>(_finish);
  }

  static const int slideCount = 3;

  final OnboardingRepository _onboardingRepository;

  /// Saves "slides seen". Skip, Create my account and Log in all run it.
  /// The screen moves on even if saving fails: the worst case is seeing
  /// the slides once more.
  late final Command0<void> finish;

  int _slide = 0;

  int get slide => _slide;

  bool get isLastSlide => _slide == slideCount - 1;

  void onSlideChanged(int index) {
    if (index == _slide) return;
    _slide = index;
    notifyListeners();
  }

  Future<Result<void>> _finish() => _onboardingRepository.markOnboardingSeen();

  @override
  void dispose() {
    finish.dispose();
    super.dispose();
  }
}
