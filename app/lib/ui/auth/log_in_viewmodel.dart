import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/validators.dart';

typedef LogInInput = ({String email, String password});

/// Screen 13. Errors never say whether the email or the password was wrong
/// (BR-03). The guards take ready users to Home.
class LogInViewModel extends ChangeNotifier {
  LogInViewModel({required this._authRepository}) {
    logIn = Command1<void, LogInInput>(_logIn);
    google = Command0<void>(_google);
  }

  final AuthRepository _authRepository;

  late final Command1<void, LogInInput> logIn;
  late final Command0<void> google;

  String? _emailError;
  String? _passwordError;
  String? _error;

  String? get emailError => _emailError;
  String? get passwordError => _passwordError;

  /// Shown above the Log in button.
  String? get error => _error;

  bool get busy => logIn.running || google.running;

  Future<Result<void>> _logIn(LogInInput input) async {
    _emailError = Validators.email(input.email);
    _passwordError = Validators.password(input.password);
    _error = null;
    notifyListeners();
    if (_emailError != null || _passwordError != null) {
      return const Result.error(AuthException(AuthError.wrongCredentials));
    }

    final Result<void> result = await _authRepository.signInWithEmail(
      email: input.email,
      password: input.password,
    );
    _setError(result);
    return result;
  }

  Future<Result<void>> _google() async {
    _error = null;
    final Result<void> result = await _authRepository.signInWithGoogle();
    _setError(result);
    return result;
  }

  void _setError(Result<void> result) {
    if (result case Error(:final error)) {
      _error = error is AuthException
          ? error.error.message
          : AuthError.unknown.message;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    logIn.dispose();
    google.dispose();
    super.dispose();
  }
}
