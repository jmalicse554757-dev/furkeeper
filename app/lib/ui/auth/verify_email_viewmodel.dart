import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/resend_cooldown.dart';
import 'package:furkeeper/utils/result.dart';

/// The "Verify your email" sheet after an email sign-up (BR-04).
///
/// Sign-up has just sent the first email, so the 60 s wait starts when the
/// sheet opens, like Forgot password counts from its first send.
class VerifyEmailViewModel extends ChangeNotifier {
  VerifyEmailViewModel({
    required this._authRepository,
    Duration cooldown = ResendCooldown.defaultLength,
  }) : _cooldown = ResendCooldown(length: cooldown) {
    resend = Command0<void>(_resend);
    _cooldown
      ..addListener(notifyListeners)
      ..start();
  }

  final AuthRepository _authRepository;
  final ResendCooldown _cooldown;

  late final Command0<void> resend;

  String? _error;
  bool _disposed = false;

  /// Shown on screen only; never logged (15.7).
  String? get email => _authRepository.currentUser?.email;

  String? get error => _error;

  int get secondsLeft => _cooldown.secondsLeft;

  /// "Resend in 59 s", "Sent again · Resend in 59 s", or ''.
  String get status => _cooldown.status;

  bool get canResend => !_cooldown.active && !resend.running;

  Future<Result<void>> _resend() async {
    if (_cooldown.active) return const Result.ok(null);
    _error = null;
    notifyListeners();

    final Result<void> result = await _authRepository.resendVerificationEmail();
    // The sheet may have closed while it was sending.
    if (_disposed) return result;
    if (result case Error(:final error)) {
      final AuthError reason = error is AuthException
          ? error.error
          : AuthError.unknown;
      _error = reason.message ?? AuthError.unknown.message;
      notifyListeners();
      return result;
    }
    _cooldown.start(again: true);
    return const Result.ok(null);
  }

  @override
  void dispose() {
    _disposed = true;
    _cooldown
      ..removeListener(notifyListeners)
      ..dispose();
    resend.dispose();
    super.dispose();
  }
}
