import 'package:flutter/foundation.dart';

import 'package:furkeeper/data/repositories/auth/auth_error.dart';
import 'package:furkeeper/data/repositories/auth/auth_repository.dart';
import 'package:furkeeper/ui/auth/sign_up_draft.dart';
import 'package:furkeeper/utils/command.dart';
import 'package:furkeeper/utils/result.dart';
import 'package:furkeeper/utils/validators.dart';

/// Screen 3. Checks the form and keeps it in the [SignUpDraft] for Consent.
/// Makes no account here (BR-02): Consent's Create account does.
class SignUpViewModel extends ChangeNotifier {
  SignUpViewModel({required this._authRepository, required this._draft}) {
    google = Command0<void>(_google);
  }

  final AuthRepository _authRepository;
  final SignUpDraft _draft;

  /// Continue with Google. A cancel shows nothing.
  late final Command0<void> google;

  String? _nameError;
  String? _emailError;
  String? _passwordError;
  String? _googleError;

  String? get nameError => _nameError;
  String? get emailError => _emailError;
  String? get passwordError => _passwordError;
  String? get googleError => _googleError;

  /// Values to show when coming Back from Consent (the user's own input).
  String get initialName => _draft.name ?? '';
  String get initialEmail => _draft.email ?? '';
  String get initialPassword => _draft.password ?? '';

  /// Checks the form. When it's fine, saves the draft and returns true;
  /// the screen then opens Consent.
  bool submit({
    required String name,
    required String email,
    required String password,
  }) {
    _nameError = Validators.name(name);
    _emailError = Validators.email(email);
    _passwordError = Validators.newPassword(password);
    _googleError = null;
    notifyListeners();

    if (_nameError != null || _emailError != null || _passwordError != null) {
      return false;
    }
    _draft.set(name: name.trim(), email: email.trim(), password: password);
    return true;
  }

  /// Leaving the sign-up flow (Back to Welcome, or Log in instead).
  void leave() => _draft.clear();

  Future<Result<void>> _google() async {
    _googleError = null;
    final Result<void> result = await _authRepository.signInWithGoogle();
    if (result case Ok()) {
      // Only a completed sign-in drops the half-typed email sign-up: it must
      // never be mixed with a Google account (Q4). A cancelled or failed
      // sheet keeps what the user typed, still memory-only.
      _draft.clear();
    } else if (result case Error(:final error)) {
      _googleError = error is AuthException ? error.error.message : null;
    }
    notifyListeners();
    return result;
  }

  @override
  void dispose() {
    google.dispose();
    super.dispose();
  }
}
