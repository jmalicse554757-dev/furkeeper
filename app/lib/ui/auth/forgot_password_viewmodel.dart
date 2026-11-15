import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/validators.dart';

/// Screen 14. Never tells whether an account exists (enumeration
/// protection, 15.4 #5): every result shows the same Sent state, except
/// offline, too many attempts and timeout, where we can't say it was sent.
class ForgotPasswordViewModel extends ChangeNotifier {
  ForgotPasswordViewModel({
    required this._authRepository,
    this.cooldown = defaultCooldown,
  }) {
    send = Command1<void, String>(_send);
    resend = Command0<void>(_resend);
  }

  static const Duration defaultCooldown = Duration(seconds: 60);

  final AuthRepository _authRepository;
  final Duration cooldown;

  late final Command1<void, String> send;
  late final Command0<void> resend;

  String? _sentTo;
  String? _emailError;
  String? _error;
  bool _sentAgain = false;
  int _secondsLeft = 0;
  Timer? _timer;

  /// Non-null once the Sent state shows.
  String? get sentTo => _sentTo;
  bool get isSent => _sentTo != null;
  String? get emailError => _emailError;
  String? get error => _error;
  bool get sentAgain => _sentAgain;

  /// Seconds until Resend works again; 0 when it does.
  int get secondsLeft => _secondsLeft;

  Future<Result<void>> _send(String email) async {
    _emailError = Validators.email(email);
    _error = null;
    notifyListeners();
    if (_emailError != null) {
      return const Result.error(AuthException(AuthError.unknown));
    }

    final String address = email.trim();
    final Result<void> result = await _authRepository.sendPasswordReset(
      address,
    );
    if (_stopsHere(result)) return result;

    _sentTo = address;
    _startCooldown();
    notifyListeners();
    return const Result.ok(null);
  }

  Future<Result<void>> _resend() async {
    final String? address = _sentTo;
    if (address == null || _secondsLeft > 0) return const Result.ok(null);
    _error = null;
    final Result<void> result = await _authRepository.sendPasswordReset(
      address,
    );
    if (_stopsHere(result)) return result;

    _sentAgain = true;
    _startCooldown();
    notifyListeners();
    return const Result.ok(null);
  }

  /// Only offline, too many attempts and timeout stop: nothing was (surely)
  /// sent. Any other error (for example no such user) looks exactly like
  /// success.
  bool _stopsHere(Result<void> result) {
    if (result case Error(error: AuthException(:final error))) {
      if (error == AuthError.offline ||
          error == AuthError.tooManyAttempts ||
          error == AuthError.timeout) {
        _error = error.message;
        notifyListeners();
        return true;
      }
    }
    return false;
  }

  void _startCooldown() {
    _timer?.cancel();
    _secondsLeft = cooldown.inSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      _secondsLeft--;
      if (_secondsLeft <= 0) {
        _secondsLeft = 0;
        timer.cancel();
      }
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    send.dispose();
    resend.dispose();
    super.dispose();
  }
}
