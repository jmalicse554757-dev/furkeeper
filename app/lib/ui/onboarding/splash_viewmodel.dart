import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/onboarding/onboarding_repository.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';

enum SplashDestination { welcome, home }

/// Decides where the app goes after Splash (M1).
///
/// Only reads a flag on the phone, never the network. The read and the
/// minimum display run side by side, so the Splash lasts [minDisplay]
/// (or [readTimeout], if longer) and never more than [maxTotal].
/// The auth guards (2C) then send signed-out users on to Log in.
class SplashViewModel extends ChangeNotifier {
  SplashViewModel({
    required this._onboardingRepository,
    this.minDisplay = defaultMinDisplay,
    this.readTimeout = defaultReadTimeout,
  }) {
    start = Command0<SplashDestination>(_start);
  }

  /// Long enough to see the logo and Mochi.
  static const Duration defaultMinDisplay = Duration(seconds: 2);

  /// A stuck read gives up after this.
  static const Duration defaultReadTimeout = Duration(milliseconds: 1200);

  /// The Splash never stays longer than this.
  static const Duration maxTotal = Duration(milliseconds: 2500);

  final OnboardingRepository _onboardingRepository;
  final Duration minDisplay;
  final Duration readTimeout;

  late final Command0<SplashDestination> start;

  /// Welcome until [start] says otherwise.
  SplashDestination get destination => switch (start.result) {
    Ok(:final value) => value,
    _ => SplashDestination.welcome,
  };

  Future<Result<SplashDestination>> _start() async {
    final (bool seen, _) = await (
      _readSeen(),
      Future<void>.delayed(minDisplay),
    ).wait;
    return Result.ok(seen ? SplashDestination.home : SplashDestination.welcome);
  }

  // Any failure or a slow read shows the slides again. That is harmless,
  // and the Splash must never hang or crash.
  Future<bool> _readSeen() async {
    try {
      final Result<bool> result = await _onboardingRepository
          .isOnboardingSeen()
          .timeout(readTimeout);
      return result is Ok<bool> && result.value;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    start.dispose();
    super.dispose();
  }
}
